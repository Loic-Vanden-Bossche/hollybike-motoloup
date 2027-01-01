const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

const route = [[5, 45], [5.01, 45], [5.02, 45]];
const frame = {
  day: false, reduced: false, valid: true, center: [5, 45], heading: 350,
  progress: 0, range: 300, link: false, pins: [],
};

function map(pixelsPerDegree = 10000, saved, storage = new Map(), club) {
  const protocol = {}, requests = [];
  const events = {}, sources = {}, messages = [], moves = [], paints = [], labels = [];
  const footer = {offsetHeight: 20, style: {}}, circles = [], icons = [];
  const node = () => ({
    style: {}, attributes: {}, classList: new Set(),
    setAttribute(name, value) { this.attributes[name] = value; },
  });
  const tools = node(), eco = node(), follow = node(), layers = new Map(), timers = new Map();
  tools.classList.remove = name => tools.classList.delete(name);
  let settings, ratio, maxPitch, nextTimer = 0, moving = false, now = 0;
  let arrow = false, tip;
  const drawing = {
    setTransform() {}, beginPath() {}, fill() {}, fillRect() {}, save() {}, restore() {},
    arc(x, y, radius) { circles.push({x, y, radius, color: this.fillStyle}); },
    clearRect() { arrow = false; labels.length = circles.length = icons.length = 0; },
    translate(x, y) { this.anchor = {x, y}; },
    stroke(path) { if (path) icons.push({...this.anchor, path: path.data}); },
    moveTo(x, y) { tip = {x, y}; }, lineTo() {}, closePath() { arrow = true; },
    measureText(text) { return {width: text.length * 7}; },
    fillText(text) { labels.push(text); },
  };
  const canvas = {clientWidth: 360, clientHeight: 300, getContext: () => drawing};
  class MapView {
    constructor(options) {
      settings = options;
      ratio = options.pixelRatio;
      maxPitch = options.maxPitch;
      Object.assign(sources, options.style.sources);
      for (const layer of options.style.layers) layers.set(layer.id, layer);
    }
    on(event, cb) { events[event] = cb; }
    addImage() {}
    getCanvas() { return canvas; }
    getSource(key) { return {setData: data => { sources[key].data = data; }}; }
    getLayer(id) { return layers.get(id); }
    removeLayer(id) { layers.delete(id); }
    addLayer(layer) { layers.set(layer.id, layer); }
    setLight() {}
    setLayoutProperty(id, name, value) {
      layers.get(id).layout = {...layers.get(id).layout, [name]: value};
    }
    setPixelRatio(value) { ratio = value; }
    setMaxPitch(value) { maxPitch = value; }
    getBearing() { return moves.at(-1).bearing; }
    isMoving() { return moving; }
    stop() {}
    setPaintProperty(id, name, value) { paints.push(value); }
    easeTo(options) { moves.push(options); }
    jumpTo(options) { moves.push({...moves.at(-1), ...options, duration: 0}); }
    getCenter() {
      const [lng, lat] = moves.at(-1).center;
      return {lng, lat};
    }
    project(location) {
      const [x, y] = Array.isArray(location) ? location : [location.lng, location.lat];
      const {top, left, bottom, right} = moves.at(-1).padding;
      const {lng, lat} = this.getCenter();
      return {
        x: (canvas.clientWidth + left - right) / 2 + (x - lng) * pixelsPerDegree,
        y: (canvas.clientHeight + top - bottom) / 2 - (y - lat) * pixelsPerDegree,
      };
    }
  }
  const context = vm.createContext({
    maplibregl: {Map: MapView, addProtocol: (name, handler) => { protocol[name] = handler; }},
    atob, devicePixelRatio: 2, ImageData: class {},
    Path2D: class { constructor(data) { this.data = data; } },
    console: {info: message => messages.push(message)},
    performance: {now: () => now},
    setTimeout(cb, delay) {
      timers.set(++nextTimer, {cb, delay});
      return nextTimer;
    },
    clearTimeout(id) { timers.delete(id); },
    localStorage: {
      getItem: key => storage.get(key) ?? null,
      setItem: (key, value) => storage.set(key, value),
    },
    window: {
      addEventListener: (event, cb) => { events[event] = cb; },
      flutter_inappwebview: {callHandler: async (method, key) => {
        requests.push([method, key]);
        return key === 'v-12-2104-1473' ? 'AQID' : null;
      }},
    },
    document: {
      getElementById: id => ({guideTools: tools, guideEco: eco, guideFollow: follow})[id] ?? canvas,
      querySelector: () => footer,
      documentElement: {classList: {toggle() {}}, style: {setProperty() {}}},
    },
  });
  for (const asset of ['cartography', ...(saved ? ['saved_tiles'] : []), 'guide']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/' + asset + '.js'), 'utf8'), context);
  }
  context.ripples = () => ({});
  const update = (changes, elapsed = 1000) => {
    now += elapsed;
    return context.guideUpdate({...frame, saved, ...changes});
  };
  assert.equal(update({route, resume: [], club}), true);
  const ready = () => {
    events['style.load']();
    events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
    events.sourcedata({sourceId: 'route', sourceDataType: 'content'});
  };
  return {protocol, requests, events, sources, messages, moves, paints, labels, update, canvas, footer,
    circles, icons, arrow: () => arrow, tip: () => arrow && tip, edge: context.guideEdge,
    tools, eco, follow, timers, layers, settings, ready, ratio: () => ratio, pitch: () => maxPitch,
    setMoving(value) { moving = value; }};
}

