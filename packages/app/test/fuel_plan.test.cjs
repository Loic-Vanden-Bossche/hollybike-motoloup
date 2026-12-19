const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const plan = require('../assets/ride_map/fuel_plan.js');
const identify = require('../assets/ride_map/fuel_brands.js');

test('network names retain their variants while sharing the right logo', () => {
  for (const [label, name, network] of [
    ['  Station-service INTERMARCHE  ', 'Intermarché', 'Intermarché'],
    ['esso express', 'Esso Express', 'Esso'],
    ['Carrefour Market', 'Carrefour Market', 'Carrefour'],
    ['Access - TotalEnergies', 'TotalEnergies Access', 'TotalEnergies'],
    ['E. LECLERC', 'E.Leclerc', 'E.Leclerc'],
    ['Station U', 'Station U', 'Super U'],
  ]) {
    assert.deepEqual(identify(label), { name, logo: identify(network).logo });
  }
});

test('cached stations and independent names never pick up an unrelated logo or URL', () => {
  for (const value of [undefined, null, '', '  ', 42]) assert.equal(identify(value), null);
  for (const name of ['Garage du Lac', 'Relais près de Shell', 'constructor', 'https://example.org/esso.svg']) {
    assert.deepEqual(identify(name), { name, logo: null });
  }
});

test('every mapped network has a local asset included in the Flutter bundle', () => {
  const root = path.join(__dirname, '..');
  const networks = [
    'TotalEnergies', 'Intermarché', 'Carrefour', 'E.Leclerc', 'AVIA', 'Esso', 'Super U',
    'Auchan', 'Eni', 'Netto', 'Dyneff', 'Élan', 'Shell', 'ViTO', 'Match', 'SPAR', 'Fulli',
    'BP', 'DATS 24', 'Gulf', 'AS 24', 'G20',
  ];
  const files = fs.readdirSync(path.join(root, 'assets/ride_map/fuel_brands'));
  assert.deepEqual(
    networks.map((name) => identify(name).logo).sort(),
    files.map((file) => 'fuel_brands/' + file).sort(),
  );
  assert.match(fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8'), /- assets\/ride_map\/fuel_brands\//);
});

const route = [
  [5, 45, 0],
  [5, 45.09, 10000],
  [5, 45.18, 20000],
];
const station = { id: 42, point: [5.005, 45.09] };

test('nearby search without GPX only asks for access directions in a 10 km radius', () => {
  const item = plan.candidate(station, [5, 45.08], [], 0, false, true);
  assert.deepEqual(item.trip, { stationId: 42, start: [5, 45.08], avoidHighway: true });
  assert.equal(plan.candidate(station, [5, 45.25], [], 0, false, false), null);
});

test('route search clips the detour to the untravelled section, in travel order', () => {
  const stop = plan.candidate(station, [5, 45.081], route, 9000, true, false);
  assert.equal(stop.ahead, 1000);
  assert.deepEqual(stop.trip.start, [5, 45.081]);
  assert.deepEqual(stop.trip.via, [5, 45.09]);
  assert.deepEqual(stop.trip.end, [5, 45.1035]);
  assert.equal(plan.candidate(station, [5, 45.1], route, 11111, true, false), null);
  assert.equal(plan.candidate({ ...station, point: [5.05, 45.09] }, route[0], route, 0, true, false), null);
  assert.equal(plan.candidate(station, route[2], route, 20000, true, false), null);
});

test('a later visit on a loop stays eligible, and projection resolves the crossing using previous progress', () => {
  const loop = [...route, [5, 45.09, 30000], [5, 45, 40000]];
  assert.equal(plan.project(loop, [5, 45.09], 0, 29900).meters, 30000);
  const stop = plan.candidate(station, route[2], loop, 20000, true, false);
  assert.equal(stop.ahead, 10000);
  assert.ok(stop.trip.start[1] > stop.trip.end[1]);
});

test('coverage samples are bounded, rounded and include destination', () => {
  const area = plan.area(route, [5.001, 45.002], 5000);
  assert.deepEqual(area, [
    [5, 45],
    [5, 45.05],
    [5, 45.14],
    [5, 45.18],
  ]);
  assert.equal(
    plan.area(
      [
        [1, 45, 0],
        [4, 47, 850000],
      ],
      [1, 45],
      0,
    ).length,
    64,
  );
});

test('recommendation accounts for fuel and time with no invented zero detour', () => {
  const nearby = { price: 1.9, route: { extraMeters: 500, extraSeconds: 60 } };
  const cheap = { price: 1.85, route: { extraMeters: 10000, extraSeconds: 800 } };
  assert.ok(plan.score(nearby, 15, 5) < plan.score(cheap, 15, 5));
  assert.equal(plan.score({ price: 1.8 }, 15, 5), Infinity);
});
