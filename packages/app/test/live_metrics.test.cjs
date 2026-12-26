const test = require('node:test');
const assert = require('node:assert/strict');
const { Session, nextFuel, crew } = require('../assets/ride_map/live_metrics.js');

const track = [[5, 45, 0], [5, 45.09, 10000], [5, 45.18, 20000]];
const now = 1767100000000;
const fix = (ms, latitude, speed = 10) => ({ point: [5, latitude], time: now + ms, speed, accuracy: 3 });

test('free rides follow fresh GPS without a planned line, ETA, arrival or deviation', () => {
  const ride = new Session([], true);
  assert.equal(ride.read(now).valid, false);
  assert.equal(ride.accept(fix(0, 45, 0), now), true);
  assert.equal(ride.accept({ ...fix(1000, 45.0001), heading: 350 }, now + 1000), true);
  assert.equal(ride.heading, 350);
  assert.equal(ride.moving, true);
  assert.deepEqual(ride.read(now + 1000), {
    valid: true, onTrack: false, remaining: null, speed: 36, eta: null, arrived: false,
  });
  assert.equal(ride.accept(fix(2000, 45.09), now + 2000), false);
  assert.equal(ride.accept(fix(2000, 45), now + 2000), true);
  assert.equal(ride.heading, 180);
  assert.equal(ride.off, false);
  assert.equal(ride.meters, null);
  assert.equal(ride.total, null);
  assert.equal(nextFuel([], {}, ride, now), null);
  assert.equal(ride.read(now + 15000).speed, null);
  assert.equal(ride.moving, true);
  ride.accept(fix(16000, 45, 0), now + 16000);
  assert.equal(ride.moving, true);
  ride.accept(fix(19000, 45, 0), now + 19000);
  assert.equal(ride.moving, false);
  assert.deepEqual(ride.recorded, { meters: 0, seconds: 0, ascent: 0 });
  assert.deepEqual(ride.trail, []);
});

test('only the private journal updates free ride totals and replaces the trail on resume', () => {
  const ride = new Session([], true);
  const totals = { meters: 2510, seconds: 215, ascent: 123 };
  const trail = Array.from({ length: 270 }, (_, i) => [5, 45 + i / 10000]);
  assert.equal(ride.record({ ...totals, trail }), true);
  assert.deepEqual(ride.trail, trail.slice(-256));
  assert.deepEqual(ride.recorded, totals);
  assert.equal(ride.read(now).valid, false);
  assert.equal(ride.record({ ...totals, trail }), false);
  assert.equal(ride.record({ ...totals, seconds: 220 }), false);
  assert.equal(ride.recorded.seconds, 220);
  assert.equal(ride.trail.length, 256);
  ride.accept(fix(0, 45), now);
  assert.equal(ride.record({ ...totals, seconds: 220, trail: [] }), true);
  assert.deepEqual(ride.trail, []);
  assert.equal(ride.record({ meters: -1, seconds: 0, ascent: NaN, trail: [
    [5, 45], [5, Infinity], [5, 45.1], [190, 45.2], [6, 46, 99], [6, 46.1],
  ] }), true);
  assert.deepEqual(ride.trail, [[6, 46], [6, 46.1]]);
  assert.deepEqual(ride.recorded, { ...totals, seconds: 220 });
  assert.deepEqual(ride.fix.point, [5, 45]);
  assert.equal(new Session(track).record({ ...totals, trail }), false);
});

test('live fixes extend the written free ride trail only across continuous samples', () => {
  const ride = new Session([], true);
  const first = fix(0, 45);
  ride.accept(first, now);
  ride.record({trail: [first.point]});
  const second = fix(1000, 45.0001);
  ride.accept(second, now + 1000);
  assert.deepEqual(ride.tail, [second.point]);
  assert.equal(ride.recorded.meters, 0);
  ride.record({trail: [first.point, second.point]});
  assert.deepEqual(ride.tail, []);
  ride.accept(fix(2000, 45.0002), now + 2000);
  assert.equal(ride.tail.length, 1);
  ride.accept(fix(20000, 45.002, 0), now + 20000);
  assert.deepEqual(ride.tail, []);
  assert.equal(ride.hasHeading, false);
  ride.accept(fix(21000, 45.0021), now + 21000);
  assert.deepEqual(ride.tail, []);
});

