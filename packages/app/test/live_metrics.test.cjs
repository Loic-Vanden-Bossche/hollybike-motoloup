const test = require('node:test');
const assert = require('node:assert/strict');
const { Session, nextFuel, crew } = require('../assets/ride_map/live_metrics.js');

const track = [[5, 45, 0], [5, 45.09, 10000], [5, 45.18, 20000]];
const now = 1767100000000;
const fix = (ms, latitude, speed = 10) => ({ point: [5, latitude], time: now + ms, speed, accuracy: 3 });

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
