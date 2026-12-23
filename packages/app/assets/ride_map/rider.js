'use strict';
let atlasMap, atlasBounds, atlasReduced, atlasSelection, atlasRoutes, atlasPasses;
function resetRides() {
  atlasRoutes = [];
  atlasSelection = null;
}
function addRide(index, line) {
  (atlasRoutes[index] ??= []).push(line);
}

function rideFeatures(selected) {
  const features = [];
  for (const [index, lines] of atlasRoutes.entries()) {
    if (selected !== null && index !== selected) continue;
    features.push({
      type: 'Feature', properties: {index},
      geometry: {type: 'MultiLineString', coordinates: lines},
    });
  }
  return {type: 'FeatureCollection', features};
}

function rideStops(selected) {
  const lines = selected === null ? atlasRoutes : [atlasRoutes[selected]];
  const features = [];
  for (const route of lines) {
    const last = route[route.length - 1];
    for (const [kind, point] of [['start', route[0][0]], ['finish', last[last.length - 1]]]) {
      features.push({type:'Feature', properties:{kind}, geometry:{type:'Point', coordinates:point}});
    }
  }
  return {type: 'FeatureCollection', features};
}

function passFeatures(selected) {
  const unique = new Map();
  // Prefer the side facing the centre after each change of framing.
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
  const x = Math.min(42, canvas.clientWidth * .12);
  const y = Math.min(48, canvas.clientHeight * .15);
  atlasMap.fitBounds(atlasBounds[atlasSelection ?? 'all'], {
    padding: {top:y,right:x,left:x,bottom:Math.min(76, y * 1.65)},
    maxZoom:15, duration: first || atlasReduced ? 0 : 550,
  });
}

function showRide(index) {
  if (!atlasMap || (index !== null && !atlasRoutes[index])) return;
  if (index !== atlasSelection) {
    atlasSelection = index;
    atlasMap.getSource('route').setData(rideFeatures(index));
    atlasMap.getSource('stops').setData(rideStops(index));
    atlasMap.getSource('visited').setData(passFeatures(index));
  }
  fitRides();
}

function openRides(day, reduced, selected = null, passes = []) {
  try {
    atlasReduced = reduced;
    atlasPasses = passes;
    atlasSelection = selected;
    atlasBounds = {all: new maplibregl.LngLatBounds()};
    for (const [index, lines] of atlasRoutes.entries()) {
      const bounds = new maplibregl.LngLatBounds();
      for (const line of lines) for (const point of line) bounds.extend(point);
      atlasBounds[index] = bounds;
      atlasBounds.all.extend(bounds);
    }
    const style = rideStyle(day, []);
    // Leave the full network available for hit testing, even while focused.
    style.sources.network = {type:'geojson',data:rideFeatures(null)};
    style.sources.route.data = selected === null ? style.sources.network.data : rideFeatures(selected);
    const stroke = style.layers.find(layer => layer.id === 'path');
    stroke.paint['line-color'] = day ? '#007a69' : '#56f4ce';
    stroke.paint['line-width'] = byZoom(6, 3.2, 10, 3.8);
    style.layers.find(layer => layer.id === 'outline').paint['line-width'] = byZoom(6, 6.4, 10, 8);
    style.layers.splice(style.layers.findIndex(l => l.id === 'routeShade'), 0, {
      id:'network', source:'network', type:'line',
      layout:{'line-join':'round','line-cap':'round'},
      paint:{'line-width': 3, 'line-opacity':.4, 'line-color':day ? '#056b78' : '#b5e8ff'},
    });
    // Let MapLibre group overlapping stops at country scale. The full route
    // geometry stays independent, including for taps on overlapping rides.
    style.sources.stops = {
      type:'geojson', data:rideStops(selected),
      cluster:true, clusterRadius:14, clusterMaxZoom:8,
      clusterProperties:{ starts:['+', ['case',['==',['get','kind'],'start'],1,0]] },
    };
    const start = ['case',['has','point_count'],['>', ['get','starts'],0],['==',['get','kind'],'start']];
    style.layers.push({id:'stops',type:'circle',source:'stops',paint:{
      'circle-radius':byZoom(6, ['case',start,4.5,3.4], 10, ['case',start,6,4]),
      'circle-color':['case',start,'#effff9','#ffa766'],
      'circle-stroke-width':2,'circle-stroke-color':'#0a1e2b',
    }}, {
      id:'mixed-stops',type:'circle',source:'stops',
      filter:['all',['has','point_count'],['>', ['get','starts'],0],['<',['get','starts'],['get','point_count']]],
      paint:{'circle-radius':2.8,'circle-color':'#ffa766'},
    });
    style.sources.visited = {type:'geojson',data:passFeatures(selected)};
    style.layers.push({
      id:'visited', type:'circle', source:'visited',
      paint:{'circle-radius':4.5,'circle-color':'#ffb776','circle-stroke-width':2,'circle-stroke-color':'#102430'},
    }, {
      id:'visited-names',type:'symbol',source:'visited',
      layout:{
        'text-field':['get','name'],'text-font':['Noto Sans Bold'],'text-size':12,
        'text-anchor':['get','anchor'],'text-radial-offset':1.2,'text-padding':8,'text-max-width':9,
      },
      paint:{'text-color':day ? '#883a12' : '#ffcc98','text-halo-color':day ? '#fffdf1' : '#10232f','text-halo-width':2},
    });
    atlasMap = new maplibregl.Map({container:'map',style,attributionControl:false,
      pixelRatio:Math.min(2,devicePixelRatio),center:atlasBounds[selected ?? 'all'].getCenter(),zoom:8});
    fitRides(true);
    atlasMap.on('style.load', () => {
      atlasMap.addImage('ripples',ripples(),{pixelRatio:2});
      atlasMap.addImage('clearance',new ImageData(16,16));
    });
    let ready = false;
    atlasMap.on('sourcedata', e => {
      if (!ready && e.sourceId === 'land' && e.tile && e.tile.state === 'loaded') {
        ready = true;
        console.info('rider:ready');
      }
    });
    atlasMap.on('click', ({point: {x,y}}) => {
      if (!ready) return;
      // Try a precise hit before expanding to a finger-sized target.
      for (const r of [2, 14]) {
        const hits = atlasMap.queryRenderedFeatures([[x-r,y-r],[x+r,y+r]],{layers:['network']});
        const hit = hits.find(h => h.properties.index !== atlasSelection) ?? hits[0];
        if (hit) {
          console.info('rider:select:' + hit.properties.index);
          break;
        }
      }
    });
    // The Flutter detail panel changes the map's available height.
    atlasMap.on('resize', () => fitRides(!ready));
    atlasMap.on('webglcontextlost', () => console.info('rider:failed'));
  } catch { console.info('rider:failed'); }
}
