'use strict';
let atlasMap, atlasBounds, atlasReduced, atlasSelection, atlasRoutes, atlasPasses, atlasVisits;
let atlasPaper, atlasDepartments;
const selectedLayers = ['route-clearance','routeShade','outline','path','stitches'];
// The Android WebView listens to the console. The web host connects the iframe directly.
function notifyAtlas(event, index) {
  console.info('rider:' + event + (index == null ? '' : ':' + index));
  globalThis.onAtlasEvent?.(event, index);
}

function resetRides() {
  atlasRoutes = [];
  atlasSelection = null;
}
function addRide(index, line) {
  (atlasRoutes[index] ??= []).push(line);
}

function rideFeatures() {
  const features = [];
  for (const [index, lines] of atlasRoutes.entries()) {
    features.push({
      type: 'Feature', properties: {index},
      geometry: {type: 'MultiLineString', coordinates: lines},
    });
  }
  return {type: 'FeatureCollection', features};
}

function selectedRoute(index) {
  return index === null ? null : ['==', ['get','index'], index];
}

function rideStops(selected) {
  const lines = selected === null ? atlasRoutes : [atlasRoutes[selected]];
  const features = [];
  for (const route of lines) {
    const last = route[route.length - 1];
    const start = route[0][0], finish = last[last.length - 1];
    // At street zoom the clustering source returns individual points. A
    // closed loop still needs both inks even when one icon hides the other.
    const loop = Math.hypot((start[0]-finish[0])*Math.cos(start[1]*Math.PI/180),start[1]-finish[1])*111320 < 15;
    for (const [kind, point] of [['start', start], ['finish', finish]]) {
      features.push({type:'Feature', properties:{kind,loop}, geometry:{type:'Point', coordinates:point}});
    }
  }
  return {type: 'FeatureCollection', features};
}

function passFeatures(selected) {
  const unique = new Map();
  const center = atlasBounds[selected ?? 'all'].getCenter().lng;
  for (const [index, name, x, y] of atlasPasses) {
    if (selected !== null && index !== selected) continue;
    unique.set(x + ',' + y, {
      type:'Feature', properties:{name, anchor:x > center ? 'right' : 'left'}, geometry:{type:'Point',coordinates:[x,y]},
    });
  }
  return {type:'FeatureCollection', features:[...unique.values()]};
}

function fitRides(first = false) {
  if (!atlasMap) return;
  const canvas = atlasMap.getCanvas();
  // Same Mercator frame as AtlasSketch (78% of width, 73% of height).
  const x = canvas.clientWidth * .11;
  const y = canvas.clientHeight * .135;
  // In a narrow iframe attribution can wrap over the last route marker.
  const bottom = globalThis.onAtlasEvent
    ? Math.max(y, (document.querySelector('footer')?.offsetHeight ?? 0) + 22)
    : y;
  atlasMap.fitBounds(atlasBounds[atlasSelection ?? 'all'], {
    padding: {top:y,right:x,left:x,bottom},
    maxZoom:15, duration: first || atlasReduced ? 0 : 550,
  });
}

function explored(index) {
  const names = index === null ? [...new Set(atlasVisits.flat())] : atlasVisits[index];
  return ['in', ['get','name'], ['literal', names]];
}

function showRide(index, viewport) {
  if (!atlasMap || (index !== null && !atlasRoutes[index])) return;
  if (index !== atlasSelection) {
    atlasSelection = index;
    for (const layer of selectedLayers) atlasMap.setFilter(layer, selectedRoute(index));
    atlasMap.getSource('stops').setData(rideStops(index));
    atlasMap.getSource('visited').setData(passFeatures(index));
    // Keep the large source and its tile index across selections.
    for (const layer of ['explored', 'explored-edge']) atlasMap.setFilter(layer, explored(index));
  }
  fitRides(Boolean(viewport));
  if (viewport) {
    // Continue a pinch/pan started on the native atlas during tile loading.
    const [scale, x, y] = viewport;
    const canvas = atlasMap.getCanvas();
    atlasMap.jumpTo({
      center: atlasMap.unproject([(canvas.clientWidth / 2 - x) / scale, (canvas.clientHeight / 2 - y) / scale]),
      zoom: atlasMap.getZoom() + Math.log2(scale),
    });
  }
}

