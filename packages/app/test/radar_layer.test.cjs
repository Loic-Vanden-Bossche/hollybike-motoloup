const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

const source = name => fs.readFileSync(require.resolve('../assets/ride_map/' + name + '.js'), 'utf8');
const path = '/v2/radar/787191295de1';

function radar(fetch) {
  const events = {}, sources = new Map(), layers = new Map(), messages = [];
  let handler, timeout, now = 100000;
  const map = {
    on(name, fn) { events[name] = fn; },
    off(name) { delete events[name]; },
    getLayer: id => layers.get(id) || id === 'street-labels',
    getSource: id => sources.get(id),
    isSourceLoaded: id => sources.get(id).loaded,
    addSource(id, spec) { sources.set(id, spec); },
    addLayer(layer, before) { layers.set(layer.id, {...layer, before}); },
    removeLayer(id) { layers.delete(id); },
    removeSource(id) { assert.ok(!layers.has(id)); sources.delete(id); },
    setPaintProperty(id, name, value) { layers.get(id).paint[name] = value; },
  };
  const context = vm.createContext({
    window: {}, maplibregl: {addProtocol: (name, fn) => { handler = fn; }},
    setTimeout: fn => { timeout = fn; }, clearTimeout: () => { timeout = null; },
    Date: {now: () => now, parse: Date.parse}, fetch,
  });
  vm.runInContext(source('radar_layer'), context);
  const layer = context.window.RideRadar.create(map, {
    loaded: time => messages.push('loaded ' + time),
    failed: time => messages.push('failed ' + time),
    busy: state => messages.push('busy ' + state),
  });
  const tile = (sourceId, complete = true, state = 'loaded') => {
    if (sources.has(sourceId)) sources.get(sourceId).loaded = complete;
    events.sourcedata({sourceId, tile: {state}});
  };
  return {
    layer, events, sources, layers, messages, tile, expire: () => timeout(),
    tick: ms => { now += ms; },
    load: (suffix, controller = new AbortController()) => handler({url: 'hbradar://tiles' + suffix}, controller),
  };
}

test('only fully loaded echoes with a coverage mask are shown below labels and the route', () => {
  const {layer, events, sources, layers, messages, tile} = radar();
  layer.frame(10, .72, path);
  const [mask, first] = sources.keys();
  assert.equal(sources.get(first).maxzoom, 7);
  assert.equal(sources.get(first).tiles[0], 'hbradar://tiles' + path + '/{z}/{x}/{y}');
  assert.equal(layers.get(mask).before, 'street-labels');
  assert.equal(layers.get(first).before, mask);
  events.sourcedata({sourceId: first, isSourceLoaded: true});
  tile(mask);
  tile(first, false);
  assert.deepEqual(messages, []);
  assert.equal(layers.get(first).paint['raster-opacity'], 0);
  tile(first);
  assert.deepEqual(messages, ['loaded 10']);
  layer.frame(20, .6, path + 'b');
  const obsolete = [...sources.keys()].at(-1);
  layer.frame(30, .7, path + 'c');
  assert.equal(sources.size, 3);
  assert.ok(!sources.has(obsolete));
  events.error({sourceId: obsolete});
  tile(obsolete);
  const next = [...sources.keys()].at(-1);
  assert.equal(layers.get(first).paint['raster-opacity'], .7);
  assert.equal(layers.get(next).paint['raster-opacity'], 0);
  layer.opacity(.57);
  tile(next);
  assert.equal(layers.get(next).paint['raster-opacity'], .57);
  assert.ok(!sources.has(first));
  assert.deepEqual(messages, ['loaded 10', 'loaded 30']);
  layer.dispose();
  assert.deepEqual(events, {});
  assert.equal(sources.size, 0);
});

