const { test } = require('node:test');
const assert = require('node:assert/strict');
const book = require('../assets/ride_map/roadbook_plan.js');
const geo = require('../assets/ride_map/fuel_plan.js');

const a = [5.9, 45.55],
  b = [5.87, 45.58],
  c = [5.92, 45.67];
function draft() {
  return {
    name: 'Col <test> & vallée',
    profile: 'winding',
    avoidHighways: true,
    avoidTolls: true,
    start: Date.parse('2026-12-20T23:40:00Z'),
    stops: [
      { point: a, kind: 'via', name: 'A', pause: 0 },
      { point: b, kind: 'food', name: 'B & C', pause: 50 },
      { point: c, kind: 'view', name: 'Col', pause: 15 },
    ],
  };
}
const leg = ({ start, end }) => ({ shape: [start, end], meters: 6500, seconds: 900, alternatives: 2 });

test('flight smooths hairpins independently of the exact route marker and preserves the zoom envelope', () => {
  const track = [[5, 45, 0], [5, 45.045, 5000], [5.0001, 45.045, 5008], [5.0001, 45, 10008]];
  const original = JSON.stringify(track);
  const total = track.at(-1)[2];
  for (const fps of [15, 30, 60]) {
    let angle;
    for (let frame = 0; frame <= 12 * fps; frame++) {
      const progress = frame / (12 * fps);
      const distance = total * progress;
      const {point, camera} = book.flightPose(track, distance, angle, 1 / fps);
      assert.deepEqual(point, geo.at(track, distance));
      if (frame === 0 || progress === 1) assert.deepEqual(camera.center, point);
      if (progress === .5) assert.ok(geo.distance(camera.center, point) > 10);
      const expected = 17.6 - Math.log2(total / 1000 + 1) + .32 * Math.sin(Math.PI * progress);
      assert.ok(Math.abs(camera.zoom - expected) < 1e-8);
      const metresPerPixel = 40075016 * Math.cos(point[1] * Math.PI / 180) / (512 * 2 ** camera.zoom);
      assert.ok(geo.distance(camera.center, point) < 21 * metresPerPixel);
      if (angle != null) assert.ok(Math.abs(camera.bearing - angle) <= 15 / fps + 1e-8);
      angle = camera.bearing;
    }
  }
  assert.equal(JSON.stringify(track), original);
});

test('flight handles the bearing wrap and holds its course across a folded lookahead', () => {
  const south = [[5, 45, 0], [4.9998, 44.99, 1112]];
  const pose = book.flightPose(south, 550, 179, .1);
  assert.ok(pose.camera.bearing > 179 && pose.camera.bearing < 180);
  const loop = [[5, 45, 0], [5, 45.0045, 500], [5, 45, 1000]];
  assert.equal(book.flightPose(loop, 490, 73, .1).camera.bearing, 73);
});

test('a real pan or pinch takes over the viewport while flight progress continues', async () => {
  const vm = require('node:vm');
  const route = await book.routing(leg).calculate(draft());
  const events = {}, cameras = [], positions = [];
  let tick;
  const node = {classList: {add() {}}, setAttribute() {}};
  const context = vm.createContext({
    Roadbook: book, FuelPlan: geo, route, devicePixelRatio: 2,
    document: {querySelectorAll: () => [], getElementById: () => node, createElement: () => ({})},
    readMapEconomy: () => false,
    requestAnimationFrame: callback => { tick = callback; },
    setTimeout() {}, ResizeObserver: class { observe() {} },
    rideStyle: () => ({sources: {route: {}}, layers: [{id: 'cities'}, {id: 'path', paint: {}}]}),
    maplibregl: {
      Map: class {
        doubleClickZoom = {disable() {}};
        on(event, handler) { events[event] = handler; }
        stop() {} resize() {} setPixelRatio() {}
        jumpTo(camera) { cameras.push(camera); events.movestart({}); }
      },
      Marker: class {
        setLngLat(point) { positions.push(point); return this; }
        addTo() { return this; }
      },
    },
  });
  vm.runInContext(require('node:fs').readFileSync(require.resolve('../assets/ride_map/roadbook.js'), 'utf8'), context);
  vm.runInContext('plan=route; doc=plan.doc; createMap(); loaded=true; fly()', context);
  tick(1000);
  tick(1040);
  assert.equal(cameras.length, 2);
  events.movestart({originalEvent: {type: 'touchmove'}});
  tick(1080);
  assert.equal(cameras.length, 2);
  assert.deepEqual(positions.at(-1), geo.at(route.track, route.length * node.value));
  assert.notDeepEqual(positions.at(-1), positions.at(-2));
});