function departmentLayers(style, rows, {colors:c, tones}, selected) {
  const shapes = [], labels = [];
  for (const [name, rings, label] of rows) {
    // One polygon per island, with its own interior rings and a shared ink.
    const coordinates = rings.map(deltas => {
      let x = 0, y = 0;
      const points = [];
      for (let i = 0; i < deltas.length; i += 2) {
        x += deltas[i];
        y += deltas[i+1];
        points.push([x / 10000, y / 10000]);
      }
      return points;
    });
    const tone = tones[name];
    shapes.push({
      type:'Feature', properties:{name, tint:c.tints[tone], visited:c.visited[tone]},
      geometry:{type:'Polygon',coordinates},
    });
    if (label) labels.push({type:'Feature',properties:{name},geometry:{type:'Point',coordinates:label}});
  }
  const geo = features => ({type:'geojson',data:{type:'FeatureCollection',features}});
  style.sources.departments = {...geo(shapes), maxzoom:11};
  style.sources['department-names'] = geo(labels);
  const fill = (id, property) => ({
    id, source:'departments', type:'fill',
    paint:{'fill-color':['get',property], 'fill-opacity':byZoom(7,.98,9,.84,11,.48,14,.14)},
  });
  const border = (id, color, width, opacity) => ({
    id, source:'departments', type:'line', layout:smooth,
    paint:{'line-color':color, 'line-width':width, 'line-opacity':opacity},
  });
  const shade = border('edge-shade',c.shade,1.65,.23);
  shade.paint['line-translate'] = [.55,1];
  style.layers.splice(style.layers.findIndex(l => l.id === 'shadows'), 0,
    fill('departments','tint'),
    {...fill('explored','visited'), filter:explored(selected)},
    shade, border('edge-light',c.light,1.8,.85), border('edge-ink',c.edge,.65,.89),
    {...border('explored-edge',c.trail,1.15,.78),filter:explored(selected)},
  );
  style.layers.splice(style.layers.findIndex(l => l.id === 'route-clearance'), 0, {
    id:'department-names', type:'symbol', source:'department-names', minzoom:5, maxzoom:10,
    layout:{
      'text-field':['upcase',['get','name']], 'text-font':['Noto Sans Bold'],
      'text-size':byZoom(6,10,9,13), 'text-letter-spacing':.11, 'text-padding':13,
      'text-max-width':12,
    },
    paint:{'text-color':c.ink,'text-opacity':.88,'text-halo-color':c.paper,'text-halo-width':.9},
  });
}

function paperStyle(day, selected, paper, rows) {
  const c = paper.colors;
  setRideClub(c.club, document.documentElement, day);
  const style = rideStyle(day, []);
  const layer = id => style.layers.find(l => l.id === id);
  layer('base').paint['background-color'] = c.land;
  layer('lake').paint['fill-color'] = c.water;
  layer('altitude').paint['color-relief-opacity'] = byZoom(7,.05,10,.4,14,.12);
  layer('shadows').paint['hillshade-exaggeration'] = byZoom(7,.085,10,.23,15,.14);
  layer('rivers').paint['line-opacity'] = byZoom(7,.38,10,.95);
  layer('frontiers').paint['line-color'] = c.edge;
  if (paper.visits.some(names => names.length)) layer('cities').minzoom = 8;
  departmentLayers(style, rows, paper, selected);

  // Keep a single tile index. The faint network doubles as a hit target
  // regardless of the filter on the foreground ink.
  style.sources.route.data = rideFeatures();
  Object.assign(layer('routeShade').paint, {
    'line-color':c.shade, 'line-width':byZoom(6,6.8,10,8.8),
    'line-opacity':.32, 'line-translate':[.45,1], 'line-blur':.6,
  });
  Object.assign(layer('outline').paint, {'line-color':c.paper, 'line-width':byZoom(6,5.8,10,7.8)});
  Object.assign(layer('path').paint, {'line-color':c.trail, 'line-width':byZoom(6,3,10,5)});
  style.layers.splice(style.layers.findIndex(l => l.id === 'routeShade'), 0, {
    id:'network', source:'route', type:'line', layout:smooth,
    paint:{'line-width':2,'line-opacity':.35,'line-color':c.trail},
  });
  style.layers.push({
    id:'stitches', source:'route', type:'line', layout:smooth,
    paint:{'line-width':1.1,'line-color':c.paper,'line-dasharray':[3,6],'line-opacity':byZoom(7,0,8,1)},
  });

  // Let MapLibre collide pass and stop symbols, without hiding any GPS leg.
  style.sources.stops = {
    type:'geojson', data:rideStops(selected),
    cluster:true, clusterRadius:15, clusterMaxZoom:8,
    clusterProperties:{ starts:['+', ['case',['==',['get','kind'],'start'],1,0]] },
  };
  style.sources.visited = {type:'geojson',data:passFeatures(selected)};
  style.layers.push({
    id:'visited-names',type:'symbol',source:'visited',
    layout:{
      'icon-image':'paper-label', 'icon-text-fit':'both', 'icon-text-fit-padding':[4,6,4,6],
      'text-field':['get','name'],'text-font':['Noto Sans Bold'],'text-size':12,
      'text-anchor':['get','anchor'],'text-radial-offset':1.65,'text-padding':10,
      'text-max-width':14,
    },
    paint:{'text-color':c.copper},
  }, {
    id:'stops',type:'symbol',source:'stops',
    layout:{
      'icon-image':['case', ['has','point_count'],
        ['case',['==',['get','starts'],0],'finish',['==',['get','starts'],['get','point_count']],'start','loop'],
        ['==',['get','loop'],true],'loop',['get','kind']],
      'icon-padding':1,
    },
  }, {
    id:'visited',type:'symbol',source:'visited',
    layout:{'icon-image':'finish', 'icon-padding':1},
  });
  if (selected !== null) {
    for (const id of selectedLayers) layer(id).filter = selectedRoute(selected);
  }
  return style;
}