test('Guidance waits for a real street tile and keeps fixes arriving before the style', () => {
  const {events, messages, moves, paints, sources, update} = map();
  update({progress: .12, heading: 20, center: [5.001, 45]});
  events['style.load']();
  events.sourcedata({sourceId: 'land', isSourceLoaded: true});
  events.sourcedata({sourceId: 'shading', tile: {state: 'loaded'}});
  assert.deepEqual(messages, []);
  events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
  assert.deepEqual(messages, []);
  events.sourcedata({sourceId: 'route', sourceDataType: 'content'});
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
  update({heading: 8, center: [5.0001, 45], progress: .3, reduced: true});
  assert.equal(moves.length, 3);
  assert.equal(moves.at(-1).duration, 0);
  update({heading: 14, reduced: true});
  assert.equal(moves.at(-1).duration, 0);
  update({valid: false});
  assert.equal(arrow(), false);
  assert.equal(moves.at(-1).duration, 0);
});

test('Exploration keeps GPS on its coordinates and returns after the gesture ends', () => {
  const {events, moves, update, ready, tools, follow, timers, circles, setMoving} = map();
  ready();
  assert.equal(tools.hidden, false);
  events.movestart({});
  assert.equal(tools.classList.has('exploring'), false);

  const gesture = {originalEvent: {}};
  events.movestart(gesture);
  const panned = {...moves.at(-1), center: [4.993, 45], bearing: 0};
  moves.push(panned); // Move the real map camera independently of incoming fixes.
  events.move(gesture);
  assert.equal(tools.classList.has('exploring'), true);

  const position = [5.001, 45];
  update({center: position, heading: 90, progress: .5});
  assert.equal(moves.at(-1), panned);
  assert.ok(Math.abs(circles.find(p => p.radius === 30).x - 260) < .001);
  setMoving(true);
  assert.equal([...timers.values()][0].delay, 8000);
  [...timers.values()][0].cb();
  assert.equal(moves.at(-1), panned);
  setMoving(false);
  events.moveend(gesture);
  [...timers.values()][0].cb();
  assert.deepEqual(moves.at(-1).center, position);
  assert.equal(moves.at(-1).bearing, 90);
  assert.equal(tools.classList.has('exploring'), false);
  events.moveend();

  events.movestart(gesture);
  moves.push({...panned, center: [4, 45]});
  events.move(gesture);
  assert.equal(circles.some(p => p.radius === 30), false);
  follow.onclick();
  assert.deepEqual(moves.at(-1).center, position);
  assert.equal(timers.size, 0);
});

test('Éco changes map quality in place and persists for the next document', () => {
  const storage = new Map(), key = 'hollybike.ride.eco';
  const {eco, ready, ratio, pitch, layers, sources, moves, settings} = map(10000, undefined, storage);
  ready();
  assert.notEqual(settings.interactive, false);
  assert.equal(layers.get('blocks').type, 'fill-extrusion');
  const road = sources.route.data;

  eco.onclick();
  assert.equal(storage.get(key), '1');
  assert.equal(eco.attributes['aria-pressed'], true);
  assert.equal(ratio(), 1);
  assert.equal(pitch(), 0);
  assert.equal(moves.at(-1).pitch, 0);
  assert.equal(layers.get('blocks').type, 'fill');
  assert.equal(layers.get('shadows').layout.visibility, 'none');
  assert.equal(sources.route.data, road);

  const restored = map(10000, undefined, storage);
  restored.ready();
  assert.equal(restored.eco.attributes['aria-pressed'], true);
  assert.equal(restored.ratio(), 1);
  restored.eco.onclick();
  assert.equal(storage.get(key), '0');
  assert.equal(restored.ratio(), 1.5);
  assert.equal(restored.pitch(), 60);
  assert.equal(restored.moves.at(-1).pitch, 43);
  assert.equal(restored.layers.get('blocks').type, 'fill-extrusion');
  assert.equal(restored.layers.get('shadows').layout.visibility, 'visible');
});

