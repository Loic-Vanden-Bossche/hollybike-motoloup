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
  vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/live.js'), 'utf8'), context);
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
