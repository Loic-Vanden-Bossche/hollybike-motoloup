const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const test = require('node:test');

function atlas(reduced = false) {
  const events = {}, sources = {}, messages = [], moves = [], hits = [];
  class Bounds {
    points = [];
    extend(p) { this.points.push(...(p.points ?? [p])); }
    getCenter() { return {lng:6,lat:45.5}; }
  }
  class MapView {
    constructor({style}) { Object.assign(sources, style.sources); }
    on(event, cb) { events[event] = cb; }
    getCanvas() { return {clientWidth:320,clientHeight:460}; }
    getSource(key) { return {setData: data => { sources[key].data = data; }}; }
    fitBounds(bounds, opts) { moves.push([bounds.points.length, opts.duration]); }
    queryRenderedFeatures() { return hits.map(index => ({properties:{index}})); }
  }
  const ctx = vm.createContext({
    maplibregl:{Map:MapView, LngLatBounds:Bounds}, devicePixelRatio:2,
    console:{info: msg => messages.push(msg)},
  });
  for (const asset of ['cartography','rider']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/'+asset+'.js'),'utf8'),ctx);
  }
  ctx.resetRides();
  ctx.addRide(0,[[5.9,45.55],[5.91,45.56]]);
  ctx.addRide(0,[[5.93,45.57],[5.94,45.58]]);
  ctx.addRide(1,[[6,45.5],[6.1,45.5]]);
  ctx.openRides(false,reduced,null,[[0,'Col A',5.9,45.55],[1,'Col A',5.9,45.55],[1,'Col B',6.1,45.5]]);
  return {ctx,events,sources,messages,moves,hits};
}

test('Only stops cluster at overview zoom, leaving routes and pass selection intact', () => {
  const {ctx,sources} = atlas();
  assert.equal(sources.stops.cluster,true);
  assert.equal(sources.stops.clusterMaxZoom,8);
  assert.equal(sources.network.cluster,undefined);
  assert.equal(sources.route.cluster,undefined);
  assert.equal(sources.visited.cluster,undefined);
  ctx.showRide(0);
  const [start,finish] = sources.stops.data.features;
  assert.equal(start.properties.kind,'start');
  assert.equal(finish.properties.kind,'finish');
  assert.deepEqual(start.geometry.coordinates,[5.9,45.55]);
  assert.deepEqual(finish.geometry.coordinates,[5.94,45.58]);
});

test('Focus preserves separate GPS segments, filters passes, and restores the network', () => {
  const {ctx,sources,moves} = atlas();
  assert.equal(sources.visited.data.features.length,2);
  assert.equal(sources.visited.data.features[0].properties.anchor,'left');
  assert.equal(sources.visited.data.features[1].properties.anchor,'right');
  assert.equal(sources.stops.data.features.length,4);
  ctx.showRide(0);
  assert.equal(sources.route.data.features[0].geometry.coordinates.length,2);
  assert.equal(sources.network.data.features.length,2);
  assert.equal(sources.stops.data.features.length,2);
  assert.equal(sources.visited.data.features.length,1);
  ctx.showRide(1);
  ctx.showRide(-1);
  ctx.showRide(null);
  assert.equal(sources.route.data.features.length,2);
  assert.deepEqual(moves,[[6,0],[4,550],[2,550],[6,550]]);
});

test('Overlapping rides can be picked after tiles load and reduced motion disables camera easing', () => {
  const {ctx,events,messages,hits,moves} = atlas(true);
  const tap = {point:{x:5,y:7}};
  hits.push(0,1);
  events.click(tap);
  assert.deepEqual(messages,[]);
  events.sourcedata({sourceId:'land',tile:{state:'loaded'}});
  ctx.showRide(0);
  events.click(tap);
  events.resize();
  events.webglcontextlost();
  assert.deepEqual(messages,['rider:ready','rider:select:1','rider:failed']);
  assert.deepEqual(moves,[[6,0],[4,0],[4,0]]);
});