test('roadbook includes first, intermediate and final stops across midnight', async () => {
  const doc = draft();
  doc.stops[0].pause = 5;
  const result = await book.routing(leg).calculate(doc);
  assert.equal(result.driving, 1800);
  assert.equal(result.pauses, 4200);
  assert.equal(result.meters, 13000);
  assert.equal(result.schedule[1].arrival, Date.parse('2026-12-21T00:00:00Z'));
  assert.equal(result.schedule[2].arrival, Date.parse('2026-12-21T01:05:00Z'));
  assert.equal(result.finish, Date.parse('2026-12-21T01:20:00Z'));
});

test('edits recalculate only neighboring legs, never pause changes', async () => {
  const seen = [];
  const engine = book.routing((input) => {
    seen.push(input);
    return leg(input);
  });
  const doc = draft();
  doc.stops.push(doc.stops[0]);
  const first = await engine.calculate(doc);
  assert.deepEqual(first.line, [a, b, c, a]);
  assert.equal(seen.length, 3);
  doc.stops[1].pause = 20;
  const second = await engine.calculate(doc);
  assert.equal(first.finish - second.finish, 30 * 60000);
  assert.equal(seen.length, 3);
  doc.stops[1].point = [5.872, 45.574];
  await engine.calculate(doc);
  assert.equal(seen.length, 5);
  doc.profile = 'scenic';
  doc.avoidHighways = false;
  await engine.calculate(doc);
  assert.equal(seen.length, 8);
  assert.deepEqual(seen.at(-1), {
    start: c,
    end: a,
    avoidHighways: false,
    avoidTolls: true,
    profile: 'scenic',
  });
});

test('concurrent edits share requests but stale responses cannot win', async () => {
  const resolvers = [];
  const engine = book.routing((input) => new Promise((resolve) => resolvers.push(() => resolve(leg(input)))));
  const request = engine.calculate(draft());
  const retry = engine.calculate(draft());
  await Promise.resolve();
  assert.equal(resolvers.length, 2);
  resolvers.forEach((resolve) => resolve());
  assert.equal(await request, null);
  assert.equal((await retry).meters, 13000);
});

test('a failed or disconnected leg cannot silently become a straight line', async () => {
  const doc = draft();
  await assert.rejects(book.routing(() => null).calculate(doc), /Tronçon/);
  await assert.rejects(book.routing((input) => ({ ...leg(input), shape: [a, a] })).calculate(doc), /Tronçon/);
  await assert.rejects(
    book
      .routing((input) => (input.end === c ? { ...leg(input), shape: [[5.8704, 45.58], c] } : leg(input)))
      .calculate(doc),
    /disjoints/,
  );
  doc.stops[1].point = a;
  await assert.rejects(book.routing(leg).calculate(doc), /20 m/);
  doc.stops[1].point = [2.5, 47];
  await assert.rejects(book.routing(leg).calculate(doc), /150 km/);
});

test('GPX 1.1 contains timed, escaped waypoints and the actual road geometry', async () => {
  const plan = await book
    .routing((input) => ({ ...leg(input), shape: [input.start, [5.88, 45.6], input.end] }))
    .calculate(draft());
  const gpx = book.gpx(plan);
  assert.match(gpx, /www.topografix.com\/GPX\/1\/1/);
  assert.match(gpx, /Col &lt;test&gt; &amp; vallée/);
  assert.match(gpx, /B &amp; C/);
  assert.match(gpx, /Restaurant · 50 min/);
  assert.equal(gpx.match(/<wpt /g).length, 3);
  assert.equal(gpx.match(/<trkpt /g).length, 5);
  assert.match(gpx, /lat="45.600000" lon="5.880000"/);
});

test('published geometry and exact schedule survive without routing', async () => {
  const plan = await book.routing(leg).calculate(draft());
  const saved = JSON.parse(JSON.stringify(book.feature(plan)));
  assert.deepEqual(book.read(saved), plan);
  saved.properties.roadbook.sections[1].end = 1;
  assert.throws(() => book.read(saved));
  saved.properties.roadbook.doc.stops[0].pause = -1;
  assert.equal(book.valid(saved.properties.roadbook.doc), false);
});

