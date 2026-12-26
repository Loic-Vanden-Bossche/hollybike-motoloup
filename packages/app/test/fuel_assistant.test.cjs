const { test } = require('node:test');
const assert = require('node:assert/strict');
const assistant = require('../assets/ride_map/fuel_assistant.js');
const now = 1767100000000;
const track = [[5, 45, 0], [5, 45.09, 10000], [5, 45.18, 20000]];
const key = assistant.scope(track, 12);
const prefs = {
  fuel: 'SP98', liters: 15, consumption: 5,
  bike: { tank: 19, reserve: 20 },
  reading: { key, time: now, limit: 49000 },
};
const personal = assistant.range(prefs, key, 0, null, now);
const group = { sharing: true, others: 2, reach: 19200, full: 230000, fuels: ['SP98', 'E10'] };
const shared = assistant.range(prefs, key, 0, group, now);
const station = (at, price = 1.8, extra = 0, duration = 0) => ({
  at, entry: at - 1500, exit: at + 1500, price, fuels: { SP98: {}, E10: {} },
  route: { meters: 3000 + extra, toPumpMeters: 1500 + extra / 2, extraMeters: extra, extraSeconds: duration },
});

test('readings are scoped to one stage or GPX, and expire even when the profile persists', () => {
  assert.equal(assistant.scope(track, 12), 'step:12');
  assert.equal(assistant.scope([], null), 'nearby');
  assert.notEqual(assistant.scope(track), assistant.scope(track.slice(1)));
  assert.equal(assistant.range(prefs, 'step:13', 0, group, now), null);
  assert.equal(assistant.range(prefs, key, 0, group, now + 86400001), null);
  assert.equal(assistant.range({ ...prefs, consumption: 0 }, key, 0, null, now), null);
  assert.equal(assistant.range({ ...prefs, reading: { key, limit: 50000 } }, key, 0, null, now), null);
});

test('range falls as the rider advances and a fill preserves the reserve', () => {
  const part = assistant.range(prefs, key, 10000, null, now);
  assert.equal(part.remaining, 39000);
  assert.equal(part.usable, 19000);
  assert.equal(part.reach, personal.reach);
  const filled = { ...prefs, reading: { key, time: now, limit: 390000 } };
  const full = assistant.range(filled, key, 10000, null, now);
  assert.equal(full.remaining, 380000);
  assert.equal(full.usable, 360000);
  assert.equal(assistant.range(prefs, key, 50000, null, now).usable, 0);
});

test('only opt-in uses group minima, all required grades, and the shortest full range', () => {
  assert.equal(shared.remaining, personal.remaining);
  assert.equal(shared.reach, group.reach);
  assert.equal(shared.full, group.full);
  assert.deepEqual(assistant.range(prefs, key, 0, { ...group, sharing: false }, now), personal);
  const options = [station(22400, 1.779, 950), station(13000, 1.929, 1200),
    { ...station(10000, 1.70), fuels: { SP98: {} } }];
  assert.equal(assistant.plan(options, shared, 0, 58000, prefs).stops[0].distance, 13600);
  assert.equal(assistant.plan(options.slice(0, 2), personal, 0, 58000, prefs).stops[0].distance, 22875);
  assert.deepEqual(assistant.plan(options, shared, 0, 15000, prefs).stops, []);
});

test('only verified road access counts, including the return to the planned route', () => {
  const farAccess = station(28500, 1.5, 2000);
  const unknown = { ...station(23000), route: null };
  const old = station(15000);
  delete old.route.toPumpMeters;
  assert.equal(assistant.plan([farAccess, unknown, old], personal, 0, 58000, prefs).stops.length, 0);
  const longReturn = station(26000, 1.6, 2000);
  const result = assistant.plan([longReturn], personal, 0, 385500, prefs);
  assert.equal(result.complete, false);
  assert.equal(result.reach, 385000);
  assert.equal(result.stops[0].distance, 27000);
});

test('choose a complete multi-stop plan and include previous detours in distance', () => {
  const rows = [station(5000, 1.4), station(24000, 1.9, 2000), station(380000, 1.8, 1000)];
  const result = assistant.plan(rows, personal, 0, 600000, prefs);
  assert.equal(result.complete, true);
  assert.deepEqual(result.stops.map(s => s.distance), [25000, 382500]);
  assert.equal(assistant.plan(rows, personal, 0, 382000, prefs).stops.length, 1);
});

test('the comparison includes detour fuel, caps the fill and excludes the time weighting from savings', () => {
  const a = station(20000, 1.8, 1000, 120), b = station(25000, 1.9, 0, 30);
  const cost = assistant.cost(a, { ...prefs, liters: 40 });
  assert.equal(cost.fill, 19);
  assert.equal(cost.extraLiters, .05);
  const first = assistant.plan([a,b], personal, 0, 58000, prefs).stops[0];
  assert.equal(first.s, a);
  assert.ok(Math.abs(first.saving - (1.9 * 15 - 1.8 * 15.05)) < 1e-8);
  assert.equal(assistant.plan([a], personal, 0, 58000, prefs).stops[0].saving, undefined);
});

test('a dense city does not consume all 12 automatic driving routes', () => {
  const stations = Array.from({ length: 60 }, (_, i) => station(1000 + i * 100));
  const remote = station(360000);
  const rows = assistant.shortlist([...stations, remote], personal, 0, 655000);
  assert.ok(rows.length <= 12);
  assert.ok(rows.includes(remote));
  assert.deepEqual(assistant.shortlist(stations, personal, 0, 10000), []);
});

test('map and Ride apply the same filters and the reserve starts on the line', () => {
  const row = { id: 12, point: [5, 45.09], fuels: { SP98: { updated: now, price: 1.8 } } };
  const rows = assistant.candidates([row, { ...row, highway: true }, { ...row, fuels: {} }],
    { ...prefs, avoid: true }, track[0], track, 0, true, now);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].entry, 8500);
  assert.equal(rows[0].exit, 11500);
  assert.equal(rows[0].trip.avoidHighway, true);
  assert.equal(assistant.beyond(track, 21000), null);
  assert.deepEqual(assistant.beyond(track, 15000).coordinates, [[5,45.135],[5,45.18]]);
});

test('an incomplete garage bike never gets tank, consumption or grade from comparison defaults', () => {
  const bike = { name: 'Honda CB500F', needsConsumption: true, needsFuel: true };
  const filter = { ...prefs, bike, reading: undefined };
  assert.deepEqual(assistant.profile(filter), { tank: '', average: '', grade: '' });
  assert.equal(assistant.range(filter, key, 0, null, now), null);
  bike.tank = 17.1;
  assert.equal(assistant.profile(filter).tank, 17.1);
  assert.deepEqual(assistant.profile(prefs), { tank: 19, average: 5, grade: 'SP98' });
});
