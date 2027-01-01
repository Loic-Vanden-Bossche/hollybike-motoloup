const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

// Exercise the actual Flutter entry points. No tiles, geocoding, station
// catalogue or routing service should be needed to start a free ride.
function dashboard() {
  const elements = new Map(), actions = [], centers = [];
  function element(id) {
    if (!elements.has(id)) elements.set(id, {
      style: {}, firstElementChild: {style: {}}, lastElementChild: {style: {}},
      setAttribute() {}, append() {}, classList: {toggle() {}, add() {}},
      querySelector: key => element(id + key),
    });
    return elements.get(id);
  }
  element('sketch').hidden = true;
  let now = 100000;
  const context = vm.createContext({
    document: {getElementById: element, querySelector: element, querySelectorAll: () => []},
    window: {addEventListener() {}}, console: {info: s => actions.push(s)},
    setInterval() {}, clearInterval() {}, cancelAnimationFrame() {},
    Date: {now: () => now}, performance: {now: () => now},
    FuelPlan: require('../assets/ride_map/fuel_plan.js'),
    LiveMetrics: require('../assets/ride_map/live_metrics.js'),
    riders: new Map(),
  });
  for (const asset of ['cartography', 'fuel_brands', 'live']) {
    vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/' + asset + '.js'), 'utf8'), context);
  }
  context.initMap = () => {
    centers.push(vm.runInContext('session.fix.point', context));
    vm.runInContext('map = {stop() {}}', context);
  };
  const open = live => context.openRide({points: []}, {
    title: 'Balade libre', day: true, reduced: true, event: {positions: []}, live,
  });
  const fix = (speed, accuracy = 4) => {
    now += 1000;
    context.liveFix({point: [5, 45], time: now, accuracy, heading: 90, speed});
  };
  return {element, context, actions, centers, open, fix};
}

test('one shared station filter follows club, day, night and reset without changing the brand', () => {
  const {element, context, open} = dashboard();
  const channels = [];
  let filter, custom = false;
  Object.assign(element('ride'), {
    classList: { add() {}, toggle(name, on) { if (name === 'club-map') custom = on; } },
    style: { setProperty() {}, removeProperty() {} },
    querySelector: id => id === '#fuel-inks' && filter,
    insertAdjacentHTML(_, markup) {
      assert.equal(filter, undefined);
      assert.match(markup, /id="fuel-inks"/);
      assert.match(markup, /<feFuncR .*<feFuncG .*<feFuncB /);
      filter = markup;
    },
    querySelectorAll: () => [0, 1, 2].map(i => ({
      setAttribute(name, value) {
        assert.equal(name, 'tableValues');
        channels[i] = value.split(' ').map(v => Math.round(255 * Number(v)));
      },
    })),
  });
  open({personal: true, free: true});
  assert.equal(filter, undefined);
  const night = { base: '#123456', ink: '#fdecda', accent: '#cba987', surface: '#325476', action: '#ffeebb' };
  context.syncMapTheme({day: false, dark: night});
  assert.equal(custom, true);
  assert.deepEqual(channels, [[0xfd, 0xcb, 0x12], [0xec, 0xa9, 0x34], [0xda, 0x87, 0x56]]);
  const light = {...night, ink: night.base, base: night.ink, accent: '#abcdef'};
  context.syncMapTheme({day: true, light});
  assert.deepEqual(channels, [[0x12, 0xab, 0xfd], [0x34, 0xcd, 0xec], [0x56, 0xef, 0xda]]);
  assert.equal(vm.runInContext("FuelBrands('Esso Express').name", context), 'Esso Express');
  context.syncMapTheme({day: true});
  assert.equal(custom, false);
});

test('only an explicit private free ride can boot without a track', () => {
  const {element, context, centers, open, fix} = dashboard();
  assert.equal(open({}), false);
  assert.equal(open({personal: true}), false);
  assert.equal(open({free: true}), false);
  assert.equal(open({free: true, personal: true}), true);
  assert.ok(element('crew').hidden && element('board').hidden && element('rest').hidden);
  assert.ok(element('.progress').hidden && element('guide').disabled);
  context.syncRideRecording({meters: 2345, seconds: 3753, ascent: 110, trail: [[5, 45]]});
  assert.equal(element('remaining').textContent, '2,3');
  assert.equal(element('eta').textContent, '01:02:33');
  fix(0, 95);
  assert.equal(centers.length, 0);
  fix(0);
  assert.deepEqual(centers, [[5, 45]]);
  assert.equal(element('timeLabel').textContent, 'Durée');
  assert.equal(element('distanceLabel').textContent, 'Distance parcourue');
});