test('a pan, missing coverage, stale replies, retry and background pause never report dry weather', () => {
  const {layer, sources, events, messages, tile, expire} = radar();
  layer.frame(10, .5, path);
  const [mask, first] = sources.keys();
  tile(first);
  events.error({sourceId: mask});
  assert.equal(sources.size, 0);
  layer.frame(10, .5, path);
  tile(first);
  const [fresh, echo] = sources.keys();
  tile(fresh);
  tile(echo);
  events.sourcedataloading({sourceId: echo, tile: {}});
  tile(echo);
  tile(echo, true, 'errored');
  assert.deepEqual(messages, ['failed 10', 'loaded 10', 'busy true', 'busy false', 'failed 10']);
  assert.equal(sources.size, 0);
  layer.frame(20, .7, path);
  expire();
  assert.equal(messages.at(-1), 'failed 20');
  layer.frame(30, .9, path);
  const stale = [...sources.keys()];
  layer.pause();
  stale.forEach(id => tile(id));
  assert.equal(messages.length, 6);
  assert.equal(sources.size, 0);
  layer.frame(40, .9, 'https://example.invalid/x');
  assert.equal(messages.at(-1), 'failed 40');
  assert.equal(sources.size, 0);
});

function png() {
  const data = new Uint8Array(24);
  data.set([137, 80, 78, 71]);
  return new Response(data);
}

test('the XYZ protocol uses real provider paths, snow, no credentials and a bounded PNG cache', async () => {
  const calls = [];
  const {load, tick} = radar((url, opts) => { calls.push({url, opts}); return png(); });
  const ctrl = new AbortController();
  const tile = path + '/7/65/45';
  const first = await load(tile, ctrl);
  const second = await load(tile);
  assert.notEqual(first.data, second.data);
  await load('/v2/coverage/0/7/65/45');
  assert.deepEqual(calls.map(c => c.url), [
    'https://tilecache.rainviewer.com' + path + '/512/7/65/45/2/1_1.png',
    'https://tilecache.rainviewer.com/v2/coverage/0/512/7/65/45/0/0_0.png',
  ]);
  assert.equal(calls[0].opts.credentials, 'omit');
  assert.equal(calls[0].opts.signal, ctrl.signal);
  await assert.rejects(load(path + '/8/0/0'));
  await assert.rejects(load(path + '/7/128/0'));
  await assert.rejects(load('/v2/radar/../0/0/0'));
  tick(16 * 60000);
  await load(tile);
  assert.equal(calls.length, 3);
});

test('quota stops new fetches while permitting replay, and HTTP 429 extends cooldown', async () => {
  let count = 0;
  const {load, tick} = radar(() => ++count === 91
    ? new Response('', {status: 429, headers: {'Retry-After': '120'}}) : png());
  for (let i = 0; i < 90; i++) await load(path + '/7/' + i + '/1');
  await assert.rejects(load(path + '/7/120/1'));
  await load(path + '/7/1/1');
  assert.equal(count, 90);
  tick(61000);
  await assert.rejects(load(path + '/7/120/1'));
  tick(61000);
  await assert.rejects(load(path + '/7/120/1'));
  assert.equal(count, 91);
  tick(61000);
  await load(path + '/7/120/1');
  assert.equal(count, 92);
});

