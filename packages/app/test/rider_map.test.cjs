const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const test = require('node:test');

function atlas(reduced = false) {
  const events = {}, sources = {}, messages = [], moves = [], hits = [];
  const layers = {}, pending = new Set();
  class Bounds {
    points = [];
    extend(p) { this.points.push(...(p.points ?? [p])); }
    getCenter() { return {lng:6,lat:45.5}; }
  }
  class MapView {
    constructor({style}) { this.setStyle(style); }
    setStyle(style) {
      Object.assign(sources, style.sources);
      for (const layer of style.layers) layers[layer.id] = layer;
    }
    isSourceLoaded(id) { return !pending.has(id); }
    setFilter(id, filter) { layers[id].filter = filter; }
    on(event, cb) { events[event] = cb; }
    getCanvas() { return {clientWidth:320,clientHeight:460}; }
    getSource(key) { return {setData: data => { sources[key].data = data; }}; }
    fitBounds(bounds, opts) { moves.push([bounds.points.length, opts.duration]); }
    getZoom() { return 7; }
    unproject(point) { return Array.from(point); }
    jumpTo({center,zoom}) { moves.push([center,zoom]); }
    queryRenderedFeatures() { return hits.map(index => ({properties:{index}})); }
  }
  const ctx = vm.createContext({
    maplibregl:{Map:MapView, LngLatBounds:Bounds}, devicePixelRatio:2,
    document: {documentElement: {
      classList: {toggle() {}}, style: {setProperty() {}, removeProperty() {}},
    }},
    console:{info: msg => messages.push(msg)},
  });
  for (const asset of ['cartography','rider']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/'+asset+'.js'),'utf8'),ctx);
  }
  ctx.resetRides();
  ctx.addRide(0,[[5.9,45.55],[5.91,45.56]]);
  ctx.addRide(0,[[5.93,45.57],[5.94,45.58]]);
  ctx.addRide(1,[[6,45.5],[6.1,45.5]]);
  const paper = {
    colors:{tints:['#abcd00','#ccddff'],visited:['#ddffee','#eeffff'],trail:'#007865'},
    tones:{Isère:0,Savoie:1},visits:[['Isère'],['Savoie']],
  };
  const border = [59000,455500,1000,0,0,1000,-1000,0,0,-1000];
  const hole = [59200,455700,0,200,200,0,0,-200,-200,0];
  ctx.openRides(false,reduced,null,[[0,'Col A',5.9,45.55],[1,'Col A',5.9,45.55],[1,'Col B',6.1,45.5]],
    paper, [['Isère',[border,hole],[5.98,45.59]],['Isère',[border]],['Savoie',[border],[6.02,45.55]]]);
  return {ctx,events,sources,messages,moves,hits,layers,pending};
}
test('Paper departments retain islands, holes, one label and their original ink on focus', () => {
  const {ctx,layers,sources} = atlas();
  const data = sources.departments.data;
  const [main,island,other] = data.features;
  assert.equal(main.geometry.type,'Polygon');
  assert.equal(main.geometry.coordinates.length,2);
  assert.deepEqual(Array.from(main.geometry.coordinates[0][1]),[6,45.55]);
  assert.deepEqual(Array.from(main.geometry.coordinates[1][1]),[5.92,45.59]);
  assert.equal(main.properties.tint,'#abcd00');
  assert.equal(main.properties.visited,'#ddffee');
  assert.equal(island.properties.tint,main.properties.tint);
  assert.notEqual(other.properties.tint,main.properties.tint);
  assert.equal(sources['department-names'].data.features.length,2);
  assert.equal(layers.path.paint['line-color'],'#007865');
  assert.equal(layers.stitches.source,'route');
  for (const [index,names] of [[0,['Isère']],[1,['Savoie']],[null,['Isère','Savoie']]]) {
    ctx.showRide(index);
    assert.deepEqual(Array.from(layers.explored.filter[2][1]),names);
    assert.deepEqual(layers['explored-edge'].filter,layers.explored.filter);
    assert.equal(sources.departments.data,data);
  }
});

