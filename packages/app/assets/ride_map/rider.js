'use strict';
let atlasMap, atlasBounds, atlasReduced, atlasLines = [];
function resetRides() { atlasLines = []; }
function addRide(line) { atlasLines.push(line); }
function fitRides(first = false) {
  atlasMap?.fitBounds(atlasBounds, { padding: {top:52,right:32,left:32,bottom:72},
    maxZoom:15, duration: first || atlasReduced ? 0 : 550 });
}
function openRides(day, reduced) {
  try {
    atlasReduced = reduced;
    const style = rideStyle(day, []);
    style.sources.route.data = {type:'MultiLineString',coordinates:atlasLines};
    const stroke = style.layers.find(layer => layer.id === 'path');
    stroke.paint['line-color'] = day ? '#007a69' : '#56f4ce';
    stroke.paint['line-width'] = 3.8;
    const stops = atlasLines.flatMap(line => [line[0],line[line.length - 1]]);
    style.sources.stops = {type:'geojson',data:{type:'MultiPoint',coordinates:stops}};
    style.layers.push({id:'stops',type:'circle',source:'stops',paint:{
      'circle-radius':4.5,'circle-color':'#ffa766','circle-stroke-width':2,'circle-stroke-color':'#0a1e2b'
    }});
    atlasBounds = new maplibregl.LngLatBounds();
    for (const line of atlasLines) for (const p of line) atlasBounds.extend(p);
    atlasMap = new maplibregl.Map({container:'map',style,attributionControl:false,
      pixelRatio:Math.min(2,devicePixelRatio),center:atlasBounds.getCenter(),zoom:8});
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
    atlasMap.on('webglcontextlost', () => console.info('rider:failed'));
  } catch { console.info('rider:failed'); }
}
