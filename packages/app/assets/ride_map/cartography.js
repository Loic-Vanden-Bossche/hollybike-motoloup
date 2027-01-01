// The same layers are used on the live map, the replay and its cached background.
const zoomScale = (z10, z14) => ['interpolate', ['linear'], ['zoom'], 10, z10, 14, z14];
const byZoom = (...stops) => ['interpolate', ['linear'], ['zoom'], ...stops];
const smooth = { 'line-join': 'round', 'line-cap': 'round' };
const named = ['coalesce', ['get', 'name:fr'], ['get', 'name'], ['get', 'name_int']];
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

// Each bundled document has a single map. Its resolved colors come from
// Flutter, including offline guidance. Never persist one club's settings for
// the next account or send them to a tile provider.
let rideClub = null;

function mapTint(from, to, amount) {
  return '#' + [1, 3, 5].map(i => {
    const a = parseInt(from.slice(i, i + 2), 16);
    const b = parseInt(to.slice(i, i + 2), 16);
    return Math.round(a + (b - a) * amount).toString(16).padStart(2, '0');
  }).join('');
}

function setRideClub(palette, root, light) {
  if (!palette && !rideClub) return;
  rideClub = palette || null;
  const {base, surface, ink, muted, accent, action, accentInk, actionInk} = palette || {};
  const vars = {
    base, surface: surface + 'f5', ink, muted, accent, action, accentInk, actionInk, rim: accent + '4a',
    bg: base, haze: base + 'e8', line: accent + '4a', text: ink, sub: muted,
    mint: accent, aqua: action, warm: action, card: surface, panel: surface,
    dim: muted, edge: accent + '4a', glass: surface + 'f5',
    orange: action, blue: accent, red: action, sun: action, rain: ink,
  };
  root.classList.toggle('club-map', !!palette);
  for (const [name, value] of Object.entries(vars)) {
    if (palette) root.style.setProperty('--' + name, value);
    else root.style.removeProperty('--' + name);
  }
  if (!palette) return;
  const tint = (color, amount) => mapTint(base, color, amount);
  // Roads and terrain stay quieter than the route. An opaque casing keeps
  // the route legible over water, buildings and major roads of the same hue.
  rideClub = {
    ...palette,
    forest: tint(accent, .46), town: surface, water: tint(accent, .34),
    coast: tint(accent, .55), river: tint(accent, .45), waterInk: ink,
    shadow: light ? ink : base, sun: light ? base : ink, road: tint(ink, .32), main: tint(action, .48),
    highway: tint(action, .61), roadInk: ink, edge: tint(ink, .05),
    building: tint(ink, .17), text: ink, halo: base, peak: ink,
    trace: base, next: accent, past: tint(ink, .42),
    towers: tint(accent, .42), roofs: tint(ink, .23),
    ramp: [tint(accent, .79), accent, mapTint(accent, ink, .53), action, mapTint(action, ink, .66)],
  };
}

// Terrain tint and contours share one GPU ramp and the same elevation tiles
// as hillshading. No contour geometry to fetch or recalculate during replay.
function terrainRamp(light) {
  const stops = rideClub
    ? [[0, 0], [300, .04], [850, .14], [1500, .22], [2300, .34], [3200, .5]]
        .map(([altitude, strength]) => {
          const hex = mapTint(rideClub.base, rideClub.accent, strength);
          return [altitude, ...[1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16))];
        })
    : light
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
    return 'rgb(' + rgb.map(c => Math.min(255, Math.max(0, c))).join(',') + ')';
  }
  const ramp = ['interpolate', ['linear'], ['elevation'], 0, tint(0)];
  for (let m = 150; m <= 3300; m += 150) {
    const strength = m % 600 === 0 ? 49 : 33;
    ramp.push(m - 12, tint(m), m, tint(m, light ? -strength : strength), m + 12, tint(m));
  }
  return ramp;
}

