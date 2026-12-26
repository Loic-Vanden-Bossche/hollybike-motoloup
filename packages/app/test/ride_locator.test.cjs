const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const { overview, labels, readTiles } = require('../assets/ride_map/locator.js');

const route = [[5.9, 45.5, 0], [5.901, 45.5, 80], [5.901, 45.501, 190]];
const feature = (type, coordinates, properties) => ({ geometry: { type, coordinates }, properties });

test('overview stays north-up, takes the short way around the dateline and bounds long recordings', () => {
  const { project } = overview([[179, 60], [-179, 61]]);
  const a = project([179, 60]), b = project([-179, 61]);
  assert.ok(a[0] < b[0] && a[1] > b[1]);
  assert.ok(Math.abs((b[0] - a[0]) / (a[1] - b[1]) - 1) < .03);
  assert.deepEqual(overview([route[0]]).project(route[0]), [44, 36]);
  const long = Array.from({ length: 95000 }, (_, i) => route[i % 3]);
  const path = overview(long).path;
  assert.ok(path.split('L').length <= 3001);
  assert.ok(!path.includes('NaN'));
});

test('closest place and road use real tile labels, reject crossings, distant streets and exit signs', () => {
  const data = {
    place: [feature('Point', [5.9, 45.52], { name: 'Chambery', 'name:fr': 'Chambéry', class: 'town' })],
    transportation_name: [
      feature('Point', [5.9, 45.5], { subclass: 'junction', ref: '10' }),
      feature('LineString', [[5.9, 45.49], [5.9, 45.51]], { name: 'Rue du Pont' }),
      feature('MultiLineString', [[[5.93, 45.50005], [5.89, 45.50005]]], { ref: 'D 5', name: 'Route du lac' }),
    ],
  };
  const map = {
    getZoom: () => 14,
    querySourceFeatures(source, { sourceLayer }) {
      assert.equal(source, 'land');
      return data[sourceLayer];
    },
  };
  const tiles = readTiles(map);
  assert.deepEqual(labels(tiles, route[0], 90), ['Près de Chambéry', 'D 5 · Route du lac']);
  assert.deepEqual(labels(tiles, route[0], 0), ['Près de Chambéry', 'Rue du Pont']);
  tiles.places.push({kind: 'neighbourhood', title: 'Les Allobroges', point: route[0]});
  assert.deepEqual(labels(tiles, route[0], 0), ['Près de Chambéry', 'Rue du Pont']);
  assert.deepEqual(labels(tiles, [5.9, 45.52], 0), ['Chambéry', '']);
  assert.deepEqual(labels(tiles, [6.9, 45.52], 0), ['', '']);
  assert.equal(readTiles({ ...map, getZoom: () => 8 }).roads.length, 0);
});

test('the replay reuses tile labels between frames, clears pending work and keeps map text out of HTML', () => {
  const tasks = new Set(), listeners = new Set(), cards = new Set();
  const nodes = { g: { setAttribute(key, value) { this[key] = value; } }, b: {}, small: {} };
  const context = vm.createContext({
    performance: { now: () => 0 },
    document: {
      createElement: () => ({
        setAttribute() {},
        querySelector: (key) => nodes[key],
        remove() { cards.delete(this); },
      }),
      getElementById: () => ({ append: (card) => cards.add(card) }),
    },
    setTimeout: (callback) => { tasks.add(callback); return callback; },
    clearTimeout: (callback) => tasks.delete(callback),
  });
  const flush = () => {
    for (const task of tasks) { tasks.delete(task); task(); }
  };
  let queries = 0;
  const map = {
    on: (_, fn) => listeners.add(fn),
    off: (_, fn) => listeners.delete(fn),
    getZoom: () => 15,
    querySourceFeatures: () => ++queries === 1
      ? [feature('Point', route[0], { name: '<img>', class: 'town' })] : [],
  };
  const locator = vm.runInContext(
    fs.readFileSync(require.resolve('../assets/ride_map/locator.js'), 'utf8') + '\nRideLocator.create()', context,
  );
  locator.start(map, route);
  flush();
  assert.equal(nodes.b.textContent, '<img>');
  const loaded = queries;
  for (let i = 0; i < 1000; i++) locator.update(route[1], 90);
  assert.match(nodes.g.transform, /rotate\(90\)/);
  assert.equal(queries, loaded);
  assert.equal(tasks.size, 1);
  const onSource = [...listeners][0];
  for (let i = 0; i < 10; i++) onSource({ sourceId: 'land' });
  assert.equal(tasks.size, 2);
  locator.start(map, route);
  assert.equal(cards.size, 1);
  assert.equal(listeners.size, 1);
  locator.stop();
  assert.equal(tasks.size + listeners.size + cards.size, 0);
  locator.update(route[2], 180);
  assert.equal(tasks.size, 0);
});