// Changing the system theme should not recreate the WebView, reset a zoom
// gesture, or transmit the entire collection across the bridge again.
function recolorRides(day, colors) {
  try {
    atlasPaper.colors = colors;
    atlasMap.setStyle(paperStyle(day, atlasSelection, atlasPaper, atlasDepartments), {diff:false});
  } catch { notifyAtlas('failed'); }
}

function paperIcon(c, kind) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 32;
  const ctx = canvas.getContext('2d');
  ctx.scale(2,2);
  if (kind === 'paper-label') {
    ctx.fillStyle = c.paper;
    ctx.beginPath();
    if (ctx.roundRect) ctx.roundRect(0,0,16,16,4);
    else ctx.rect(0,0,16,16);
    ctx.fill();
    return ctx.getImageData(0,0,32,32);
  }
  const dot = (radius,color) => {
    ctx.beginPath();
    ctx.arc(8,8,radius,0,2*Math.PI);
    ctx.fillStyle = color;
    ctx.fill();
  };
  const radius = kind === 'finish' ? 4 : 5;
  dot(radius + 2.35,c.paper);
  dot(radius + 1.35,c.ink);
  dot(radius,kind === 'finish' ? c.pin : c.paper);
  if (kind === 'loop') dot(3.3,c.pin);
  return ctx.getImageData(0,0,32,32);
}

function openRides(day, reduced, selected, passes, paper, departments) {
  try {
    atlasReduced = reduced;
    atlasPasses = passes;
    atlasSelection = selected;
    atlasVisits = paper.visits;
    atlasPaper = paper;
    atlasDepartments = departments;
    atlasBounds = {all: new maplibregl.LngLatBounds()};
    for (const [index, lines] of atlasRoutes.entries()) {
      const bounds = new maplibregl.LngLatBounds();
      for (const line of lines) for (const point of line) bounds.extend(point);
      atlasBounds[index] = bounds;
      atlasBounds.all.extend(bounds);
    }
    const style = paperStyle(day, selected, paper, departments);
    atlasMap = new maplibregl.Map({container:'map',style,attributionControl:false,
      pixelRatio:Math.min(2,devicePixelRatio),center:atlasBounds[selected ?? 'all'].getCenter(),zoom:8});
    fitRides(true);
    atlasMap.on('style.load', () => {
      atlasMap.addImage('ripples',ripples(),{pixelRatio:2});
      atlasMap.addImage('clearance',new ImageData(16,16));
      atlasMap.addImage('paper-label',paperIcon(paper.colors,'paper-label'),{
        pixelRatio:2,stretchX:[[10,22]],stretchY:[[10,22]],
      });
      for (const id of ['start','finish','loop']) {
        atlasMap.addImage(id,paperIcon(paper.colors,id),{pixelRatio:2});
      }
    });
    let ready = false, land = false;
    atlasMap.on('sourcedata', e => {
      if (e.sourceId === 'land' && e.tile?.state === 'loaded') land = true;
    });
    // The first vector tile may arrive well before the locally indexed atlas.
    atlasMap.on('render', () => {
      // The web atlas can already be explored with the bundled geography when tiles are offline.
      if (!ready && (land || globalThis.onAtlasEvent) &&
          ['departments','route','stops','visited'].every(id => atlasMap.isSourceLoaded(id))) {
        ready = true;
        notifyAtlas('ready');
      }
    });
    atlasMap.on('click', ({point: {x,y}}) => {
      if (!ready) return;
      for (const r of [2, 14]) {
        const hits = atlasMap.queryRenderedFeatures([[x-r,y-r],[x+r,y+r]],{layers:['network']});
        const hit = hits.find(h => h.properties.index !== atlasSelection) ?? hits[0];
        if (hit) {
          notifyAtlas('select', hit.properties.index);
          break;
        }
      }
    });
    atlasMap.on('resize', () => fitRides(!ready));
    atlasMap.on('webglcontextlost', () => notifyAtlas('failed'));
  } catch { notifyAtlas('failed'); }
}
