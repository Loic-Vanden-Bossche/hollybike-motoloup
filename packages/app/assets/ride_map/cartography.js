// The same layers are used on the live map, the replay and its cached background.
const zoomScale = (z10, z14) => ['interpolate', ['linear'], ['zoom'], 10, z10, 14, z14];
const byZoom = (...stops) => ['interpolate', ['linear'], ['zoom'], ...stops];
const smooth = { 'line-join': 'round', 'line-cap': 'round' };
const named = ['coalesce', ['get', 'name:fr'], ['get', 'name']];
const isClass = (...classes) => ['in', 'class', ...classes];
function vector(id, type, sourceLayer, paint, filter, layout, minzoom = 0) {
  return {
    id,
    type,
    source: 'land',
    'source-layer': sourceLayer,
    paint,
    ...(filter ? { filter } : {}),
    ...(layout ? { layout } : {}),
    minzoom,
  };
}

// Terrain tint and contours share one GPU ramp and the same elevation tiles
// as hillshading. No contour geometry to fetch or recalculate during replay.
function terrainRamp(light) {
  const stops = light
    ? [
        [0, 229, 234, 222],
        [300, 212, 228, 209],
        [850, 159, 201, 180],
        [1500, 155, 183, 166],
        [2300, 219, 207, 177],
        [3200, 250, 247, 233],
      ]
    : [
        [0, 18, 33, 45],
        [300, 22, 44, 55],
        [850, 25, 70, 75],
        [1500, 42, 89, 92],
        [2300, 84, 116, 124],
        [3200, 160, 184, 192],
      ];
  function tint(altitude, contrast = 0) {
    const i = stops.findIndex((stop) => stop[0] > altitude);
    const hi = stops[i < 0 ? stops.length - 1 : i],
      lo = stops[i > 0 ? i - 1 : 0];
    const f = i < 0 || i === 0 ? 1 : (altitude - lo[0]) / (hi[0] - lo[0]);
    const rgb = [1, 2, 3].map((k) => Math.round(lo[k] + (hi[k] - lo[k]) * f + contrast));
    return 'rgb(' + rgb.join(',') + ')';
  }
  const ramp = ['interpolate', ['linear'], ['elevation'], 0, tint(0)];
  for (let m = 150; m <= 3300; m += 150) {
    const strength = m % 600 === 0 ? 49 : 33;
    ramp.push(m - 12, tint(m), m, tint(m, light ? -strength : strength), m + 12, tint(m));
  }
  return ramp;
}