test('live speed is m/s, ETA uses observed moving speed and goes stale with GPS', () => {
  const ride = new Session(track);
  assert.equal(ride.read(now).remaining, null);
  assert.equal(ride.accept(fix(0, 45.09), now), true);
  assert.deepEqual(ride.read(now), { valid: true, onTrack: true, remaining: 10000, speed: 36,
    eta: now + 1000000, arrived: false });
  const stale = ride.read(now + 13000);
  assert.equal(stale.valid, false);
  assert.equal(stale.eta, null);
  assert.equal(stale.speed, null);
  assert.equal(stale.remaining, null);
});

test('rejects invalid fixes, duplicate times, jumps and low accuracy', () => {
  const ride = new Session(track);
  assert.equal(ride.accept({ ...fix(0, 45), accuracy: 140 }, now), false);
  assert.equal(ride.accept(fix(-13000, 45), now), false);
  assert.equal(ride.accept(fix(0, 45), now), true);
  assert.equal(ride.accept(fix(0, 45), now), false);
  assert.equal(ride.accept(fix(1000, 45.06), now + 1000), false);
  assert.equal(ride.accept(fix(1000, NaN), now + 1000), false);
  assert.equal(ride.meters, 0);
});

test('off-route fixes show actual speed but suppress GPX estimates until return', () => {
  const ride = new Session(track);
  ride.accept({ ...fix(0, 45.08),point: [5.1,45.08] }, now);
  assert.equal(ride.read(now).speed, 36);
  assert.equal(ride.read(now).remaining, null);
  ride.accept(fix(30000, 45.18), now + 30000);
  assert.equal(ride.read(now + 30000).arrived, true);
});

test('a moving rider needs a confirmed stop to unlock controls', () => {
  const ride = new Session(track);
  ride.accept(fix(0, 45.001), now);
  ride.accept(fix(1000, 45.001, 0), now + 1000);
  assert.equal(ride.moving, true);
  ride.accept(fix(4000, 45.001, 0), now + 4000);
  assert.equal(ride.moving, false);
  assert.equal(ride.read(now + 4000).speed, 0);
  ride.accept(fix(5000, 45.001, -1), now + 5000);
  assert.equal(ride.read(now + 5000).speed, null);
});

test('loop starts and intersections do not skip to the last leg', () => {
  const ride = new Session([...track, [5.1, 45.18, 28000], [5, 45, 50000]]);
  ride.accept(fix(0,45),now);
  ride.accept(fix(1000,45.0001),now + 1000);
  assert.ok(ride.meters < 20);
});

test('next compatible pump respects distance along the route, not catalogue order', () => {
  const session = new Session(track);
  session.accept(fix(0, 45.09), now);
  const stations = [45.14, 45.04, 45.1, 45.12].map((lat,id) => ({
    id, point:[5,lat], highway:id === 2, card:id === 0,
    fuels:{ SP98:{ price:1.75,updated:now } },
  }));
  function id(prefs = {}) { return nextFuel(stations, { fuel:'SP98', ...prefs }, session, now)?.station.id; }
  assert.equal(id(), 2);
  assert.equal(id({ avoid:true }), 3);
  assert.equal(id({ card:true }), 0);
  assert.equal(id({ fuel:'E10' }), undefined);
});

test('only recent shared positions are shown, never the rider twice', () => {
  const positions = [0,-61000,-5000,12000].map((ms,id)=>({...fix(ms,45),id}));
  assert.deepEqual(crew(positions,0,now).map(p=>p.id),[2]);
  assert.deepEqual(crew(positions,0,now+90000),[]);
});
