const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');
require('../assets/ride_map/maplibre-gl.js');
const { Style, getWorkerUrl } = globalThis.maplibregl;

test('The shared map worker is bundled locally and ready for offline use', async () => {
  const url = getWorkerUrl();
  assert.match(url, /^blob:/);
  const response = await fetch(url);
  assert.equal(response.headers.get('content-type'), 'text/javascript');
  assert.match(await response.text(), /self\.worker=/);
});

const context = vm.createContext({});
for (const name of ['cartography', 'guide']) {
  vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/' + name + '.js'), 'utf8'), context);
}
const layer = (style, id) => style.layers.find(l => l.id === id);
const points = [[5.912, 45.57], [5.933, 45.58]];

function validate(style) {
  // Use the packaged renderer's own style validator. Intercept the first
  // source after validation and before it needs a worker, WebGL or network.
  const stop = new Error('Validated');
  const errors = [];
  const target = {
    setGlobalState() {},
    fire(event) { errors.push(event.error.message); },
    addSource() { throw stop; },
  };
  try {
    Style.prototype._load.call(target, style, {validate: true});
  } catch (error) {
    if (error === stop) return;
    throw error;
  }
  assert.fail(errors.join('\n') || 'No sources loaded');
}

test('Day and night support in-place theme changes and use the offline font packs', () => {
  const day = context.rideStyle(true, points);
  const night = context.rideStyle(false, points);
  for (const style of [day, night]) {
    validate(style);
    for (const l of style.layers) {
      if (l.source) assert.ok(style.sources[l.source]);
      if (l.type === 'symbol' && l.source === 'land') {
        assert.match(l.layout['text-font'].join(','), /^Noto Sans (Regular|Bold)$/);
      }
    }
    assert.ok(layer(style, 'villages').minzoom <= 10);
    assert.ok(layer(style, 'road-refs').minzoom < layer(style, 'street-labels').minzoom);
    assert.equal(layer(style, 'road-refs').layout['text-rotation-alignment'], 'viewport');
    assert.ok(layer(style, 'cities').layout['text-variable-anchor-offset'].length >= 4);
  }
  const stable = s => s.layers.map(l => [l.id, l.type, l.layout, Object.keys(l.paint || {})]);
  assert.deepEqual(stable(day), stable(night));
});

test('Extrusions keep original sources, route ordering and the flat map intact', () => {
  for (const day of [true, false]) {
    const flat = context.rideStyle(day, points);
    const relief = context.rideBuildings(flat, day);
    validate(relief);
    assert.equal(relief.sources, flat.sources);
    assert.equal(layer(flat, 'blocks').type, 'fill');
    const buildings = layer(relief, 'blocks');
    assert.equal(buildings.type, 'fill-extrusion');
    assert.ok(buildings.minzoom >= 14);
    assert.match(JSON.stringify(buildings.filter), /hide_3d/);
    assert.match(JSON.stringify(buildings.paint['fill-extrusion-height']), /render_height/);
    assert.match(JSON.stringify(buildings.paint['fill-extrusion-base']), /render_min_height/);
    assert.ok(relief.layers.indexOf(buildings) < relief.layers.indexOf(layer(relief, 'path')));
    assert.equal(relief.light.anchor, 'map');
  }
});

test('Guidance keeps usable flat footprints in eco, reduced motion and unavailable storage', () => {
  for (const [eco, reduced, expected] of [
    [false, false, 'fill-extrusion'], [true, false, 'fill'], [false, true, 'fill'], [null, false, 'fill'],
  ]) {
    context.localStorage = {getItem(key) {
      assert.equal(key, 'hollybike.ride.eco');
      if (eco === null) throw new Error('Storage unavailable');
      return eco ? '1' : null;
    }};
    const style = context.guideStyle(true, reduced);
    validate(style);
    assert.equal(layer(style, 'blocks').type, expected);
    assert.equal(style.sources.route.lineMetrics, true);
    assert.equal(style.layers.at(-1).id, 'path');
  }
});

test('Resolved club colors own all layers, including terrain, and can be cleared', () => {
  const values = new Map();
  const root = {
    classList: {toggle() {}},
    style: {
      setProperty: (key, value) => values.set(key, value),
      removeProperty: key => values.delete(key),
    },
  };
  const initial = context.rideStyle(false, points);
  try {
    for (const light of [false, true]) {
      const club = {
        accent: light ? '#67144f' : '#f762cf',
        action: light ? '#692776' : '#dbacff',
        base: light ? '#ffebf5' : '#1f0315',
        surface: light ? '#fffbfc' : '#310929',
        ink: light ? '#21081c' : '#ffeaf1',
        muted: light ? '#64385e' : '#ddadcc',
        accentInk: light ? '#fffbfc' : '#120620',
        actionInk: light ? '#fffbfc' : '#120620',
      };
      context.setRideClub(club, root, light);
      const style = context.guideStyle(light, false, null, false);
      validate(style);
      assert.equal(layer(style, 'base').paint['background-color'], club.base);
      assert.equal(layer(style, 'path').paint['line-color'], club.accent);
      assert.equal(layer(style, 'outline').paint['line-color'], club.base);
      assert.equal(layer(style, 'resume').paint['line-color'], club.accent);
      assert.equal(values.get('--action'), club.action);
      assert.equal(values.get('--mint'), club.accent);
      assert.equal(values.get('--text'), club.ink);
      assert.doesNotMatch(JSON.stringify(style.layers), /#(ffbd7c|e49460|006052|53edcb|465d6e|c1d5df|55e1c3)/i);
      assert.notDeepEqual(layer(initial, 'altitude').paint, layer(style, 'altitude').paint);
    }
  } finally {
    context.setRideClub(null, root, false);
  }
  assert.equal(values.size, 0);
  assert.deepEqual(context.rideStyle(false, points), initial);
});