function rideLayers(light) {
  const c = rideClub ?? (light
    ? {
        base: '#e8eee6',
        forest: '#60a380',
        town: '#f7f1e6',
        water: '#62bbd3',
        coast: '#c3f6eb',
        river: '#55afc0',
        waterInk: '#145e72',
        shadow: '#355961',
        sun: '#fff9da',
        road: '#ffffff',
        main: '#ffe5ae',
        highway: '#ffbd7c',
        roadInk: '#79461b',
        edge: '#839994',
        building: '#becac9',
        ink: '#14343e',
        text: '#385554',
        halo: '#fffefa',
        peak: '#285744',
        trace: '#fafffb',
        next: '#427276',
      }
    : {
        base: '#132333',
        forest: '#126055',
        town: '#293d4b',
        water: '#0c3449',
        coast: '#4a97a9',
        river: '#196577',
        waterInk: '#99ccdf',
        shadow: '#020d1b',
        sun: '#83c7af',
        road: '#718994',
        main: '#d8b381',
        highway: '#e49460',
        roadInk: '#ffdea7',
        edge: '#0a1c29',
        building: '#405965',
        ink: '#effcfb',
        text: '#c4d9d4',
        halo: '#10242e',
        peak: '#a4d5c6',
        trace: '#031826',
        next: '#a0c4ca',
      });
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
    paint: { 'text-color': color, 'text-halo-color': c.halo, 'text-halo-width': 1.7, 'text-halo-blur': 0.45 },
    layout: {
      'text-field': named,
      'text-font': [bold ? 'Noto Sans Bold' : 'Noto Sans Regular'],
      'text-size': size,
      'text-padding': 8,
      'text-pitch-alignment': 'viewport',
      'text-max-width': 10,
      'text-letter-spacing': 0.035,
      'symbol-sort-key': ['coalesce', ['get', 'rank'], 9],
    },
  });
  // Nearby road and route labels have a narrow collision corridor. Try both
  // sides of it before omitting the name of the town we are crossing.
  const place = {
    'text-variable-anchor': ['center', 'top', 'bottom', 'left', 'right'],
    'text-radial-offset': 1.15,
  };
  const city = text(c.ink, byZoom(5, 11, 9, 14, 14, 17), true);
  const village = text(c.text, byZoom(10, 11, 14, 14));
  const summit = text(c.peak, zoomScale(11, 12), true);
  const reference = text(c.roadInk, byZoom(8, 10, 12, 11, 16, 12), true);
  const height = ['concat', ['number-format', ['get', 'ele'], { locale: 'fr-FR' }], ' m'];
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
        'color-relief-opacity': byZoom(6, 0.55, 9, .92, 12, .78, 16, .18),
      },
    },
    vector(
      'groves',
      'fill',
      'landcover',
      { 'fill-color': c.forest, 'fill-opacity': byZoom(6, .16, 10, .32, 14, .44) },
      isClass('wood', 'forest'),
    ),
    vector(
      'meadows',
      'fill',
      'landcover',
      { 'fill-color': rideClub?.forest ?? (light ? '#c8dc99' : '#3c6154'), 'fill-opacity': zoomScale(.15, .34) },
      isClass('grass', 'farmland'),
      null,
      9,
    ),
    vector(
      'districts',
      'fill',
      'landuse',
      { 'fill-color': c.town, 'fill-opacity': byZoom(7, .45, 10, .78, 14, .94) },
      isClass('residential', 'commercial', 'industrial', 'retail', 'suburb', 'neighbourhood'),
    ),
    {
      id: 'shadows',
      source: 'shading',
      type: 'hillshade',
      paint: {
        'hillshade-method': 'combined',
        'hillshade-shadow-color': c.shadow,
        'hillshade-highlight-color': c.sun,
        'hillshade-exaggeration': byZoom(6, 0.24, 10, light ? 0.26 : 0.39, 13, light ? 0.25 : 0.33, 16, 0.14),
        'hillshade-illumination-direction': 315,
        'hillshade-illumination-altitude': 42,
        'hillshade-illumination-anchor': 'map',
      },
    },
    vector(
      'parks',
      'fill',
      'landuse',
      { 'fill-color': rideClub?.coast ?? (light ? '#97cfae' : '#246052'), 'fill-opacity': byZoom(11, 0, 14, 0.62) },
      isClass('recreation_ground', 'park', 'cemetery', 'garden', 'grass', 'village_green', 'pitch'),
      null,
      11,
    ),
    vector(
      'rivers',
      'line',
      'waterway',
      { 'line-color': c.river, 'line-width': byZoom(7, .75, 12, 1.8, 16, 3.5) },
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
      'frontiers',
      'line',
      'boundary',
      {
        'line-color': rideClub?.past ?? (light ? '#706081' : '#c1abcf'),
        'line-width': byZoom(3, .7, 9, 1.6, 14, 2.4),
        'line-dasharray': [5, 3],
        'line-opacity': .72,
      },
      ['all', ['==', 'admin_level', 2], ['!=', 'maritime', 1]],
      smooth,
      3,
    ),
    vector(
      'rail',
      'line',
      'transportation',
      {
        'line-color': rideClub?.road ?? (light ? '#7a8388' : '#a2adba'),
        'line-width': byZoom(10, .55, 16, 1.4),
        'line-opacity': .6,
        'line-dasharray': [4, 2],
      },
      ['all', isClass('rail'), ['!=', 'brunnel', 'tunnel']],
      smooth,
      10,
    ),
    vector(
      'block-shadows',
      'fill',
      'building',
      { 'fill-color': c.edge, 'fill-translate': [1.5, 2], 'fill-opacity': byZoom(14, .25, 16, .72) },
      null,
      null,
      14,
    ),
    vector(
      'blocks',
      'fill',
      'building',
      { 'fill-color': c.building, 'fill-outline-color': c.edge, 'fill-opacity': byZoom(13, .52, 15, 1) },
      null,
      null,
      13,
    ),
    vector(
      'tracks',
      'line',
      'transportation',
      {
        'line-color': rideClub?.highway ?? (light ? '#937d5d' : '#c2a88f'),
        'line-width': byZoom(13, .8, 17, 1.9),
        'line-opacity': .76,
        'line-dasharray': [3, 3],
      },
      isClass('track'),
      smooth,
      13,
    ),
    road(
      'street-edge',
      ['minor', 'service', 'residential'],
      c.edge,
      byZoom(12, 1.4, 14, 3.5, 16, 6, 18, 13),
      12,
      zoomScale(.35, .68),
    ),
    road(
      'streets',
      ['minor', 'service', 'residential'],
      c.road,
      byZoom(12, .7, 14, 2.2, 16, 4.5, 18, 11),
      12,
      zoomScale(.38, 1),
    ),
    road('secondary-edge', mid, c.edge, byZoom(9, 1.55, 11, 2.4, 14, 5.3, 18, 16), 9, zoomScale(.56, .86)),
    road('secondary', mid, c.road, byZoom(9, .78, 11, 1.35, 14, 3.8, 18, 14), 9, zoomScale(.9, 1)),
    road('artery-edge', major, rideClub?.edge ?? (light ? '#bb905b' : '#3c352e'), byZoom(6, 1.15, 10, 3, 14, 7.3, 18, 20), 6, .9),
    road(
      'artery',
      major,
      ['match', ['get', 'class'], ['motorway', 'trunk'], c.highway, c.main],
      byZoom(6, .6, 10, 1.85, 14, 5.6, 18, 18),
      6,
      1,
    ),
    vector(
      'tunnels',
      'line',
      'transportation',
      { 'line-color': rideClub?.main ?? (light ? '#98785a' : c.main), 'line-width': zoomScale(1.2, 2.4), 'line-opacity': .82, 'line-dasharray': [2, 2] },
      ['all', isClass(...major, ...mid, 'minor'), ['==', 'brunnel', 'tunnel']],
      smooth,
      10,
    ),
    vector(
      'street-labels',
      'symbol',
      'transportation_name',
      village.paint,
      ['all', isClass(...major, ...mid, 'minor', 'residential', 'service'), ['==', '$type', 'LineString'], ['has', 'name']],
      {
        ...village.layout,
        'symbol-placement': 'line',
        'symbol-spacing': 280,
        'text-size': byZoom(13, 11, 17, 14),
        'text-max-angle': 32,
        'text-letter-spacing': 0.02,
      },
      13,
    ),
    vector(
      'neighbourhoods',
      'symbol',
      'place',
      village.paint,
      isClass('hamlet', 'suburb', 'quarter', 'neighbourhood'),
      { ...village.layout, 'text-size': zoomScale(10, 12), 'text-padding': 14, 'text-letter-spacing': .065 },
      12.5,
    ),
    vector(
      'peaks',
      'symbol',
      'mountain_peak',
      summit.paint,
      ['all', ['==', 'class', 'peak'], ['has', 'name'], ['has', 'ele'], ['<=', 'rank', 2]],
      {
        ...summit.layout,
        'text-field': ['concat', named, '\n', height],
        'text-padding': 16,
      },
      9.8,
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
      'villages',
      'symbol',
      'place',
      village.paint,
      isClass('village'),
      { ...village.layout, ...place, 'text-padding': byZoom(10, 16, 13, 8) },
      10,
    ),
    vector(
      'passes',
      'symbol',
      'mountain_peak',
      summit.paint,
      ['all', ['==', 'class', 'saddle'], ['has', 'name']],
      {
        ...summit.layout, ...place,
        'text-field': ['case', ['has', 'ele'], ['concat', named, '\n', height], named],
        'text-padding': 14,
      },
      10.5,
    ),
    vector(
      'road-refs',
      'symbol',
      'transportation_name',
      { ...reference.paint, 'text-halo-width': 2.4, 'text-halo-color': rideClub?.halo ?? (light ? '#fff1cf' : '#3a302a') },
      // The same layer carries exit numbers as points. Keep only the route's
      // reference, upright even when the camera rotates in a bend.
      ['all', isClass(...major, ...mid), ['==', '$type', 'LineString'], ['has', 'ref'], ['<=', 'ref_length', 8]],
      {
        ...reference.layout,
        'text-field': ['get', 'ref'],
        'symbol-placement': 'line',
        'text-rotation-alignment': 'viewport',
        'text-padding': 14,
        'symbol-spacing': 260,
      },
      8,
    ),
    vector(
      'town-centres',
      'circle',
      'place',
      {
        'circle-radius': 2.2, 'circle-color': c.ink, 'circle-stroke-width': 1.3,
        'circle-stroke-color': c.halo, 'circle-pitch-alignment': 'viewport',
      },
      isClass('city', 'town'),
      null,
      8,
    ),
    vector(
      'cities',
      'symbol',
      'place',
      city.paint,
      isClass('city', 'town'),
      {
        ...city.layout,
        'text-padding': 4,
        // A tight loop often runs straight through the town. Try both banks
        // of the route, then a wider offset if its centre is still obstructed.
        'text-variable-anchor-offset': [
          'center', [0, 0], 'top', [0, 1.4], 'bottom', [0, -1.4],
          'left', [1.4, 0], 'right', [-1.4, 0],
          'bottom-left', [1.6, -1.6], 'bottom-right', [-1.6, -1.6],
          'top-left', [1.6, 1.6], 'top-right', [-1.6, 1.6],
          'bottom', [0, -3.6], 'top', [0, 3.6],
        ],
      },
      5,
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
    route('routeShade', rideClub?.shadow ?? (light ? '#094545' : '#010915'), 15, 0.44, 7),
    route('outline', c.trace, 8, 0.95),
    route('path', c.next, 4.4),
  ];
}

