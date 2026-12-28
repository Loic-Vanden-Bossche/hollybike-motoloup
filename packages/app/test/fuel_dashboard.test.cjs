const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');
const FuelPlan = require('../assets/ride_map/fuel_plan.js');
const FuelAssistant = require('../assets/ride_map/fuel_assistant.js');
const LiveMetrics = require('../assets/ride_map/live_metrics.js');

// The two streets at the ends of this 91.3 km ride share a junction.
// The first GPS sample is 3 m from the return and 14 m from the outbound leg.
const point = (east, north) => [2 + east / (111195 * Math.cos(49 * Math.PI / 180)), 49 + north / 111195];
const points = [[0, 0], [0, 22825], [22825, 22825], [22825, 0], [0, 0]]
  .map(([x, y], i) => [...point(x, y), i * 22825]);

async function dashboard(options = {}) {
  const areas = [], picks = [];
  const stations = Array.from({length: 56}, (_, id) => ({
    id, point: point(id * 20 - 300, 500 + id * 10), ville: 'Ville', adresse: 'Rue ' + id,
    card: id % 2 === 0, highway: id % 4 === 2,
    fuels: {SP98: {price: 1.979, updated: Date.now() - (id % 8 === 4 ? 8 * 86400000 : 0)}},
  }));
  const node = () => ({
    children: [], lastElementChild: {}, classList: {add() {}, remove() {}, toggle() {}},
    setAttribute() {}, close() {}, showModal() {}, scrollIntoView() {},
    append(...children) { this.children.push(...children); },
    replaceChildren() { this.children.length = 0; },
  });
  const nodes = new Map();
  function get(id) {
    if (!nodes.has(id)) nodes.set(id, node());
    return nodes.get(id);
  }
  const page = vm.createContext({
    FuelPlan, FuelAssistant, FuelBrands: () => null,
    document: {
      getElementById: get, querySelector: get, querySelectorAll: () => [],
      createElement: node, addEventListener() {},
    },
    window: {
      addEventListener() {},
      flutter_inappwebview: {
        callHandler: (_, command, payload) => {
          if (command === 'stop') { picks.push(payload); return true; }
          if (command === 'route' && !options.failed) return {
            token: 9, meters: 2900, seconds: 310, toPumpMeters: 1100, extraSeconds: 120, extraMeters: 800,
          };
          if (command !== 'stations') return null;
          areas.push(payload);
          return {stations, fetchedAt: Date.now()};
        },
      },
    },
    planning: {init() {}, update() {}, resetOrigin() {}, syncBike() {}, range() {}, queue: () => []},
    setInterval() {}, requestAnimationFrame: callback => callback(),
  });
  vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/fuel.js'), 'utf8'), page);
  page.mount = () => {};
  page.openFuel({points: options.noTrack ? [] : points}, {reduced: true, ...options});
  await new Promise(resolve => setImmediate(resolve));
  return {
    gps: page.fuelPosition, mode: page.setMode, areas, picks, get,
    async station() {
      get('items').children.find(el => el.className === 'row').onclick();
      await new Promise(resolve => setImmediate(resolve));
    },
    count: () => get('items').children.filter(el => el.className === 'row').length,
    message: () => get('items').children[0]?.textContent,
    retry: () => get('items').children.find(el => el.className === 'retry').onclick(),
    filter(checked) {
      get('options').elements = {
        namedItem: name => name in checked ? {type: 'checkbox', checked: checked[name]} : null,
      };
      get('options').onsubmit({preventDefault() {}});
    },
  };
}

test('switching from nearby to along the loop keeps stations ahead of the departure', async () => {
  const page = await dashboard();
  page.gps(point(14, 3));
  assert.equal(page.count(), 56);
  page.mode(true);
  assert.equal(page.count(), 56);
  page.filter({card: true, avoid: true, recent: true});
  assert.equal(page.count(), 7);
  page.mode(false);
  assert.equal(page.count(), 7);
  page.mode(true);
  assert.equal(page.count(), 7);
  page.gps(null);
  page.gps(point(12, 4));
  assert.equal(page.count(), 7);
  assert.equal(page.areas.length, 1);
});

test('reopening at the real finish and recovering GPS never starts another lap', async () => {
  const page = await dashboard({along: true, progress: 91210});
  assert.equal(page.count(), 0);
  page.gps(point(14, 3));
  assert.equal(page.count(), 0);
  page.gps(null);
  // The next sample has drifted towards the first leg.
  page.gps(point(3, 14));
  assert.equal(page.count(), 0);
  assert.match(page.message(), /moins de 100 m/);
  page.retry();
  assert.equal(page.count(), 56);
  page.mode(true);
  assert.equal(page.count(), 0);
});

