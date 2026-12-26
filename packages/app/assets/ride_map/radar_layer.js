'use strict';

// RainViewer Weather Maps. Keep only the visible composite, its replacement
// and the coverage mask on the GPU. Replaying a frame reuses compressed PNGs.
window.RideRadar = (() => {
  const cache = new Map(), requests = [];
  let bytes = 0, cooldown = 0, serial = 0;
  const maskPath = '/v2/coverage/0';
  const validPath = /^\/v2\/radar\/[a-zA-Z0-9_-]{1,64}$/;

  function discard(key) {
    bytes -= cache.get(key).data.byteLength;
    cache.delete(key);
  }

  // This protocol only accepts XYZ tiles for a validated manifest frame.
  // A 404 must fail the overlay too (a missing PNG is not an empty echo).
  maplibregl.addProtocol('hbradar', async ({url}, {signal}) => {
    const tile = /^hbradar:\/\/tiles(\/v2\/[^/]+\/[^/]+)\/([0-7])\/(\d{1,3})\/(\d{1,3})$/.exec(url);
    if (!tile) throw new Error('Tuile radar invalide');
    const [,path,z,x,y] = tile;
    const mask = path === maskPath;
    if ((!mask && !validPath.test(path)) || x >= 2 ** z || y >= 2 ** z) {
      throw new Error('Tuile radar hors limites');
    }
    const now = Date.now(), hit = cache.get(url);
    if (hit) {
      discard(url);
      if (hit.until > now) {
        cache.set(url, hit);
        bytes += hit.data.byteLength;
        return {data: hit.data.slice(0)};
      }
    }
    // Keep headroom under RainViewer's 100 requests per IP / minute. An IP
    // can be shared, so also observe the provider's cooldown on HTTP 429.
    while (requests.length && requests[0] <= now - 60000) requests.shift();
    if (now < cooldown || requests.length >= 90) throw new Error('Radar temporairement limité');
    requests.push(now);
    const suffix = mask ? '0/0_0' : '2/1_1';
    const response = await fetch(
      'https://tilecache.rainviewer.com' + path + '/512/' + z + '/' + x + '/' + y + '/' + suffix + '.png',
      {signal, credentials: 'omit', redirect: 'error', referrerPolicy: 'no-referrer'},
    );
    if (response.status === 429) {
      const wait = response.headers.get('Retry-After');
      cooldown = Math.max(cooldown, now + 60000, Number(wait) * 1000 + now || Date.parse(wait) || 0);
    }
    if (!response.ok) throw new Error('Tuile radar indisponible');
    const data = await response.arrayBuffer();
    if (data.byteLength < 24 || new DataView(data).getUint32(0) !== 0x89504e47) {
      throw new Error('Image radar illisible');
    }
    if (cache.has(url)) discard(url);
    cache.set(url, {data, until: now + 15 * 60000});
    bytes += data.byteLength;
    while (cache.size > 96 || bytes > 6 * 1024 * 1024) discard(cache.keys().next().value);
    return {data: data.slice(0)};
  });

  function create(map, {beforeId, loaded, failed, busy = () => {}}) {
    const anchor = [beforeId, 'street-labels', 'cities', 'routeShade', 'outline', 'path']
      .find(id => id && map.getLayer(id));
    let active, incoming, coverage, timer, moving = false, disposed = false, alpha = .76;

    function add(slot) {
      const mask = slot === coverage;
      const id = slot.id;
      map.addSource(id, {
        type: 'raster', tileSize: 512, maxzoom: 7,
        tiles: ['hbradar://tiles' + slot.path + '/{z}/{x}/{y}'],
      });
      map.addLayer({
        id, type: 'raster', source: id,
        paint: {
          'raster-fade-duration': 0,
          'raster-opacity-transition': {duration: 0, delay: 0},
          'raster-opacity': 0,
          ...(mask ? {'raster-brightness-min': .48, 'raster-saturation': -1} : {}),
        },
      }, mask ? anchor : coverage.id);
    }

    function remove(slot) {
      if (!slot) return;
      if (map.getLayer(slot.id)) map.removeLayer(slot.id);
      if (map.getSource(slot.id)) map.removeSource(slot.id);
    }

    function pause() {
      clearTimeout(timer);
      const slots = [active, incoming, coverage];
      active = incoming = coverage = null;
      for (const slot of slots) remove(slot);
      if (moving) busy(false);
      moving = false;
    }
    function fail() {
      const slot = incoming || active;
      pause();
      if (slot) failed(slot.time);
    }
    function deadline() {
      clearTimeout(timer);
      timer = setTimeout(fail, 10000);
    }

    function opacity(value) {
      if (Number.isFinite(value)) alpha = Math.max(0, Math.min(1, value));
      if (active) map.setPaintProperty(active.id, 'raster-opacity', alpha);
    }

    function frame(time, value, path) {
      if (disposed) return;
      if (!Number.isSafeInteger(time) || time <= 0 || !validPath.test(path)) {
        pause();
        failed(time);
        return;
      }
      opacity(value);
      if (incoming?.time === time && incoming.path === path) return;
      const old = incoming;
      incoming = null;
      remove(old);
      if (active?.time === time && active.path === path) {
        if (!moving) {
          clearTimeout(timer);
          loaded(time);
        } else {
          incoming = active;
          active = null;
        }
        return;
      }
      incoming = {id: 'echo-' + ++serial, time, path};
      try {
        if (!coverage) {
          coverage = {id: 'coverage-' + ++serial, path: maskPath};
          add(coverage);
        }
        add(incoming);
        deadline();
      } catch {
        fail();
      }
    }

    function onError(e) {
      if (!coverage || e.error?.name === 'AbortError') return;
      if (e.sourceId === coverage.id || e.sourceId === (incoming || active)?.id) fail();
    }
    function onLoading(e) {
      if (!active || incoming || moving || !e.tile) return;
      if (e.sourceId === coverage.id || e.sourceId === active.id) {
        moving = true;
        busy(true);
        deadline();
      }
    }
    function onData(e) {
      if (!coverage || !e.tile) return;
      const slot = [coverage, incoming, active].find(s => s && s.id === e.sourceId);
      if (!slot) return;
      if (e.tile.state === 'errored') return onError(e);
      if (e.tile.state === 'loaded') slot.seen = true;
      reveal();
    }
    function reveal() {
      const target = incoming || active;
      if ((!incoming && !moving) || !target?.seen || !coverage.seen ||
          !map.isSourceLoaded(target.id) || !map.isSourceLoaded(coverage.id)) return;
      clearTimeout(timer);
      if (moving) busy(false);
      moving = false;
      if (!incoming) return;
      const old = active;
      active = incoming;
      incoming = null;
      remove(old);
      // One render pass swaps the entire timestamp, never a patchwork of eras.
      opacity(alpha);
      map.setPaintProperty(coverage.id, 'raster-opacity', .74);
      loaded(active.time);
    }
    const listeners = {error: onError, sourcedata: onData, sourcedataloading: onLoading, idle: reveal};
    for (const [type, fn] of Object.entries(listeners)) map.on(type, fn);
    function dispose() {
      disposed = true;
      for (const [type, fn] of Object.entries(listeners)) map.off(type, fn);
      pause();
    }
    return {frame, opacity, pause, dispose};
  }

  return {create};
})();
