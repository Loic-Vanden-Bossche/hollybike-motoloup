// Follow the street at a local scale, independent of the total extent of the ride.
// Reuse the overview's map, tile cache, symbols and coordinate system.
const RideStreets = (() => {
  const rad = Math.PI / 180;
  const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
  const turn = (a, b) => ((b - a + 540) % 360 + 360) % 360 - 180;

  function course(sample, total, f, metres) {
    const d = Math.min(.25, metres / Math.max(1, total));
    const a = sample(Math.max(0, f - .36 * d)), b = sample(Math.min(1, f + d));
    return Math.atan2(turn(a[0], b[0]) * Math.cos(a[1] * rad), b[1] - a[1]) / rad;
  }

  function bearing(previous, target, elapsed) {
    if (previous == null || elapsed == null) return target;
    const delta = turn(previous, target) * (1 - Math.exp(-elapsed / 460));
    return previous + clamp(delta, -.036 * elapsed, .036 * elapsed);
  }

  // Filter in travelled metres, not frames. The weighted centre looks one
  // step ahead and the slope of the same window gives the street bearing.
  // Only the camera uses this path. All markers retain their exact fixes.
  function framing(sample, total, f, point, zoom) {
    const latitude = Math.cos(clamp(point[1], -85, 85) * rad);
    const step = Math.min(.025, 22 / Math.max(1, total));
    let x = 0, y = 0, dx = 0, dy = 0;
    for (let i = -8; i <= 8; i++) {
      const p = sample(clamp(f + (i + 1) * step, 0, 1));
      const weight = 9 - Math.abs(i);
      const east = turn(point[0], p[0]) * latitude * weight;
      const north = (p[1] - point[1]) * weight;
      x += east;
      y += north;
      dx += i * east;
      dy += i * north;
    }
    // The triangular weights sum to 81. Keep the rider within 52 map
    // pixels at any manual zoom and settle exactly on the endpoint pins.
    x /= 81;
    y /= 81;
    const limit = 52 * 360 * latitude / (512 * 2 ** zoom);
    const scale = Math.min(1, f / (4 * step), (1 - f) / (4 * step),
      limit / Math.max(1e-12, Math.hypot(x, y)));
    return {
      center: [point[0] + x * scale / latitude, point[1] + y * scale],
      heading: Math.atan2(dx, dy) / rad,
    };
  }

  function camera(point, heading, padding, eco, reduced, customZoom) {
    // Match ground resolution across latitudes. At z14 OpenMapTiles supplies
    // individual building footprints. Avoid toggling tile levels on a bend.
    const latitude = Math.cos(clamp(point[1], -75, 75) * rad);
    const zoom = (eco ? 14.45 : 15.75) + Math.log2(latitude / .7);
    return {
      center: point.slice(0, 2),
      bearing: reduced ? 0 : heading,
      zoom: customZoom ?? clamp(zoom, eco ? 13.5 : 14.35, 16.3),
      pitch: reduced ? 38 : eco ? 48 : 59,
      padding,
    };
  }

  // A 76 km loop at the overview's speed would travel over 1.7 km each
  // second. Limit travel per frame in this closer view; seeking stays instant.
  function duration(total, normal) {
    return Math.max(normal, total / .24 * (normal / 44000));
  }

  function supportsTerrain(map) {
    // On software renderers even one re-drape can block gestures for seconds.
    // Keep lit vector buildings, relief colours and hillshading in that case.
    if (navigator.deviceMemory < 4 || navigator.hardwareConcurrency <= 4) return false;
    try {
      const gl = map.getCanvas().getContext('webgl2');
      if (!gl) return false;
      const debug = gl.getExtension('WEBGL_debug_renderer_info');
      return !debug || !/swiftshader|llvmpipe|software/i.test(gl.getParameter(debug.UNMASKED_RENDERER_WEBGL));
    } catch { return false; }
  }

  function create(map, total, sample) {
    let light, economy, reduced, padding, heading, customZoom, active = false;
    let lastProgress, colors, lastPaint;
    let terrainAllowed, slow = 0;
    function simplify() {
      terrainAllowed = false;
      if (map.getTerrain()) map.setTerrain(null);
    }
    function appearance(day) {
      light = day;
      const style = rideBuildings(rideStyle(day, []), day);
      const blocks = style.layers.find((l) => l.id === 'blocks');
      if (!map.getLayer('street-buildings')) {
        map.addLayer({ ...blocks, id: 'street-buildings' }, 'blocks');
      } else {
        for (const [k,v] of Object.entries(blocks.paint)) map.setPaintProperty('street-buildings', k, v);
      }
      if (style.light) map.setLight(style.light);
      map.setSky({
        'sky-color': rideClub?.base ?? (light ? '#80bfda' : '#102535'),
        'sky-horizon-blend': .55,
        'horizon-color': rideClub?.coast ?? (light ? '#ffebce' : '#315169'),
        'fog-color': rideClub?.surface ?? (light ? '#e2eee9' : '#1f3947'),
        'horizon-fog-blend': .65,
        'fog-ground-blend': .25,
      });
    }
    function enter(day) {
      active = true;
      heading = customZoom = lastProgress = null;
      terrainAllowed ??= supportsTerrain(map);
      slow = 0;
      appearance(day);
      for (const [id, width] of [['outline', 10], ['path', 6.5]]) map.setPaintProperty(id, 'line-width', width);
    }
    function layout(insets, eco, quiet) {
      padding = insets;
      reduced = quiet;
      if (eco === economy) return;
      economy = eco;
      map.setLayoutProperty('blocks', 'visibility', eco ? 'visible' : 'none');
      map.setLayoutProperty('street-buildings', 'visibility', eco ? 'none' : 'visible');
      if (eco || quiet || !terrainAllowed) {
        if (map.getTerrain()) map.setTerrain(null);
      } else {
        // Keep the hillshade source independent of the terrain mesh. On a
        // device without DEM support the same vector camera remains usable.
        try {
          if (!map.getSource('street-dem')) map.addSource('street-dem', { ...map.getStyle().sources.shading });
          map.setTerrain({source: 'street-dem', exaggeration: 1.12});
        } catch { simplify(); }
      }
    }
    function leave() {
      if (!active) return;
      active = false;
      economy = undefined;
      if (map.getTerrain()) map.setTerrain(null);
      if (map.getSource('street-dem')) map.removeSource('street-dem');
      if (map.getLayer('street-buildings')) map.removeLayer('street-buildings');
      map.setLayoutProperty('blocks', 'visibility', 'visible');
      map.setSky({});
      map.setPaintProperty('path', 'line-gradient', null);
      for (const layer of rideLayers(light)) {
        if (layer.id === 'outline' || layer.id === 'path') map.setPaintProperty(layer.id, 'line-width', layer.paint['line-width']);
      }
      map.jumpTo({ pitch: 0, bearing: 0, padding: { top: 0, left: 0, right: 0, bottom: 0 } });
    }
    function follow(f, elapsed) {
      if (map.getTerrain() && elapsed != null) {
        slow = elapsed > 80 ? slow + 1 : Math.max(0, slow - 1);
        if (slow >= 6) simplify();
      }
      const point = sample(f);
      const view = camera(point, 0, padding, economy, reduced, customZoom);
      const target = framing(sample, total, f, point, view.zoom);
      heading = bearing(heading, target.heading, elapsed);
      view.center = target.center;
      if (!reduced) view.bearing = heading;
      map.jumpTo(view);
    }
    function progress(f, now, palette) {
      if (palette) colors = palette;
      // Only refresh the progress texture at human-readable intervals.
      if (!palette && now != null && (lastProgress === f || (f < 1 && now - lastPaint < 175))) return;
      lastProgress = f;
      lastPaint = now;
      const past = rideClub?.past ?? (light ? '#607d81' : '#7b92a1');
      const gradient = ['step', ['line-progress'], past, f, colors[Math.floor(f * (colors.length - 1))]];
      for (let i = 1; i < colors.length; i++) {
        const stop = i / (colors.length - 1);
        if (stop > f && colors[i] !== colors[i - 1]) gradient.push(stop, colors[i]);
      }
      map.setPaintProperty('path', 'line-gradient', gradient);
    }
    return {
      enter, leave, layout, appearance, follow, progress, simplify,
      zoom: (level) => { customZoom = level; },
    };
  }
  return { create, course, bearing, camera, duration };
})();
if (typeof module !== 'undefined') module.exports = RideStreets;