test('live follow crosses north by the short arc and softens speed and heading spikes', () => {
  const {context} = dashboard();
  vm.runInContext('lastCenter=[5,45]; map={getBearing:()=>-1,getZoom:()=>15.8}', context);
  const north = context.followView(true, 20, 2, 880);
  assert.ok(north.bearing > -1 && north.bearing < 2);
  assert.equal(context.followView(true, 20, 359.5, 880).bearing, -1);
  assert.ok(Math.abs(context.followView(true, 20.1, 180, 880).zoom - north.zoom) < .02);
  const bend = context.followView(true, 35, 175, 880);
  assert.ok(bend.bearing < 28 && bend.bearing > 20);
  assert.ok(bend.zoom >= 15.58);
  vm.runInContext('reduced=true', context);
  assert.equal(context.followView(false, 20, 179, 0).bearing, 0);
  vm.runInContext('eco=true', context);
  assert.equal(context.followView(false, 20, 179, 0).zoom, 14);
});

test('moving the camera never moves the rider off their measured position', () => {
  const {context, element} = dashboard();
  const measured = [5.1, 45.1], centers = [], marker = {isConnected:true, classList:{toggle(){}}};
  element('dash').getBoundingClientRect = () => ({right:400, top:580});
  Object.assign(context, {innerWidth:400, innerHeight:800, measured, marker, centers});
  vm.runInContext(`
    loaded=true; stage={free:true}; cameraStarted=true; lastCenter=[5,45];
    session={fix:{point:measured}, moving:true, speed:20, heading:120, read:()=>({valid:true})};
    me={getElement:()=>marker, setLngLat:p=>marker.point=p, setRotation:r=>marker.angle=r};
    map={getBearing:()=>10, getZoom:()=>16, easeTo:v=>centers.push(v)};
  `, context);
  context.paintFix(false);
  assert.equal(marker.point, measured);
  assert.equal(marker.angle, 110);
  assert.equal(centers[0].center, measured);
  assert.ok(centers[0].bearing < 40);
  assert.equal(vm.runInContext('session.heading', context), 120);
});

test('leaving for a destination or fuel requires a fresh stop and no movement lock', () => {
  const {element, context, actions, open, fix} = dashboard();
  open({personal: true, free: true});
  function press() {
    element('guide').onclick();
    element('fuel').onclick();
  }
  press();
  fix(10);
  assert.equal(element('speed').textContent, 36);
  assert.ok(element('freeActions').hidden);
  press();
  fix(0);
  press();
  assert.deepEqual(actions, []);
  for (let i = 0; i < 3; i++) fix(0);
  press();
  assert.deepEqual(actions.splice(0), ['live-ride:guide', 'live-ride:fuel']);
  context.suspendRide();
  press();
  context.resumeRide();
  press();
  assert.equal(element('speed').textContent, '–');
  fix(-1);
  press();
  fix(0);
  context.liveIssue('GPS interrompu');
  press();
  assert.equal(element('speed').textContent, '–');
  assert.deepEqual(actions, []);
});

test('radar is opt in only at a stop and never activates without a loaded map', () => {
  const {element, context, actions, open, fix} = dashboard();
  open({personal:true, free:true});
  const press = () => element('radar').onclick();
  fix(0);
  press();
  assert.deepEqual(actions, []);
  vm.runInContext('loaded=true', context);
  press();
  assert.deepEqual(actions.splice(0), ['live-ride:radar-on']);
  vm.runInContext('loaded=false', context);
  fix(12);
  vm.runInContext('loaded=true', context);
  press();
  context.suspendRide();
  press();
  assert.deepEqual(actions, []);
  vm.runInContext('loaded=false', context);
  context.resumeRide();
  for(let i=0;i<4;i++) fix(0);
  vm.runInContext('loaded=true', context);
  press();
  assert.deepEqual(actions, ['live-ride:radar-off']);
});