test('the map preserves separate route legs, measures loops and recenters after manual location', () => {
  const frames = [], markers = [], fits = [], events = {}, statuses = [];
  let style, overlay;
  const context = vm.createContext({
    window: {
      addEventListener() {},
      RideRadar: {create(_map, options) { overlay = options; return {dispose() {}}; }},
    },
    document: {
      body: {classList: {toggle() {}}},
      createElement: () => ({style: {}, setAttribute() {}, append(b) { this.label = b.textContent; }}),
      addEventListener() {},
    },
    devicePixelRatio: 2, console, ImageData: class {}, maplibregl: {
      Map: class {
        constructor(options) { style = options.style; }
        touchZoomRotate = {disableRotation() {}};
        on(event, handler) { events[event] = handler; }
        addImage() {}
        getSource(key) { return {setData: value => { style.sources[key].data = value; }}; }
        getCanvas() { return {clientWidth: 360, clientHeight: 420}; }
        project() { return {x: 40, y: 25}; }
        fitBounds(bounds, options) { fits.push({bounds, options}); }
        easeTo(options) { frames.push(options); }
      },
      LngLatBounds: class { extend() {} getCenter() { return [6, 45]; } },
      LngLat: class {
        static convert(p) { return {p, distanceTo: q => q.p === undefined ? NaN : String(p) === String(q.p) ? 0 : 500}; }
      },
      Marker: class {
        constructor({element}) { this.element = element; markers.push(element); }
        setLngLat(point) { this.location = context.maplibregl.LngLat.convert(point); return this; }
        getLngLat() { return this.location; }
        getElement() { return this.element; }
        addTo() { return this; }
      },
    },
  });
  vm.runInContext(source('cartography'), context);
  vm.runInContext(source('radar'), context);
  context.ripples = () => ({});
  const point = [6, 45], lines = [[point, [6.8, 45.4]], [[6.2, 45.1], point]];
  assert.ok(context.openRadar({day: true, reduced: true, lines, focus: point, focusLabel: 'Savoie',
    onStatus: (...status) => statuses.push(status)}));
  events['style.load']();
  overlay.loaded(30);
  overlay.failed(40);
  assert.deepEqual(statuses, [['ready'], ['loaded', 30], ['failed', 40]]);
  assert.equal(style.sources.route.data.type, 'MultiLineString');
  assert.deepEqual(style.sources.route.data.coordinates, lines);
  assert.equal(markers.length, 1);
  assert.equal(markers[0].className, 'pin loop');
  assert.equal(markers[0].label, 'Savoie');
  // The precipitation layer is already available when slow GPX stages arrive.
  assert.equal(context.radarStage(1, 2, lines[1]), true);
  assert.equal(context.radarStage(0, 2, [[200, 80], point]), false);
  assert.equal(context.radarStage(0, 2, lines[0]), true);
  assert.equal(JSON.stringify(style.sources.route.data.coordinates), JSON.stringify(lines));
  assert.equal(markers.length, 1);
  assert.equal(statuses.length, 3);
  assert.equal(context.radarLocate([1, 150]), false);
  context.radarLocate([6.7, 45]);
  context.radarLocate([6.6, 45]);
  assert.equal(markers.length, 2);
  assert.deepEqual(frames.at(-1).center, [6.6, 45]);
  context.radarFit();
  assert.equal(fits.length, 0);
  assert.deepEqual(frames[0].center, point);
  assert.deepEqual(frames.at(-1).center, point);
  assert.equal(frames.at(-1).duration, 0);
  events.webglcontextlost();
  assert.deepEqual(statuses.at(-1), ['error']);
});

test('slow stages keep rider framing and restore loop pins even when the tail arrives first', () => {
  const pins = new Set(), paths = [];
  const context = vm.createContext({
    map: {getSource: () => ({setData: data => paths.push(data.coordinates)})},
    pin: (_, kind) => {
      pins.add(kind);
      return {remove: () => pins.delete(kind)};
    },
    maplibregl: {
      LngLatBounds: class { extend() {} },
      LngLat: {convert: p => ({point: p, distanceTo: q => String(p) === String(q.point) ? 0 : 500})},
    },
  });
  vm.runInContext(source('radar'), context);
  vm.runInContext('radarMap = map; radarPin = pin; radarAutoFit = false;', context);
  const start = [6, 45], mid = [6.8, 45.4];
  assert.ok(context.radarStage(1, 2, [mid, start]));
  assert.deepEqual([...pins], ['finish']);
  assert.ok(context.radarStage(0, 2, [start, mid]));
  assert.deepEqual([...pins], ['loop']);
  assert.equal(paths.length, 2);
  assert.equal(paths[0].length, 1);
  assert.equal(paths[1].length, 2);
});

test('the mobile radar keeps its existing console protocol', () => {
  const messages = [];
  const context = vm.createContext({console: {info: s => messages.push(s)}});
  vm.runInContext(source('radar'), context);
  vm.runInContext("radarNotify('ready'); radarNotify('loaded', 30); radarNotify('failed', 40); radarError();", context);
  assert.deepEqual(messages, ['radar:ready', 'radar:loaded:30', 'radar:failed:40', 'radar:error']);
});
