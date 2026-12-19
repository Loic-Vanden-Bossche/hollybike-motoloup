const { test } = require('node:test');
const assert = require('node:assert/strict');
const book = require('../assets/ride_map/roadbook_plan.js');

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
  const legs = [[a, a, [5.89, 45.57], b], [b, [5.91, 45.63], c]].map(shape => ({
    shape, meters: 12000, seconds: 800, junctions: [{ index: shape.length - 2, road: 'D 5' }],
  }));
  const saved = book.feature(book.assemble(draft(), legs));
  assert.deepEqual(saved.properties.roadbook.junctions.map(j => j.index), [1, 3]);
  assert.deepEqual(book.read(saved).junctions, saved.properties.roadbook.junctions);
});