function rideLayers(light) {
  const c = light
    ? {
        base: '#e8eee6',
        forest: '#72aa91',
        town: '#f3f1e8',
        water: '#62bcca',
        coast: '#c3f6eb',
        river: '#55afc0',
        waterInk: '#145e72',
        shadow: '#355961',
        sun: '#fff9da',
        road: '#ffffff',
        main: '#fffcf2',
        edge: '#9fafa9',
        building: '#c8d6d3',
        ink: '#193e47',
        text: '#49615f',
        halo: '#f3f6ea',
        peak: '#285744',
        trace: '#fafffb',
        next: '#427276',
      }
    : {
        base: '#132333',
        forest: '#12605a',
        town: '#1e3341',
        water: '#0c3449',
        coast: '#4a97a9',
        river: '#196577',
        waterInk: '#99ccdf',
        shadow: '#020d1b',
        sun: '#83c7af',
        road: '#506575',
        main: '#92a5ac',
        edge: '#0f2231',
        building: '#344d5c',
        ink: '#e1efeb',
        text: '#a6c1bc',
        halo: '#10242e',
        peak: '#a4d5c6',
        trace: '#031826',
        next: '#a0c4ca',
      };
  const road = (id, classes, color, width, from, opacity) =>
    vector(
      id,
      'line',
      'transportation',
      { 'line-color': color, 'line-width': width, 'line-opacity': opacity },
      ['all', isClass(...classes), ['!=', 'brunnel', 'tunnel']],
      smooth,
      from,
    );
  const route = (id, color, width, opacity = 1, blur = 0) => ({
    id,
    source: 'route',
    type: 'line',
    layout: smooth,
    paint: { 'line-width': width, 'line-color': color, 'line-opacity': opacity, 'line-blur': blur },
  });
  const text = (color, size, bold = false) => ({
    paint: { 'text-color': color, 'text-halo-color': c.halo, 'text-halo-width': 1.45, 'text-halo-blur': 0.6 },
    layout: {
      'text-field': named,
      'text-font': [bold ? 'Noto Sans Bold' : 'Noto Sans Regular'],
      'text-size': size,
      'text-padding': 12,
      'text-max-width': 10,
      'text-letter-spacing': 0.035,
      'symbol-sort-key': ['coalesce', ['get', 'rank'], 9],
    },
  });
  const city = text(c.ink, zoomScale(12, 16), true);
  const village = text(c.text, zoomScale(10, 13));
  const summit = text(c.peak, zoomScale(10, 12), true);
  const major = ['primary', 'trunk', 'motorway'];
  const mid = ['secondary', 'tertiary'];
  return [
    { id: 'base', type: 'background', paint: { 'background-color': c.base } },
    {
      id: 'altitude',
      type: 'color-relief',
      source: 'shading',
      paint: {
        'color-relief-color': terrainRamp(light),
        'color-relief-opacity': byZoom(6, 0.55, 9, 1, 13, 0.95, 16, 0.22),
      },
    },
    vector(
      'groves',
      'fill',
      'landcover',
      { 'fill-color': c.forest, 'fill-opacity': zoomScale(0.13, 0.3) },
      isClass('wood', 'forest'),
    ),
    vector(
      'districts',
      'fill',
      'landuse',
      { 'fill-color': c.town, 'fill-opacity': zoomScale(0.36, 0.86) },
      isClass('residential', 'commercial', 'industrial'),
    ),
    {
      id: 'shadows',
      source: 'shading',
      type: 'hillshade',
      paint: {
        'hillshade-method': 'combined',
        'hillshade-shadow-color': c.shadow,
        'hillshade-highlight-color': c.sun,
        'hillshade-exaggeration': byZoom(6, 0.24, 10, light ? 0.26 : 0.39, 13, light ? 0.33 : 0.44, 16, 0.18),
        'hillshade-illumination-direction': 315,
        'hillshade-illumination-altitude': 42,
        'hillshade-illumination-anchor': 'map',
      },
    },
    vector(
      'parks',
      'fill',
      'landuse',
      { 'fill-color': light ? '#97cfae' : '#246052', 'fill-opacity': byZoom(11, 0, 14, 0.62) },
      isClass('recreation_ground', 'park', 'cemetery', 'garden', 'grass', 'village_green'),
      null,
      11,
    ),
    vector(
      'rivers',
      'line',
      'waterway',
      { 'line-color': c.river, 'line-width': zoomScale(0.8, 2) },
      isClass('river', 'canal'),
      smooth,
    ),
    vector('lake', 'fill', 'water', { 'fill-color': c.water }),
    vector(
      'water-grain',
      'fill',
      'water',
      { 'fill-pattern': 'ripples', 'fill-opacity': light ? 0.12 : 0.095 },
      null,
      null,
      8,
    ),
    vector(
      'shallows',
      'line',
      'water',
      {
        'line-color': c.coast,
        'line-width': zoomScale(5, 11),
        'line-offset': zoomScale(1.8, 4),
        'line-opacity': 0.32,
        'line-blur': zoomScale(2, 5),
      },
      null,
      smooth,
      8,
    ),
    vector(
      'shore',
      'line',
      'water',
      { 'line-color': c.coast, 'line-width': zoomScale(0.9, 1.8), 'line-opacity': 0.68 },
      null,
      smooth,
      8,
    ),
    vector(
      'rail',
      'line',
      'transportation',
      { 'line-color': c.edge, 'line-width': byZoom(12, 0.6, 16, 2), 'line-dasharray': [4, 2] },
      isClass('rail'),
      smooth,
      12,
    ),
    vector(
      'block-shadows',
      'fill',
      'building',
      { 'fill-color': c.edge, 'fill-translate': [1, 1.5], 'fill-opacity': byZoom(14, 0, 16, 0.65) },
      null,
      null,
      14,
    ),
    vector(
      'blocks',
      'fill',
      'building',
      { 'fill-color': c.building, 'fill-opacity': byZoom(13, 0, 15, 1) },
      null,
      null,
      13,
    ),
    road(
      'street-edge',
      ['minor', 'service', 'residential'],
      c.edge,
      byZoom(13, 1.5, 15, 4, 18, 11),
      13,
      zoomScale(0.2, 0.48),
    ),
    road(
      'streets',
      ['minor', 'service', 'residential'],
      c.road,
      byZoom(12, 0.6, 15, 2.4, 18, 9),
      12,
      zoomScale(0.1, 0.96),
    ),
    road('secondary-edge', mid, c.edge, byZoom(10, 1, 14, 4.7, 18, 15), 11, zoomScale(0.1, 0.6)),
    road('secondary', mid, c.road, byZoom(10, 0.65, 14, 3.3, 18, 13), 9, zoomScale(0.46, 0.93)),
    road('artery-edge', major, c.edge, byZoom(10, 2.2, 14, 6.6, 18, 18), 7, zoomScale(0.64, 0.9)),
    road(
      'artery',
      major,
      byZoom(11, c.main, 15, light ? '#f8cb91' : '#c79473'),
      byZoom(10, 1.05, 14, 4.9, 18, 16),
      7,
      zoomScale(0.75, 1),
    ),
    vector(
      'tunnels',
      'line',
      'transportation',
      { 'line-color': c.main, 'line-width': zoomScale(1, 3), 'line-opacity': 0.56, 'line-dasharray': [2, 2] },
      ['all', isClass(...major, ...mid), ['==', 'brunnel', 'tunnel']],
      smooth,
      10,
    ),
    vector(
      'street-labels',
      'symbol',
      'transportation_name',
      village.paint,
      isClass(...major, ...mid, 'minor'),
      {
        ...village.layout,
        'symbol-placement': 'line',
        'symbol-spacing': 340,
        'text-size': byZoom(14, 11, 17, 13),
        'text-letter-spacing': 0.02,
      },
      14,
    ),
    vector(
      'villages',
      'symbol',
      'place',
      village.paint,
      isClass('village'),
      { ...village.layout, 'text-padding': 20 },
      11.6,
    ),
    vector(
      'peaks',
      'symbol',
      'mountain_peak',
      summit.paint,
      ['all', ['==', 'class', 'peak'], ['has', 'ele'], ['<=', 'rank', 2]],
      {
        ...summit.layout,
        'text-field': ['concat', '▲  ', ['number-format', ['get', 'ele'], { locale: 'fr-FR' }], ' m'],
        'text-padding': 18,
      },
      9.8,
    ),
    vector(
      'passes',
      'symbol',
      'mountain_peak',
      summit.paint,
      ['all', ['==', 'class', 'saddle'], ['has', 'name']],
      { ...summit.layout, 'text-field': named, 'text-padding': 18 },
      12,
    ),
    vector(
      'water-title',
      'symbol',
      'water_name',
      { 'text-color': c.waterInk, 'text-halo-width': 0.8, 'text-halo-color': c.water },
      ['==', '$type', 'LineString'],
      {
        'symbol-placement': 'line',
        'symbol-spacing': 400,
        'text-field': ['upcase', named],
        'text-font': ['Noto Sans Regular'],
        'text-size': zoomScale(10, 13),
        'text-letter-spacing': 0.2,
        'text-max-angle': 45,
        'text-padding': 8,
      },
      8,
    ),
    vector(
      'water-point',
      'symbol',
      'water_name',
      { 'text-color': c.waterInk, 'text-halo-width': 0.8, 'text-halo-color': c.water },
      ['==', '$type', 'Point'],
      {
        'text-field': ['upcase', named],
        'text-font': ['Noto Sans Regular'],
        'text-size': 11,
        'text-letter-spacing': 0.14,
        'text-padding': 14,
      },
      11,
    ),
    vector(
      'cities',
      'symbol',
      'place',
      city.paint,
      isClass('city', 'town'),
      { ...city.layout, 'text-padding': 17 },
      6,
    ),
    // MapLibre places symbols in reverse layer order. Reserve a narrow corridor
    // for the ride before placing labels, without testing every replay frame.
    {
      id: 'route-clearance',
      type: 'symbol',
      source: 'route',
      layout: {
        'symbol-placement': 'line',
        'symbol-spacing': 18,
        'icon-image': 'clearance',
        'icon-allow-overlap': true,
        'icon-padding': 1,
      },
    },
    route('routeShade', light ? '#094545' : '#010915', 15, 0.44, 7),
    route('outline', c.trace, 8, 0.95),
    route('path', c.next, 4.4),
  ];
}