test('A closed loop keeps a two-tone marker even above the clustering zoom', () => {
  const {ctx} = atlas();
  ctx.addRide(2,[[6,45.5],[6.1,45.52],[6.00001,45.50001]]);
  assert.ok(ctx.rideStops(2).features.every(stop => stop.properties.loop));
  assert.ok(ctx.rideStops(0).features.every(stop => !stop.properties.loop));
});

test('The native page stays visible until a frame includes the full paper atlas', () => {
  const {events,messages,pending} = atlas();
  pending.add('departments');
  events.render();
  events.sourcedata({sourceId:'land',tile:{state:'loaded'}});
  events.render();
  assert.deepEqual(messages,[]);
  pending.clear();
  events.render();
  events.render();
  assert.deepEqual(messages,['rider:ready']);
});

test('Only stops cluster at overview zoom, leaving routes and pass selection intact', () => {
  const {ctx,sources,layers} = atlas();
  assert.equal(sources.stops.cluster,true);
  assert.equal(sources.stops.clusterMaxZoom,8);
  assert.equal(sources.network,undefined);
  assert.equal(layers.network.source,'route');
  assert.equal(layers.network.filter,undefined);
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
  const {ctx,sources,moves,layers} = atlas();
  const data = sources.route.data;
  assert.equal(sources.visited.data.features.length,2);
  assert.equal(sources.visited.data.features[0].properties.anchor,'left');
  assert.equal(sources.visited.data.features[1].properties.anchor,'right');
  assert.equal(sources.stops.data.features.length,4);
  ctx.showRide(0);
  assert.equal(sources.route.data.features[0].geometry.coordinates.length,2);
  assert.equal(sources.route.data,data);
  assert.equal(data.features.length,2);
  for (const id of ['route-clearance','routeShade','outline','path','stitches']) {
    assert.equal(layers[id].source,'route');
    assert.deepEqual(JSON.parse(JSON.stringify(layers[id].filter)),['==',['get','index'],0]);
  }
  assert.equal(layers.network.filter,undefined);
  assert.equal(sources.stops.data.features.length,2);
  assert.equal(sources.visited.data.features.length,1);
  ctx.showRide(1);
  ctx.showRide(-1);
  assert.equal(layers.path.filter[2],1);
  ctx.showRide(null);
  assert.equal(layers.path.filter,null);
  assert.equal(sources.route.data,data);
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
  events.render();
  ctx.showRide(0);
  events.click(tap);
  events.resize();
  events.webglcontextlost();
  assert.deepEqual(messages,['rider:ready','rider:select:1','rider:failed']);
  assert.deepEqual(moves,[[6,0],[4,0],[4,0]]);
});

test('The loaded atlas preserves the viewport already zoomed and panned in Flutter', () => {
  const {ctx,moves} = atlas();
  ctx.showRide(null,[2,-30,-40]);
  assert.deepEqual(moves,[[6,0],[6,0],[[95,135],8]]);
});

test('Recoloring keeps the selected route, camera and hit targets', () => {
  const {ctx,moves,layers,messages,sources} = atlas();
  ctx.showRide(1);
  const colors = {tints:['#f00','#f11'],visited:['#fee','#fff'],trail:'#012345'};
  ctx.recolorRides(true, colors);
  assert.deepEqual(messages,[]);
  assert.deepEqual(moves,[[6,0],[2,550]]);
  assert.equal(layers.path.paint['line-color'],colors.trail);
  assert.equal(layers.path.filter[2],1);
  assert.equal(layers.network.filter,undefined);
  assert.equal(sources.route.data.features.length,2);
  assert.equal(sources.stops.data.features.length,2);
});

test('Club atlas recolors the map streets as well as the paper, and restores them on sign-out', () => {
  const {ctx,layers,messages} = atlas();
  const original = layers.streets.paint['line-color'];
  const club = {base:'#241231', surface:'#311944', ink:'#fcf9fe', accent:'#e592f3', action:'#f78daf'};
  const colors = {tints:['#f00','#f11'],visited:['#fee','#fff'],trail:club.accent};
  ctx.recolorRides(false, {...colors, club});
  assert.notEqual(layers.streets.paint['line-color'],original);
  assert.equal(layers.path.paint['line-color'],club.accent);
  ctx.recolorRides(false,colors);
  assert.equal(layers.streets.paint['line-color'],original);
  assert.deepEqual(messages,[]);
});