test('a corrected pass refreshes the missing corridor without repeated requests on GPS drift', async () => {
  const page = await dashboard({along: true, progress: 91210});
  assert.equal(page.areas.length, 1);
  assert.ok(page.areas[0].length <= 3);
  // Only 200 m away from the finish, but clearly on the first street.
  page.gps(point(0, 200));
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(page.count(), 56);
  assert.equal(page.areas.length, 2);
  assert.ok(page.areas[1].length > 9);
  page.gps(point(2, 201));
  page.mode(false);
  page.mode(true);
  assert.equal(page.areas.length, 2);
});

test('nearby pumps outside the route corridor stay excluded even on a fresh departure', () => {
  const here = point(14, 3);
  const track = FuelPlan.locate(points, here);
  assert.ok(track.meters < 5);
  const pumps = [point(100, 550), point(-3500, 700)].map((location, id) => ({
    id, point: location, fuels: {SP98: {price: 2, updated: Date.now()}},
  }));
  const candidates = along =>
    FuelAssistant.candidates(pumps, {fuel: 'SP98'}, here, points, track.meters, along, Date.now());
  assert.deepEqual(candidates(false).map(s => s.id), [0, 1]);
  assert.deepEqual(candidates(true).map(s => s.id), [0]);
});

test('Ride and the station map agree on the start of a loop without biasing an open route', () => {
  const here = point(14, 3);
  const ride = new LiveMetrics.Session(points);
  const now = Date.now();
  ride.accept({point: here, time: now, accuracy: 5, speed: 0}, now);
  assert.ok(ride.meters < 5);
  assert.equal(ride.read(now).arrived, false);
  const open = [...points, [...point(-1000, 0), 92300]];
  assert.equal(FuelPlan.locate(open, here).meters, FuelPlan.project(open, here).meters);
});

test('guidance adds only the previewed personal stop and shows the return kilometre', async () => {
  const page = await dashboard({guidance: true, along: true, progress: 10});
  await page.station();
  assert.equal(page.get('personal-stop').hidden, false);
  assert.equal(page.get('add-stop').hidden, false);
  assert.match(page.get('estimate').textContent, /[+]2 min · [+]800 m/);
  assert.match(page.get('return-point').textContent, /Retour au km 2,0/);
  await page.get('add-stop').onclick();
  assert.equal(page.picks.length, 1);
  assert.equal(page.picks[0].token, 9);
  assert.equal(page.picks[0].entry, 10);
  assert.ok(page.picks[0].exit >= 1999);
  assert.equal(page.picks[0].shape, undefined);
});

test('Ride and solo offer a validated stop when starting guidance, never in nearby mode', async () => {
  for (const progress of [undefined, 10]) {
    const page = await dashboard({startGuidance: true, along: true, progress});
    await page.station();
    assert.equal(page.get('personal-stop').hidden, false);
    assert.equal(page.get('add-stop').hidden, false);
    assert.match(page.get('add-stop').textContent, /Démarrer le guidage/);
    await page.get('add-stop').onclick();
    assert.equal(page.picks[0].token, 9);
  }
  const nearby = await dashboard({startGuidance: true, along: false});
  await nearby.station();
  assert.equal(nearby.get('add-stop').hidden, true);
});

test('Explorer distinguishes permission, settings and a pending GPS fix', async () => {
  const page = await dashboard({noTrack: true});
  for (const [status, message] of [
    ['blocked', /Android bloque/], ['disabled', /désactivée/],
    ['denied', /Autorisez/], ['searching', /Recherche du signal/],
  ]) {
    page.gps(null, status);
    assert.match(page.message(), message);
  }
  page.gps(point(14, 3));
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(page.count(), 56);
});

test('missing route, stale progress, nearby and editor never add a personal stop', async () => {
  for (const options of [{failed: true}, {progress: null}, {along: false}, {guidance: false, picker: true}]) {
    const page = await dashboard({guidance: true, along: true, progress: 0, ...options});
    await page.station();
    assert.ok(page.get('personal-stop').hidden || page.get('add-stop').hidden);
    await page.get('add-stop').onclick();
    assert.equal(page.picks.length, 0);
  }
});