test('junctions and loops are re-routed from the actual snapped arrival', async () => {
  const doc = draft();
  doc.stops.push(doc.stops[0]);
  const start = [5.9002, 45.55],
    junction = [5.9202, 45.67];
  const queries = [];
  const planner = book.routing((input) => {
    queries.push(input);
    if (input.start === a) return { ...leg(input), shape: [start, b] };
    if (input.end === c) return { ...leg(input), shape: [b, junction] };
    return leg(input);
  });
  const result = await planner.calculate(doc);
  assert.deepEqual(result.line, [start, b, junction, start]);
  assert.equal(queries.length, 4);
  assert.deepEqual(queries.at(-1).start, junction);
  assert.deepEqual(queries.at(-1).end, start);
  assert.deepEqual(book.read(book.feature(result)).line, result.line);
});

test('turn vertices survive shared stops, duplicate points and editing', () => {
  const legs = [
    [a, a, [5.89, 45.57], b],
    [b, [5.91, 45.63], c],
  ].map((shape) => ({
    shape,
    meters: 12000,
    seconds: 800,
    junctions: [{ index: shape.length - 2, road: 'D 5' }],
  }));
  const saved = book.feature(book.assemble(draft(), legs));
  assert.deepEqual(
    saved.properties.roadbook.junctions.map((j) => j.index),
    [1, 3],
  );
  assert.deepEqual(book.read(saved).junctions, saved.properties.roadbook.junctions);
});

test('insertion projects onto the routed leg and retains the destination without a route', async () => {
  const { stops } = draft();
  const detour = [5.89, 45.66]; // Closer to the destination than to the first two waypoints.
  const plan = await book
    .routing((input) => (input.start === a ? { ...leg(input), shape: [a, detour, b] } : leg(input)))
    .calculate(draft());
  assert.equal(book.insertion([], null, a), 0);
  assert.equal(book.insertion(stops.slice(0, 1), null, b), 1);
  assert.equal(book.insertion(stops, plan, detour), 1);
  assert.equal(book.insertion(stops, plan, c), 2);
  assert.equal(book.insertion(stops, null, a), 2);
});

test('moving an endpoint or a pause leaves the previous order intact for undo', () => {
  const { stops } = draft();
  const moved = book.move(stops, 0, 2);
  assert.deepEqual(
    moved.map((s) => s.point),
    [b, c, a],
  );
  assert.deepEqual(
    stops.map((s) => s.point),
    [a, b, c],
  );
  assert.deepEqual(book.move(moved, 2, 0), stops);
  assert.equal(book.move(stops, 1, 0)[0].pause, 50);
});

test('the preview updates all times without replacing a selected route, including overnight', async () => {
  const original = await book.routing(leg).calculate(draft());
  const changed = draft();
  changed.name = 'Sortie du soir';
  changed.start += 120000;
  changed.stops[0].pause = 10;
  changed.stops[1].kind = 'fuel';
  changed.stops[1].pause = 20;
  const timed = book.retime(original, changed);
  assert.equal(timed.line, original.line);
  assert.equal(timed.track, original.track);
  assert.equal(timed.sections, original.sections);
  assert.equal(timed.schedule[1].arrival, Date.parse('2026-12-21T00:07:00Z'));
  assert.equal(timed.finish, Date.parse('2026-12-21T00:57:00Z'));
  assert.equal(timed.pauses, 2700);
  assert.equal(original.doc.stops[1].pause, 50);
  assert.deepEqual(book.read(book.feature(timed)), timed);
  assert.deepEqual(await book.routing(leg).calculate(changed), timed);
});

test('routing changes, moved pins and invalid pauses prevent reusing the old journey', async () => {
  const original = await book.routing(leg).calculate(draft());
  const doc = draft();
  for (const delta of [
    { profile: 'fast' },
    { avoidHighways: false },
    { avoidTolls: false },
    { stops: doc.stops.slice(1) },
    { stops: book.move(doc.stops, 1, 2) },
  ])
    assert.equal(book.retime(original, { ...doc, ...delta }), null);
  doc.stops[0].point = [5.899, 45.55];
  assert.equal(book.retime(original, doc), null);
  doc.stops[0].point = a;
  doc.stops[1].pause = 361;
  assert.equal(book.retime(original, doc), null);
  assert.equal(book.retime(null, draft()), null);
});

test('a failed leg is identified for editing and retry uses its successful neighbor', async () => {
  const calls = [];
  let fail = true;
  const engine = book.routing((input) => {
    calls.push(input.start);
    if (fail && input.end === c) throw new Error('Indisponible');
    return leg(input);
  });
  await assert.rejects(engine.calculate(draft()), { leg: 1, message: /Tronçon 2/ });
  fail = false;
  assert.ok(await engine.calculate(draft()));
  assert.deepEqual(calls, [a, b, b]);
});