test('A snapped start has its arrow on the route and leaves the turn visible', () => {
  const {events, moves, update, canvas, circles, icons, tip} = map(100000);
  canvas.clientHeight = 840;
  const center = [3.04, 50.72], turn = [3.04, 50.72153];
  const points = [center, turn, [3.039, 50.72153]];
  update({aligned: true, center, route: points, resume: [], heading: 0,
    turn, direction: 'left', insets: [24, 210, 0, 240]});
  events['style.load']();
  assert.deepEqual(moves.at(-1).center, points[0]);
  const me = circles.find(p => p.radius === 30);
  assert.equal(me.x, 192);
  assert.equal(tip().x, me.x);
  assert.equal(tip().y, me.y - 20);
  assert.equal(icons[0].x, me.x);
  assert.ok(icons[0].y < tip().y);
});

test('Before joining, the route starts at the ring and the blue fix stays clear of other badges', () => {
  const {events, moves, update, circles, icons, labels, arrow} = map(100000);
  events['style.load']();
  const approach = [5.00044, 45], center = [5, 45];
  update({approach, center, heading: 0, pins: [[approach, 'lead', 'AA']]});
  assert.equal(moves.at(-1).duration, 0);
  assert.deepEqual(moves.at(-1).center, center);
  assert.equal(arrow(), false);
  assert.deepEqual(icons, []);
  const start = circles.find(p => p.color === '#006052');
  const gps = circles.at(-1);
  assert.equal(start.x, 180);
  assert.equal(gps.color, '#1673e6');
  assert.ok(Math.abs(gps.x - start.x - 44) < .001);
  assert.equal(gps.y, start.y);
  assert.deepEqual(labels, ['AA']);
  const rider = circles.find(p => p.radius === 12.5);
  assert.ok(Math.hypot(rider.x - gps.x, rider.y - gps.y) >= 38);
  // Only the GPS fix changes. Do not pan the route, or move the blue point
  // sideways to separate it from the start as the rider gets closer.
  const count = moves.length;
  update({approach: [4.99995, 45], center, heading: 0});
  assert.equal(moves.length, count);
  assert.ok(Math.abs(circles.at(-1).x - start.x + 5) < .001);
  update({center, heading: 0});
  assert.equal(moves.length, count + 1);
  assert.equal(moves.at(-1).duration, 0);
  assert.equal(arrow(), true);
  assert.equal(circles.some(p => p.color === '#1673e6'), false);
  update({approach, center, valid: false});
  assert.equal(arrow(), false);
  assert.deepEqual(circles, []);
});

test('A narrow map or landscape dashboard fits the approach zone without zooming on GPS drift', () => {
  const {events, moves, update, canvas, footer} = map();
  events['style.load']();
  for (const [width, height, insets] of [
    [320, 980, [100, 80, 40, 90]],
    [720, 360, [104, 124, 80, 112]],
  ]) {
    Object.assign(canvas, {clientWidth: width, clientHeight: height});
    const base = {insets, range: 160, heading: 0};
    update({...base, approach: [5.00044, 45]});
    const {zoom} = moves.at(-1);
    const pixelsPerMeter = 2 ** zoom / (78271.52 * Math.cos(Math.PI / 4));
    const [l, t, r, b] = insets;
    const required = pixelsPerMeter * 35 * 1.2 + 16;
    assert.ok(required <= (width - l - r) / 2 + .001);
    assert.ok(required <= (height - t - b - footer.offsetHeight) * .32 + .001);
    const count = moves.length;
    update({...base, approach: [5, 44.9999]});
    assert.equal(moves.length, count);
    update(base);
    assert.ok(moves.at(-1).zoom > zoom);
  }
});

