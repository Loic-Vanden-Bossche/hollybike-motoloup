const test = require('node:test');
const assert = require('node:assert/strict');
const { coverage, mesh, ribbon, flight, camera, quality } = require('../assets/ride_map/terrain.js');

const focus = { x: 180, y: 350 };
const viewport = { width: 360, height: 800 };
const center = { x: 500, y: 500 };

test('DEM coverage encloses the map and limits downloads across zoom levels', () => {
  for (const z of [1, 5, 9.5, 11, 12, 14, 16]) {
    const nw = { x: 0.4863, y: 0.3547 };
    const world = 512 * 2 ** z;
    const c = coverage(nw, 1250, 1250, world);
    assert.ok(c.z <= 12 && c.cols * c.rows <= 16);
    const scale = 2 ** c.z;
    assert.ok(c.left <= nw.x * scale && c.top <= nw.y * scale);
    assert.ok(c.left + c.cols >= (nw.x + 1250 / world) * scale);
    assert.ok(c.top + c.rows >= (nw.y + 1250 / world) * scale);
  }
});

test('heights use the same diagonal as the two rendered triangles and clamp at the edges', () => {
  const grid = mesh(10, 10, 1, 1, (x, y) => x * y);
  assert.deepEqual([...grid.indices], [0, 2, 1, 1, 2, 3]);
  assert.equal(grid.elevation(5, 5), 0);
  assert.equal(grid.elevation(2, 3), 0);
  assert.equal(grid.elevation(7.5, 7.5), 50);
  assert.equal(grid.elevation(-3, 10), 0);
  assert.equal(grid.elevation(10, 12), 100);
});

test('the rider stays anchored during orbit and zoom and perspective narrows the far field', () => {
  const flat = mesh(1000, 1000, 4, 4, () => 10);
  const north = camera(flat, center, 0, 1, focus, viewport);
  const east = camera(flat, center, Math.PI / 2, 2, focus, viewport);
  assert.deepEqual(north.project(center), focus);
  assert.deepEqual(east.project(center), focus);
  assert.ok(north.project({ x: 520, y: 300 }).x < north.project({ x: 520, y: 450 }).x);
  assert.ok(north.project({ x: 520, y: 500 }).x > focus.x);
  assert.ok(east.project({ x: 520, y: 500 }).y < focus.y);
  assert.ok(east.project({ x: 500, y: 520 }).x > north.project({ x: 520, y: 500 }).x);
});

test('a ridge masks a distant marker while the camera clears slopes on either side', () => {
  const ridge = mesh(1000, 1000, 100, 100, (_, y) => Math.max(0, 90 - Math.abs(y - 600)));
  const north = camera(ridge, center, 0, 1, focus, viewport);
  const south = camera(ridge, center, Math.PI, 1, focus, viewport);
  assert.ok(north.cos > south.cos);
  assert.equal(north.obscured(center), false);
  assert.equal(south.obscured({ x: 500, y: 710 }), true);
  assert.ok(south.project({ x: 500, y: 600 }).y < south.project({ x: 500, y: 710 }).y);
});

test('a sparse route follows the mesh between fixes and retains distance-based progress', () => {
  const ridge = mesh(1000, 1000, 100, 10, (x) => Math.max(0, 50 - Math.abs(x - 500)));
  const path = ribbon(
    ridge,
    [
      { x: 400, y: 50 },
      { x: 600, y: 50 },
    ],
    [
      [0, 0, 0],
      [1, 0, 200],
    ],
  );
  assert.ok(path.length > 8);
  assert.deepEqual([...path.slice(path.length / 2 - 2, path.length / 2 + 2)], [500, 50, 50, 0.5]);
  assert.equal(path.at(-1), 1);
});

