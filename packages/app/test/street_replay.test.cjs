const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');
const { camera, bearing, duration, course } = require('../assets/ride_map/streets.js');

test('street camera has a local ground scale and a bounded rate of travel even on long rides', () => {
  const padding = {top: 130, bottom: 60, left: 20, right: 20};
  const day = camera([5,45,2450], 95, padding, false, false);
  assert.deepEqual(day.center, [5,45]);
  assert.equal(day.bearing, 95);
  assert.equal(day.padding, padding);
  assert.ok(day.zoom > 15 && day.zoom < 16.5);
  const eco = camera([5,45], 95, padding, true, false);
  assert.ok(eco.zoom < day.zoom && eco.pitch < day.pitch);
  const reduced = camera([5,45], 95, padding, false, true, 16.5);
  assert.equal(reduced.bearing, 0);
  assert.equal(reduced.zoom, 16.5);
  assert.ok(reduced.pitch < day.pitch);
  assert.equal(duration(500,44000), 44000);
  assert.ok(76000 / duration(76000,44000) <= .24);
  assert.ok(duration(76000,78000) > duration(76000,44000));
});

test('course wraps through north, avoids long spins at turns and snaps after seeking', () => {
  assert.ok(bearing(179, -175, 33) > 179);
  assert.ok(bearing(0, 170, 34) < 3);
  assert.equal(bearing(140, -3, null), -3);
  for (const f of [0,.5,1]) {
    const east = t => [((179.9 + .2 * t + 180) % 360) - 180, 51];
    assert.equal(course(east, 16000, f, 140), 90);
    assert.equal(course(t => [4, 43 + t * .1], 11000, f, 90), 0);
  }
});

function replay(renderer, sample = f => [5,45+f*.036]) {
  const ctx = vm.createContext({navigator: {deviceMemory: 6, hardwareConcurrency: 8}});
  for (const name of ['cartography','streets']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/' + name + '.js'),'utf8'),ctx);
  }
  const style = ctx.rideStyle(true,[]);
  const layers = new Map(style.layers.map(l => [l.id,l]));
  const gl = {getExtension: () => ({}), getParameter: () => renderer};
  const map = {
    getCanvas: () => ({ getContext: () => gl }),
    getLayer: id => layers.get(id),
    getStyle: () => style,
    addLayer: l => layers.set(l.id,l),
    removeLayer: id => layers.delete(id),
    setLight(light) { this.light = light; },
    setSky(sky) { assert.ok(sky); },
    setLayoutProperty(id,k,v) { (layers.get(id).layout ??= {})[k] = v; },
    setPaintProperty(id,k,v) { layers.get(id).paint[k] = v; },
    addSource(id, source) { style.sources[id] = source; },
    removeSource(id) { delete style.sources[id]; },
    getSource: id => style.sources[id],
    getTerrain() { return this.terrain; },
    setTerrain(terrain) { this.terrain = terrain; },
    jumpTo(pos) { this.camera = pos; },
  };
  return { map, ride: vm.runInContext('RideStreets',ctx).create(map, 4000, sample) };
}

test('street follow filters jitter, anticipates travel and seeks independently of previous frames', () => {
  const sample = f => [5 + .00008 * Math.cos(160 * Math.PI * f), 45 + f * .036, f * 4000];
  const {map,ride} = replay('GPU', sample);
  ride.enter(true);
  ride.layout({},false,false);
  ride.follow(.5);
  const middle = map.camera;
  assert.ok(Math.abs(middle.center[0] - 5) < .00001);
  assert.ok(middle.center[1] > sample(.5)[1]);
  assert.ok(Math.abs(middle.bearing) < 1);
  for (const f of [0,1]) {
    ride.follow(f);
    assert.deepEqual([...map.camera.center], sample(f).slice(0,2));
  }
  ride.follow(.5);
  assert.deepEqual(map.camera, middle);
  for (const eco of [true,false]) {
    ride.layout({},eco,false);
    ride.zoom(19);
    ride.follow(.5);
    const [lon,lat] = map.camera.center;
    const [x,y] = sample(.5);
    const latitude = Math.cos(y * Math.PI / 180);
    const pixels = Math.hypot(lon - x, (lat - y) / latitude) * 512 * 2 ** 19 / 360;
    assert.ok(pixels > 0 && pixels <= 52.001);
    assert.equal(map.camera.zoom,19);
  }
  ride.zoom(null);
  ride.follow(.5);
  assert.deepEqual(map.camera, middle);
});

test('hairpins limit yaw in real time, while seeks and reduced motion stay predictable', () => {
  const {map,ride} = replay('GPU', f => [5 + .05 * Math.abs(.5 - f), 45 + .001 * f]);
  ride.enter(false);
  ride.layout({},false,false);
  ride.follow(.4);
  const before = map.camera.bearing;
  ride.follow(.6, 33);
  assert.ok(Math.abs(map.camera.bearing - before) <= 1.19);
  ride.follow(.6);
  assert.ok(map.camera.bearing > 85 && before < -85);
  ride.layout({},true,true);
  ride.follow(.6);
  assert.equal(map.camera.bearing,0);
  assert.equal(map.camera.pitch,38);
});

test('terrain degrades independently from buildings; eco and exit restore the overview', () => {
  const {map,ride} = replay('GPU');
  ride.enter(true);
  ride.layout({},false,false);
  assert.equal(map.getTerrain().source,'street-dem');
  for(let i=0;i<6;i++) ride.follow(.1*i,110);
  assert.ok(!map.getTerrain());
  assert.equal(map.getLayer('street-buildings').layout.visibility,'visible');
  ride.appearance(false);
  ride.layout({},true,false);
  assert.equal(map.getLayer('street-buildings').layout.visibility,'none');
  assert.equal(map.getLayer('blocks').layout.visibility,'visible');
  ride.layout({},false,false);
  assert.ok(!map.getTerrain());
  ride.progress(.2,100,['red','blue','blue']);
  const path = map.getLayer('path').paint;
  assert.equal(path['line-gradient'][3],.2);
  ride.progress(.3,125);
  assert.equal(path['line-gradient'][3],.2);
  ride.progress(.4,null);
  assert.equal(path['line-gradient'][3],.4);
  ride.leave();
  assert.ok(!map.getSource('street-dem'));
  assert.ok(!map.getLayer('street-buildings'));
  assert.equal(map.getLayer('blocks').layout.visibility,'visible');
  assert.equal(map.camera.pitch,0);
  assert.equal(path['line-gradient'],null);
  assert.equal(path['line-width'],4.4);
});

test('software graphics and reduced motion skip the extra terrain source', () => {
  for (const mode of ['SwiftShader', 'GPU']) {
    const {map,ride} = replay(mode);
    ride.enter(false);
    ride.layout({},false,mode === 'GPU');
    assert.ok(!map.getSource('street-dem'));
    assert.equal(map.getLayer('street-buildings').type,'fill-extrusion');
    ride.leave();
  }
});