test('Camera immediately switches between route alignment, raw GPS and a return leg', () => {
  const {events, update, moves, arrow} = map();
  events['style.load']();
  const start = {aligned: true, center: [5, 45], heading: 0};
  update(start);
  const riding = {...start, center: [5, 45.0002]};
  update(riding);
  assert.equal(moves.at(-1).duration, 620);
  // A confidence change alone must end any previous easing.
  update({...riding, aligned: false});
  assert.equal(moves.at(-1).duration, 0);
  update({...riding, center: [5.0001, 45.0002]});
  assert.equal(moves.at(-1).duration, 0);
  update({...riding, link: true});
  assert.equal(moves.at(-1).duration, 0);
  update({...riding, valid: false});
  assert.equal(arrow(), false);
  update(riding);
  assert.equal(moves.at(-1).duration, 0);
  assert.equal(arrow(), true);
});

test('Short camera moves cross north smoothly without cutting turns or bridging large jumps', () => {
  const {events, update, moves} = map();
  events['style.load']();
  const move = (heading, center) => {
    update({heading, center, aligned: true});
    return moves.at(-1).duration;
  };
  move(359, [5, 45]);
  assert.equal(move(1, [5, 45.0001]), 620);
  assert.equal(move(-89, [5, 45.0002]), 300);
  assert.deepEqual(moves.at(-2).center, [5, 45.0002]);
  assert.equal(moves.at(-2).duration, 0); // No diagonal through the junction.
  assert.equal(moves.at(-2).bearing, 1);
  assert.equal(moves.at(-1).bearing, -89);
  assert.equal(move(-89, [4.9993, 45.0002]), 620); // 55 m west
  assert.equal(move(-89, [4.9984, 45.0002]), 0); // 71 m west
  assert.equal(move(91, [4.9984, 45.0002]), 0);
});

test('Live and downloaded maps follow the fix cadence and preserve the heading mid-turn', () => {
  for (const saved of [undefined, {vector: 12, terrain: 10}]) {
    const {events, moves, update, circles, tip} = map(10000, saved);
    events['style.load']();
    const start = {aligned: true, heading: 350};
    update(start);
    update({...start, pins: [[[5.009, 45], 'lead', 'AA']]}, 70);
    const center = [5, 45.00002];
    update({...start, heading: 5, center}, 30);
    const motion = moves.at(-1);
    assert.equal(motion.duration, 100); // Marker updates don't reset the clock.
    assert.equal(motion.easing(0), 0);
    assert.ok(motion.easing(.1) >= .1);
    assert.ok(motion.easing(.9) < 1);
    assert.equal(motion.easing(1), 1);

    update({...start, center, heading: 75}, 80);
    assert.equal(moves.at(-1).duration, 80);
    moves.push({...moves.at(-1), bearing: 30}); // MapLibre partway through the turn.
    events.move({});
    const rider = circles.find(p => p.radius === 30);
    assert.ok(Math.abs(tip().x - rider.x - Math.sqrt(200)) < .001);
    assert.ok(Math.abs(tip().y - rider.y + Math.sqrt(200)) < .001);
    update({...start, center, heading: 140}, 100);
    assert.equal(moves.at(-1).duration, 0); // Actual camera is still 110° away.
  }
});

