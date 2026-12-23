const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

const route = [[5, 45], [5.01, 45], [5.02, 45]];
const frame = {
  day: false, reduced: false, valid: true, center: [5, 45], heading: 350,
  progress: 0, range: 300, link: false, pins: [],
};

function map() {
  const events = {}, sources = {}, messages = [], moves = [], paints = [], labels = [];
  let arrow = false;
  const drawing = {
    setTransform() {}, beginPath() {}, arc() {}, fill() {}, fillRect() {},
    clearRect() { arrow = false; labels.length = 0; },
    moveTo() {}, lineTo() {}, stroke() {}, closePath() { arrow = true; },
    fillText(text) { labels.push(text); },
  };
  const canvas = {clientWidth: 360, clientHeight: 300, getContext: () => drawing};
  class MapView {
    constructor({style}) { Object.assign(sources, style.sources); }
    on(event, cb) { events[event] = cb; }
    addImage() {}
    getCanvas() { return canvas; }
    getSource(key) { return {setData: data => { sources[key].data = data; }}; }
    setPaintProperty(id, name, value) { paints.push(value); }
    easeTo(options) { moves.push(options); }
    getCenter() {
      const [lng, lat] = moves.at(-1).center;
      return {lng, lat};
    }
    project(location) {
      const [x, y] = Array.isArray(location) ? location : [location.lng, location.lat];
      return {x: 180 + (x - 5) * 10000, y: 198 - (y - 45) * 10000};
    }
  }
  const context = vm.createContext({
    maplibregl: {Map: MapView}, devicePixelRatio: 2, ImageData: class {},
    console: {info: message => messages.push(message)},
    window: {addEventListener: (event, cb) => { events[event] = cb; }},
    document: {getElementById: () => canvas, querySelector: () => ({offsetHeight: 20})},
  });
  for (const asset of ['cartography', 'guide']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/' + asset + '.js'), 'utf8'), context);
  }
  context.ripples = () => ({});
  const update = changes => context.guideUpdate({...frame, ...changes});
  assert.equal(update({route, resume: []}), true);
  return {events, sources, messages, moves, paints, labels, update, arrow: () => arrow, edge: context.guideEdge};
}

test('Guidance waits for a real street tile and keeps fixes arriving before the style', () => {
  const {events, messages, moves, paints, sources, update} = map();
  update({progress: .12, heading: 20, center: [5.001, 45]});
  events['style.load']();
  events.sourcedata({sourceId: 'land', isSourceLoaded: true});
  events.sourcedata({sourceId: 'shading', tile: {state: 'loaded'}});
  assert.deepEqual(messages, []);
  events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
  assert.deepEqual(messages, ['guide:ready']);
  assert.equal(sources.route.lineMetrics, true);
  assert.deepEqual(sources.route.data.coordinates, route);
  assert.equal(paints.at(-1)[3], .12);
  assert.equal(moves[0].bearing, 20);
  assert.deepEqual(moves[0].center, [5.001, 45]);
});

test('A return leg stays separate from the planned ride and is cleared on rejoining', () => {
  const {events, sources, paints, update} = map();
  events['style.load']();
  const link = [[5.001, 45.001], [5.01, 45]];
  const resume = route.slice(1);
  update({route: link, resume, link: true, progress: .4});
  assert.deepEqual(sources.route.data.coordinates, link);
  assert.deepEqual(sources.resume.data.coordinates, resume);
  assert.equal(paints.at(-1)[4], '#ffa361');
  update({route, resume: [], progress: .55});
  assert.deepEqual(sources.route.data.coordinates, route);
  assert.equal(sources.resume.data.features.length, 0);
  assert.equal(paints.at(-1)[4], '#53edcb');
});

test('Camera eases fresh fixes only and stale GPS removes the arrow', () => {
  const {events, moves, arrow, update} = map();
  events['style.load']();
  assert.equal(moves[0].duration, 0);
  assert.equal(arrow(), true);
  update({heading: 8, center: [5.0001, 45]});
  assert.ok(moves.at(-1).duration > 0);
  update({heading: 8, center: [5.0001, 45], progress: .3});
  assert.equal(moves.length, 2);
  update({heading: 14, reduced: true});
  assert.equal(moves.at(-1).duration, 0);
  update({valid: false});
  assert.equal(arrow(), false);
  assert.equal(moves.at(-1).duration, 0);
});

test('Warnings win collisions and old riders disappear without moving the camera', () => {
  const {events, labels, moves, paints, update} = map();
  events['style.load']();
  update({pins: [[[5.009, 45], 'rider', 'AM'], [[5.009, 45], 'traffic', '!'], [[5, 45], 'lead', 'JP']]});
  assert.deepEqual(labels, ['!', 'JP']);
  update({pins: []});
  assert.deepEqual(labels, []);
  assert.equal(moves.length, 1);
  assert.equal(paints.length, 1);
});

test('Edge chevrons prioritize help then nearby crew, excluding overlaps and non-riders', () => {
  const {events, update, labels, edge} = map();
  events['style.load']();
  const pins = [
    [[5, 45.1], 'weather', '!'],
    [[5.1, 45], 'rider', 'AM'],
    [[5.2, 45], 'sweep', 'JB'],
    [[4.8, 45], 'lead', 'EL'],
    [[5, 44.9], 'help', 'LM'],
  ];
  update({pins});
  assert.deepEqual(labels, ['LM', 'AM']);
  update({pins, valid: false});
  assert.deepEqual(labels, []);
  const behind = edge([5, 44.9], {x: 180, y: 198}, 360, 280);
  assert.equal(behind.y, 256);
  assert.ok(behind.dy > .99);
  update({pins: [[[5.015, 45], 'rider', 'AC'], [[5.2, 45], 'sweep', 'JB']]});
  assert.deepEqual(labels, ['AC']);
});

test('WebGL loss, offline and street failures each fall back once', () => {
  for (const failure of ['webglcontextlost', 'offline', 'error']) {
    const {events, messages, update} = map();
    events.error({sourceId: 'shading'});
    assert.deepEqual(messages, []);
    events[failure]({sourceId: 'land'});
    events.webglcontextlost();
    events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
    assert.equal(update({}), false);
    assert.deepEqual(messages, ['guide:failed']);
  }
});