// Vector footprints can be merged into a single polygon at z13. At z14+
// OpenMapTiles supplies individual buildings, including elevated parts and
// parent outlines to skip. Keep the route drawn last at every camera angle.
function rideBuildings(style, light) {
  const top = ['max', 0, ['to-number', ['get', 'render_height'], 0]];
  const bottom = ['max', 0, ['to-number', ['get', 'render_min_height'], 0]];
  return {
    ...style,
    light: {
      anchor: 'map',
      position: [1.15, 310, 52],
      color: rideClub?.sun ?? (light ? '#f5fbff' : '#bfdfed'),
      intensity: light ? .42 : .32,
    },
    layers: style.layers.map(layer => layer.id !== 'blocks' ? layer : {
      ...layer,
      type: 'fill-extrusion',
      minzoom: 14,
      filter: ['!', ['in', ['to-string', ['get', 'hide_3d']], ['literal', ['true', '1']]]],
      paint: {
        'fill-extrusion-height': top,
        'fill-extrusion-base': ['min', bottom, top],
        'fill-extrusion-color': [
          'interpolate', ['linear'], top,
          0, rideClub?.building ?? (light ? '#e5ddd0' : '#465d6e'),
          12, rideClub?.roofs ?? (light ? '#c1d5df' : '#5e8190'),
          45, rideClub?.towers ?? (light ? '#95b3bf' : '#78979e'),
        ],
        'fill-extrusion-vertical-gradient': true,
        'fill-extrusion-opacity': byZoom(14, .67, 15, .89, 17, .94),
      },
    }),
  };
}

const mapEconomyKey = 'hollybike.ride.eco';

function readMapEconomy(unavailable = null) {
  try {
    const preference = localStorage.getItem(mapEconomyKey);
    return preference === null ? null : preference === '1';
  } catch {
    return unavailable;
  }
}

function saveMapEconomy(eco) {
  try {
    localStorage.setItem(mapEconomyKey, eco ? '1' : '0');
  } catch {
    // Keep using the selected quality for this view.
  }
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
    ctx.strokeStyle = i % 3 ? rideClub?.ink ?? '#cbfff8' : rideClub?.base ?? '#003756';
    ctx.moveTo(x, y);
    ctx.lineTo(x + 3 + ((i * 7) % 12), y);
    ctx.stroke();
  }
  return ctx.getImageData(0, 0, 128, 128);
}