test('Uncertain corners, reduced motion and Éco never start a pivot', () => {
  const {ready, moves, update, eco} = map();
  ready();
  const snap = (heading, center, options = {}) => {
    const count = moves.length;
    update({heading, center, ...options});
    assert.equal(moves.length, count + 1);
    assert.equal(moves.at(-1).duration, 0);
    assert.equal(moves.at(-1).bearing, heading);
  };
  snap(70, [5, 45.0001]); // Raw GPS.
  snap(70, [5, 45.0001], {aligned: true});
  snap(0, [5, 45.0005], {aligned: true}); // More than 30 m away.
  snap(70, [5, 45.0006], {aligned: true, reduced: true});
  eco.onclick();
  snap(0, [5, 45.0007], {aligned: true});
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
  const behind = edge([5, 44.9], {x: 180, y: 280 * .68}, 360, 280);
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

test('A lost marker canvas during camera motion or rotation cannot freeze the previous fix', () => {
  for (const event of ['move', 'resize']) {
    const {events, messages, canvas, update} = map();
    events['style.load']();
    canvas.getContext = () => null;
    events[event]();
    assert.deepEqual(messages, ['guide:failed']);
    assert.equal(update({}), false);
  }
});

test('A missed street tile is tolerated but a sustained outage returns to the local trace', () => {
  const {events, messages, update} = map();
  events['style.load']();
  const miss = () => events.error({sourceId: 'land', tile: {state: 'errored'}});
  events.sourcedata({sourceId: 'route', isSourceLoaded: true});
  miss();
  miss();
  events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
  miss();
  assert.deepEqual(messages, ['guide:ready']);
  assert.equal(update({progress: .1}), true);
  miss();
  miss();
  assert.deepEqual(messages, ['guide:ready', 'guide:failed']);
  assert.equal(update({progress: .2}), false);
});

test('Two adjacent riders can share the space on either side of the GPS arrow', () => {
  const {events, labels, update, circles} = map();
  events['style.load']();
  update({pins: [[[5.0001, 45], 'lead', 'AA'], [[5.0003, 45], 'sweep', 'BB']]});
  assert.deepEqual(labels, ['AA', 'BB']);
  const me = circles.find(p => p.radius === 30);
  const badges = circles.filter(p => p.radius === 12.5);
  assert.ok(badges[0].x > me.x && badges[1].x < me.x);
});

test('Camera, credits and riders share the clear part of the full-screen map', () => {
  const {events, moves, canvas, footer, update, labels, circles, paints} = map();
  events['style.load']();
  const initialZoom = moves.at(-1).zoom;
  const insets = [90, 60, 10, 40];
  footer.offsetHeight = 32; // Credits wrap to two lines.
  const pins = [
    [[5, 45.014], 'rider', 'NW'],
    [[4.982, 45], 'lead', 'ES'],
    [[5, 44.993], 'traffic', '!'],
  ];
  assert.equal(update({insets, pins}), true);
  assert.equal(moves.length, 2);
  assert.ok(moves.at(-1).zoom < initialZoom);
  assert.equal(moves.at(-1).duration, 0);
  assert.deepEqual(footer.style, {bottom: '40px', right: '18px', maxWidth: '244px'});
  const me = circles.find(p => p.radius === 30);
  assert.equal(me.x, 220);
  assert.ok(Math.abs(me.y - (60 + .68 * 168)) < .001);
  assert.deepEqual(labels, ['NW', 'ES']);
  const edges = circles.filter(p => p.radius === 14);
  assert.ok(Math.abs(edges[0].y - 84) < .001);
  assert.ok(Math.abs(edges[1].x - 114) < .001);
  update({insets: [...insets]});
  assert.equal(moves.length, 2);
  assert.equal(paints.length, 1);
  canvas.clientWidth = 780;
  canvas.clientHeight = 360;
  events.resize();
  assert.equal(footer.style.maxWidth, '664px');
  assert.equal(circles.find(p => p.radius === 30).x, 430);
  // Compact portrait leaves only 106 pixels between the two panels.
  canvas.clientWidth = 320;
  canvas.clientHeight = 440;
  update({insets: [0, 144, 0, 190]});
  assert.equal(footer.style.bottom, '190px');
  assert.equal(moves.at(-1).padding.bottom, 222);
  const compact = circles.find(p => p.radius === 30);
  assert.ok(compact.y - 20 >= 144 && compact.y + 20 <= 218);
});

test('All directions follow the junction and keep its badge clear of riders', () => {
  const {events, update, icons, circles, labels, arrow} = map();
  events['style.load']();
  const turn = [5.004, 45.008], paths = new Set();
  for (const direction of ['straight', 'left', 'right', 'bearLeft', 'bearRight',
    'sharpLeft', 'sharpRight', 'turnBack', 'circle', 'finish', 'merge']) {
    assert.equal(update({direction, turn, pins: [[turn, 'rider', 'AB']]}), true);
    assert.equal(icons.length, 1);
    const icon = icons[0];
    paths.add(icon.path);
    assert.ok(Math.abs(icon.x - 220) < .001);
    assert.ok(Math.abs(icon.y - (280 * .68 - 80)) < .001);
    assert.deepEqual(labels, ['AB']);
    const rider = circles.find(p => p.radius === 12.5);
    assert.ok(Math.hypot(rider.x - icon.x, rider.y - icon.y) >= 38);
  }
  assert.equal(paths.size, 11);
  update({direction: 'right', turn: [5, 45.001]});
  const me = circles.find(p => p.radius === 30);
  assert.ok(Math.abs(icons[0].x - me.x) >= 46);
  assert.equal(arrow(), true);
  update({direction: 'right', turn: [5.004, 45.009], insets: [0, 144, 0, 12]});
  assert.equal(icons.length, 0);
  update({direction: 'right', turn, valid: false});
  assert.equal(icons.length, 0);
  assert.equal(arrow(), false);
});

test('Only the first visible hazard gets a caption when the space is free', () => {
  const {events, labels, update} = map();
  events['style.load']();
  const danger = [[5, 45.01], 'traffic', 'Gravillons'];
  update({pins: [danger, [[5.01, 45.005], 'traffic', 'Travaux']]});
  assert.deepEqual(labels, ['!', '!', 'Gravillons']);
  update({pins: [danger, [[5.006, 45.01], 'rider', 'AB'], [[4.994, 45.01], 'lead', 'CD']]});
  assert.deepEqual(labels, ['!', 'AB', 'CD']);
});

test('A group count and a warning already named in the banner keep their markers', () => {
  const {events, labels, update, circles} = map();
  events['style.load']();
  update({pins: [[[5, 45.01], 'traffic', ''], [[5.009, 45], 'rider', '3']]});
  assert.deepEqual(labels, ['!', '3']);
  assert.equal(circles.filter(p => p.radius === 12.5).length, 2);
});

test('Downloaded guidance loads only bundled resources and verified tile keys while offline', async () => {
  const html = fs.readFileSync(require.resolve('../assets/ride_map/guide_offline.html'), 'utf8');
  assert.match(html, /connect-src blob:;/);
  assert.match(html, /src="saved_tiles.js"/);
  assert.doesNotMatch(html, /rainviewer|drive_radar/);
  const {events, protocol, requests, messages, sources, update, circles} = map(10000, {vector: 12, terrain: 10});
  assert.equal(events.offline, undefined);
  assert.equal(sources.land.maxzoom, 12);
  assert.equal(sources.shading.maxzoom, 10);
  assert.doesNotMatch(JSON.stringify(sources), /https?:/);
  events['style.load']();
  events.sourcedata({sourceId: 'route', sourceDataType: 'content'});
  const read = url => protocol.holly({url});
  await read('holly://tiles/../pack.json');
  await read('holly://fonts/Noto%20Sans%20Regular/0-255.pbf');
  assert.deepEqual(requests, [['offlineTile', 'f-r-0']]);
  assert.equal((await read('holly://tiles/v-12-0-0')).data.byteLength, 0);
  events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
  assert.deepEqual(messages, []);
  assert.equal((await read('holly://tiles/v-12-2104-1473')).data.byteLength, 3);
  events.sourcedata({sourceId: 'land', tile: {state: 'loaded'}});
  assert.deepEqual(messages, ['guide:ready']);
  assert.ok(update({pins: [[[5.009, 45], 'station', ''], [[4.991, 45], 'fuel', '']]}));
  assert.deepEqual(circles.filter(p => p.radius === 12.5).map(p => p.color), ['#ffa361', '#60f2d2']);
  assert.ok(update({valid: false}));
  assert.deepEqual(circles, []);
});

test('Local guidance without relief strips the elevation source and rejects live reconfiguration', () => {
  const {sources, messages, update} = map(10000, {vector: 9, terrain: 0});
  assert.equal(sources.shading, undefined);
  assert.equal(sources.land.maxzoom, 9);
  assert.equal(update({saved: undefined}), false);
  assert.deepEqual(messages, ['guide:failed']);
});

test('Club route and milestones persist through GPS updates and economy mode', () => {
  const club = {base: '#1b1234', surface: '#220a3b', ink: '#f9edff', muted: '#f1aff5',
    accent: '#e571ff', accentInk: '#130625', action: '#f79424', actionInk: '#130625'};
  const {ready, eco, circles, paints, update, layers} = map(10000, null, undefined, club);
  ready();
  assert.equal(paints.at(-1)[4], club.accent);
  assert.equal(layers.get('path').paint['line-color'], club.accent);
  update({approach: [5.004, 45], progress: .05});
  assert.equal(circles.find(c => c.radius === 7).color, club.action);
  assert.equal(circles.find(c => c.radius === 9).color, club.accent);
  eco.onclick();
  assert.equal(paints.at(-1)[4], club.accent);
  update({link: true, progress: .3});
  assert.equal(paints.at(-1)[4], club.action);
  assert.equal(layers.get('base').paint['background-color'], club.base);
});
