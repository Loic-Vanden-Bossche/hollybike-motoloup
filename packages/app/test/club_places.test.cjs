const test = require('node:test');
const assert = require('node:assert/strict');
const places = require('../assets/ride_map/club_places.js');
const roadbook = require('../assets/ride_map/roadbook_plan.js');

const route = {
  track: [
    [5, 45, 0],
    [5.1, 45, 7900],
    [5.1, 45.1, 19000],
    [5.2, 45.1, 26900],
  ],
  sections: [{ end: 2 }, { end: 3 }],
};
const stops = [0, 2, 3].map((i) => ({ point: route.track[i].slice(0, 2) }));
const food = { id: 2, name: 'L’Étape', category: 'food', point: [5.15, 45.11] };
const view = { id: 1, name: 'Belvédère', category: 'view', point: [5.1, 45.02] };
const road = { id: 3, name: 'Bauges', category: 'road', point: [5.15, 45.16] };
const entries = places.along([road, food, view], route);

test('filters along the actual road in riding order, not the straight line between stops', () => {
  const near = places.filter(entries, '', '', true);
  assert.deepEqual(
    near.map((e) => e.item.id),
    [1, 2],
  );
  assert.ok(near[0].match.d < 1);
  assert.ok(Math.abs(near[1].match.d - 1112) < 2);
  assert.equal(places.filter(entries, '', 'etape', false)[0].item, food);
  assert.equal(places.filter(entries, 'road', '', true).length, 0);
  assert.equal(places.filter(entries, 'road', '', false)[0].item, road);
  assert.equal(places.filter(places.along([road], null), '', '', false).length, 1);
});

test('club visits prefill a pause and the right leg without modifying the draft or embedding private data', () => {
  const prev = structuredClone(stops);
  const first = places.visit(view, stops, route);
  assert.equal(first.position, 1);
  assert.equal(first.stop.pause, 10);
  const second = places.visit({ ...food, note: 'club only', posts: [{}] }, stops, route);
  assert.equal(second.position, 2);
  assert.deepEqual(second.stop, { name: food.name, point: food.point, kind: 'food', pause: 60 });
  assert.deepEqual(stops, prev);
  assert.equal(places.visit(food, [], null).position, 0);
  assert.equal(places.visit(food, stops.slice(0, 1), null).position, 1);
  assert.equal(places.visit(food, stops, null).position, 2);
  assert.equal(places.visit(food, [{ point: [5.15, 45.1101] }], null), null);
  for (const key of ['water', 'pump', 'shelter', 'charging', 'parking', 'workshop']) {
    assert.equal(places.categories[key].kind, 'pause');
  }
  for (const category of Object.keys(places.categories)) {
    const { stop } = places.visit({ ...food, category }, [], null);
    assert.ok(
      roadbook.valid({
        stops: [stop],
        start: 1,
        name: 'Test',
        profile: 'fast',
        avoidTolls: false,
        avoidHighways: true,
      }),
    );
  }
});

test('screen clusters allow selection at the same coordinates and omit offscreen markers', () => {
  const near = places.along([view, { ...view, id: 4 }, food, road]);
  const groups = [
    ...places.clusters(near, ([x, y]) => ({ x: (x - 5) * 1000, y: (y - 45) * 1000 }), 320, 126),
  ];
  assert.deepEqual(
    groups.map((g) => g.map((e) => e.item.id)),
    [[1, 4], [2]],
  );
});

test('loads successive pages by last id, refuses loops and propagates outages', async () => {
  const dataset = Array.from({ length: 401 }, (_, i) => ({ ...view, id: i * 2 + 1 }));
  const cursors = [];
  const result = await places.load((after) => {
    cursors.push(after);
    return dataset.filter((row) => row.id > after).slice(0, 200);
  });
  assert.deepEqual(cursors, [0, 399, 799]);
  assert.deepEqual(result, dataset);
  await assert.rejects(
    places.load(() => dataset.slice(0, 200)),
    /incomplète/,
  );
  await assert.rejects(places.load(() => ({ error: 'offline' })));
  assert.deepEqual(await places.load(() => []), []);
});

test('primary locations lead the directory and remain distinct from community places', () => {
  const local = {
    ...view,
    id: 8,
    name: 'Zéphyr',
    category: 'club',
    primary: true,
    address: 'Chambéry',
    cover: 24,
  };
  const branch = { ...food, id: 9, category: 'club', primary: false, name: 'Atelier' };
  const before = [food, local, branch];
  assert.equal(places.filter(places.along(before, null), '', '', false)[0].item, local);
  assert.equal(places.filter(places.along(before, null), 'club', 'chambery', false)[0].item, local);
  const updated = places.replace(before, branch.id, { ...branch, primary: true });
  assert.deepEqual(
    updated.filter((s) => s.primary).map((s) => s.id),
    [9],
  );
  assert.equal(local.primary, true);
  assert.equal(places.replace(updated, 8, null).length, 2);
  assert.deepEqual(places.visit(local, [], null).stop, {
    name: local.name,
    kind: 'via',
    point: view.point,
    pause: 0,
  });
});