test('the flight anticipates ridges and keeps the rider visible through switchbacks', () => {
  const grid = mesh(1000, 1000, 100, 100, (x, y) =>
    Math.max(0, 75 - Math.abs(y - 500) - Math.abs(x - 500) / 4),
  );
  const route = (t) => ({ x: 500 + 50 * Math.sin(4 * Math.PI * t), y: 740 - t * 480 });
  const plan = flight(grid, route);
  let prev = plan(0);
  for (let i = 1; i <= 1000; i++) {
    const next = plan(i / 1000);
    const rider = route(i / 1000);
    const view = camera(grid, rider, next.heading, next.approach, focus, viewport, next.pitch, next.bank);
    assert.deepEqual(view.project(rider), focus);
    assert.ok(next.approach >= 1 && next.approach <= 1.45);
    assert.ok(Math.abs(next.bank) <= 0.053);
    assert.equal(view.obscured(rider), false);
    assert.ok(Math.abs(next.heading - prev.heading) <= 0.056001);
    assert.ok(Math.abs(next.pitch - prev.pitch) <= 0.011001);
    prev = next;
  }
});

test('culling skips terrain behind the camera without losing any on-screen vertices', () => {
  const grid = mesh(1000, 1000, 96, 95, (x, y) => 70 * Math.sin(x / 40) * Math.cos(y / 85));
  assert.equal(grid.patches.at(-1).end, grid.indices.length);
  for (const angle of [0, 0.6, 2.45, Math.PI, 5]) {
    const view = camera(grid, center, angle, 1, focus, viewport, undefined, 0.052);
    const hidden = grid.patches.filter((patch) => !view.visible(patch));
    assert.ok(hidden.length);
    for (const patch of hidden) {
      const points = new Set(grid.indices.subarray(patch.first, patch.end));
      for (const index of points) {
        const x = grid.vertices[5 * index],
          y = grid.vertices[5 * index + 1];
        const p = view.project({ x, y });
        assert.ok(p.x < 0 || p.y < 0 || p.x > viewport.width || p.y > viewport.height);
      }
    }
  }
});

test('Eco preserves geographic coverage with a smaller texture, mesh and frame budget', () => {
  const full = quality(false),
    eco = quality(true);
  assert.ok(eco.mesh ** 2 < full.mesh ** 2 / 6);
  assert.ok(eco.mapPixels < full.mapPixels / 3);
  assert.ok(eco.pixels < full.pixels / 3);
  assert.equal(eco.fps, 30);
  assert.equal(eco.workers, 2);
  assert.equal(eco.tiles, 4);
  for (const z of [1, 4.2, 8, 11, 12, 14, 16]) {
    const nw = { x: 0.50617, y: 0.3251 };
    const world = 512 * 2 ** z;
    const c = coverage(nw, eco.size, eco.size, world, eco.tiles);
    assert.ok(c.cols * c.rows <= 4);
    const scale = 2 ** c.z;
    assert.ok(c.left <= nw.x * scale && c.top <= nw.y * scale);
    assert.ok(c.left + c.cols >= (nw.x + eco.size / world) * scale);
    assert.ok(c.top + c.rows >= (nw.y + eco.size / world) * scale);
  }
});

test('framing opens before a bend and stays level along a straight road', () => {
  const grid = mesh(1000, 1000, 20, 20, () => 0);
  const plan = flight(grid, (t) => ({
    x: 300 + 500 * Math.max(0, t - 0.5),
    y: 700 - 500 * Math.min(0.5, t),
  }));
  assert.equal(plan(0.1).bank, 0);
  assert.ok(plan(0.48).approach < plan(0.1).approach);
  assert.ok(plan(0.48).bank > 0);
  assert.ok(plan(0.9).approach > plan(0.5).approach);
  const flat = camera(grid, center, 0, 1, focus, viewport);
  const banked = camera(grid, center, 0, 1, focus, viewport, undefined, 0.05);
  const ahead = { x: 500, y: 300 };
  assert.ok(banked.project(ahead).x < flat.project(ahead).x);
  assert.deepEqual(banked.project(center), focus);
});

test('a ridge shades the valley behind it, while Eco omits the shadow sweep', () => {
  const elevation = (_, y) => (y === 300 ? 90 : 0);
  const full = mesh(1000, 1000, 20, 20, elevation);
  const eco = mesh(1000, 1000, 20, 20, elevation, true);
  const shadow = (grid, row) => grid.vertices[5 * (21 * row + 10) + 4];
  assert.equal(shadow(full, 5), 0);
  assert.equal(shadow(full, 8), 1);
  assert.equal(shadow(eco, 8), 0);
  assert.equal(full.elevation(500, 400), eco.elevation(500, 400));
});
