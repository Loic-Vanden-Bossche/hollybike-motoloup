const test = require('node:test');
const assert = require('node:assert/strict');
const plan = require('../assets/ride_map/fuel_plan.js');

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