function rideStyle(light, points) {
  return {
    version: 8,
    glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    sources: {
      land: { type: 'vector', url: 'https://tiles.openfreemap.org/planet' },
      shading: {
        type: 'raster-dem',
        tiles: ['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'],
        tileSize: 256,
        encoding: 'terrarium',
        maxzoom: 12,
      },
      route: {
        type: 'geojson',
        data: points.length
          ? { type: 'LineString', coordinates: points.map((p) => p.slice(0, 2)) }
          : { type: 'FeatureCollection', features: [] },
        tolerance: 0,
      },
    },
    layers: rideLayers(light),
  };
}

// A small, seamless texture anchored to the water polygons, not the viewport.
function ripples() {
  const tile = document.createElement('canvas');
  tile.width = tile.height = 128;
  const ctx = tile.getContext('2d');
  ctx.lineWidth = 1.6;
  ctx.lineCap = 'round';
  for (let i = 0; i < 32; i++) {
    const x = (i * 43) % 112,
      y = 2 + (i % 16) * 8;
    ctx.beginPath();
    ctx.strokeStyle = i % 3 ? '#cbfff8' : '#003756';
    ctx.moveTo(x, y);
    ctx.lineTo(x + 3 + ((i * 7) % 12), y);
    ctx.stroke();
  }
  return ctx.getImageData(0, 0, 128, 128);
}
