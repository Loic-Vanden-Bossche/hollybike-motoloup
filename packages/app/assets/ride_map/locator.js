// Geographic context for both replay cameras. Use the already loaded vector
// tiles, including when the panorama has hidden the symbol layers.
const RideLocator = (() => {
  const radians = Math.PI / 180;
  const delta = (a, b) => a - b - 360 * Math.round((a - b) / 360);
  const north = (latitude) => Math.asinh(Math.tan(Math.max(-85.051, Math.min(85.051, latitude)) * radians));

  function overview(points) {
    const ref = points[0][0];
    // Latitude is monotone in Mercator, so only project the two extrema
    // and the small displayed subset, even for long recordings.
    let left = Infinity, minLat = Infinity, right = -Infinity, maxLat = -Infinity;
    for (const point of points) {
      const x = delta(point[0], ref) * radians;
      left = Math.min(left, x);
      right = Math.max(right, x);
      minLat = Math.min(minLat, point[1]);
      maxLat = Math.max(maxLat, point[1]);
    }
    const bottom = north(minLat), top = north(maxLat);
    const scale = Math.min(56 / Math.max(1e-10, right - left), 52 / Math.max(1e-10, top - bottom));
    const project = ([lon, lat]) => [
      44 + (delta(lon, ref) * radians - (left + right) / 2) * scale,
      36 - (north(lat) - (top + bottom) / 2) * scale,
    ];
    let previous, path = '';
    const step = Math.max(1, Math.ceil(points.length / 3000));
    for (let i = 0; i < points.length - 1 + step; i += step) {
      const last = i >= points.length - 1;
      const [x, y] = project(points[last ? points.length - 1 : i]);
      if (!last && previous && (x - previous[0]) ** 2 + (y - previous[1]) ** 2 < 0.4) continue;
      path += (previous ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1);
      previous = [x, y];
    }
    return { path, project };
  }

  const placeTypes = ['city', 'town', 'village', 'hamlet', 'suburb', 'quarter', 'neighbourhood'];
  const roadTypes = ['motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'minor', 'residential', 'service'];
  const clean = (value) => String(value ?? '').trim().slice(0, 100);
  const name = (p) => clean(p['name:fr']) || clean(p.name);

  const features = (map, sourceLayer, types) =>
    map.querySourceFeatures('land', { sourceLayer, filter: ['in', 'class', ...types] });

  function readPlaces(map) {
    const places = [];
    for (const item of features(map, 'place', placeTypes)) {
      const title = name(item.properties);
      if (title && item.geometry.type === 'Point') {
        places.push({ title, point: item.geometry.coordinates, kind: item.properties.class });
        if (places.length === 768) break;
      }
    }
    return places;
  }

  function readTiles(map, overviewPlaces = []) {
    const places = overviewPlaces.concat(readPlaces(map)), roads = [];
    // Keep only coordinates and labels, never the map's feature objects.
    // Low zoom road geometry is too coarse to associate with a precise street.
    if (map.getZoom() >= 10) {
      for (const item of features(map, 'transportation_name', roadTypes)) {
        if (item.properties.subclass === 'junction') continue;
        const label = name(item.properties), ref = clean(item.properties.ref);
        const title = ref && label && label !== ref ? ref + ' · ' + label : ref || label;
        if (!title) continue;
        const { type, coordinates } = item.geometry;
        const lines = type === 'MultiLineString' ? coordinates : type === 'LineString' ? [coordinates] : [];
        for (const line of lines) {
          for (let i = 1; i < line.length; i++) {
            roads.push({ a: line[i - 1], b: line[i], title });
            if (roads.length === 12000) return { places, roads };
          }
        }
      }
    }
    return { places, roads };
  }

  function near(title) {
    if (/^Les /i.test(title)) return 'Près des ' + title.slice(4);
    if (/^Le /i.test(title)) return 'Près du ' + title.slice(3);
    return (/^[aeiouyàâéèêëîïôœûü]/i.test(title) ? 'Près d’' : 'Près de ') + title;
  }

  function labels({ places, roads }, [lon, lat], bearing) {
    const sx = 111320 * Math.cos(lat * radians), sy = 111320;
    const east = Math.sin(bearing * radians), north = Math.cos(bearing * radians);
    let place = '', road = '', best = 12000 ** 2;
    for (const { point, title, kind } of places) {
      const d = (delta(point[0], lon) * sx) ** 2 + ((point[1] - lat) * sy) ** 2;
      const limit = kind === 'city' || kind === 'town' ? 12000 : kind === 'village' ? 4500 : 1400;
      // A neighbourhood name on its own is rarely enough to situate the
      // rider. Prefer the nearby municipality when both are available.
      const district = kind === 'quarter' || kind === 'suburb' || kind === 'neighbourhood';
      const score = d + (district ? 2600 ** 2 : 0);
      if (score < best && d < limit ** 2) {
        best = score;
        place = d < 220 ** 2 ? title : near(title);
      }
    }
    // Measure the perpendicular distance to the finite road segment. Do not
    // associate a far-away road with the rider just because its label is visible.
    best = 22 ** 2;
    for (const { a, b, title } of roads) {
      const ay = (a[1] - lat) * sy, by = (b[1] - lat) * sy;
      if ((ay > 22 && by > 22) || (ay < -22 && by < -22)) continue;
      const ax = delta(a[0], lon) * sx, dx = delta(b[0], a[0]) * sx, dy = by - ay;
      const length2 = dx * dx + dy * dy;
      if (!length2) continue;
      // Prefer the road along the route over crossing roads, including when
      // the vector tile encodes the segment in reverse order.
      const crossing = Number.isFinite(bearing) ? (dx * north - dy * east) ** 2 / length2 : 0;
      if (crossing > .75) continue;
      const t = Math.max(0, Math.min(1, -(ax * dx + ay * dy) / length2));
      const d = (ax + dx * t) ** 2 + (ay + dy * t) ** 2 + 15 ** 2 * crossing;
      if (d < best) {
        best = d;
        road = title;
      }
    }
    return [place || road, place ? road : ''];
  }

  function create() {
    let map, card, marker, title, detail, project, point, course, tiles, overviewPlaces;
    let pending, relabel, nextRead, nextLabel;
    function showLabels() {
      clearTimeout(relabel);
      relabel = null;
      if (!point || !tiles) return;
      nextLabel = performance.now() + 230;
      const [first, second] = labels(tiles, point, course);
      if (title.textContent !== first) title.textContent = first;
      if (detail.textContent !== second) detail.textContent = second;
    }
    function read() {
      pending = null;
      nextRead = performance.now() + 1100;
      try {
        tiles = readTiles(map, overviewPlaces);
      } catch {
        // The vector source can be temporarily unavailable during a style switch.
        tiles = { places: overviewPlaces, roads: [] };
      }
      showLabels();
    }
    function queued(event) {
      if (event && event.sourceId !== 'land') return;
      if (pending == null) pending = setTimeout(read, Math.max(50, nextRead - performance.now()));
    }
    function stop() {
      map?.off('sourcedata', queued);
      clearTimeout(pending);
      clearTimeout(relabel);
      card?.remove();
      pending = relabel = point = tiles = overviewPlaces = map = card = marker = title = detail = project = null;
    }
    function start(source, points) {
      stop();
      if (!points.length) return;
      map = source;
      // Capture names while the previous wide framing is still available.
      // At street scale the town centre may lie outside the visible tiles.
      try {
        overviewPlaces = readPlaces(map);
      } catch {
        overviewPlaces = [];
      }
      const route = overview(points);
      project = route.project;
      card = document.createElement('aside');
      card.id = 'locator';
      card.setAttribute('aria-label', 'Position sur le parcours');
      card.innerHTML = `
        <svg viewBox="0 0 82 72" role="img" aria-label="Tracé orienté au nord">
          <path fill="currentColor" d="M9 5l4 9-4-2-4 2z"/>
          <text x="9" y="23" text-anchor="middle" fill="currentColor">N</text>
          <path class="locator-line" d="${route.path}"/>
          <g>
            <circle r="8" fill="var(--action)" stroke="var(--base)" stroke-width="1.8"/>
            <path d="M0 -5.3L4.1 4.5 0 2.4 -4.1 4.5Z" fill="var(--actionInk)"/>
          </g>
        </svg>
        <div><b></b><small></small></div>`;
      marker = card.querySelector('g');
      title = card.querySelector('b');
      detail = card.querySelector('small');
      document.getElementById('ride').append(card);
      nextRead = nextLabel = 0;
      map.on('sourcedata', queued);
      queued();
      update(points[0], 0);
    }
    function update(position, bearing) {
      if (!card || !position) return;
      point = position;
      course = bearing;
      const [x, y] = project(point);
      marker.setAttribute('transform', `translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${Math.round(bearing || 0)})`);
      // One trailing update covers a paused replay and scrubbing, too.
      if (tiles && relabel == null) relabel = setTimeout(showLabels, Math.max(0, nextLabel - performance.now()));
    }
    return { start, update, stop };
  }

  return { create, overview, labels, readTiles };
})();
if (typeof module !== 'undefined') module.exports = RideLocator;
