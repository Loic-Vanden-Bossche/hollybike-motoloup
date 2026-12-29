const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

function savedTiles() {
  const script = fs.readFileSync(require.resolve('../assets/ride_map/saved_tiles.js'), 'utf8');
  const box = {maplibregl: {addProtocol() {}}};
  vm.runInNewContext(script, box);
  return box;
}

test('Terrarium contours keep real elevation, gaps and ambiguous saddles', () => {
  const {fieldContours} = savedTiles();
  const lines = (values, interval = 100) => fieldContours(Uint8Array.from(
    values.flatMap(h => h == null ? [0,0,0,0] : [128,h,0,255])
  ), 2, 10, 527, 338, interval);
  const contour = lines([24,174,24,174]);
  assert.equal(contour.length, 1);
  const [[west,north],[east,south]] = contour[0];
  assert.equal(west, east);
  assert.ok(north > south && north < 60 && south > 40);
  assert.equal(lines([24,174,24,174], 50).length, 3);
  assert.equal(lines([24,174,24,null]).length, 0);
  assert.equal(lines([24,174,174,24]).length, 0);
  assert.equal(lines([10,10,10,10]).length, 0);
});

test('terrain settings update in place, remove old points and stop reading tiles when hidden', () => {
  const box = savedTiles();
  const {showField} = box;
  const sources = {land: {}}, layers = {routeShade:{}, altitude:{}, stations:{}, startEnd:{}};
  const map = {
    getSource: id => sources[id],
    getLayer: id => layers[id],
    setLayoutProperty(id,k,v) { layers[id][k] = v; },
    addSource(id, spec) {
      assert.ok(!sources[id]);
      sources[id] = {...spec, setData(data) { this.data = data; }};
    },
    addLayer(layer, before) {
      assert.equal(before, 'routeShade');
      layers[layer.id] = layer;
    },
    getZoom: () => 8,
    on(event, handler) { this.handler = handler; },
    off(event, handler) { assert.equal(this.handler, handler); this.handler = null; }
  };
  showField(map, {day:true,z:10,relief:true,marks:true,contours:true,points:[[6,45]],junctions:[[6,46]]});
  assert.equal(layers.altitude.visibility, 'visible');
  assert.equal(layers.junctions.minzoom, 12);
  assert.equal(layers.contours.minzoom, 10);
  assert.equal(sources.landmarks.data.coordinates.length, 1);
  assert.ok(map.handler);
  box.economy = true;
  showField(map, map.__fieldConfig);
  assert.equal(layers.altitude.visibility, 'none');
  assert.equal(map.handler, null);
  box.economy = false;
  showField(map, map.__fieldConfig);
  assert.equal(layers.altitude.visibility, 'visible');
  assert.ok(map.handler);
  showField(map, {day:true,z:10,relief:false,marks:false,contours:false,points:[],junctions:[]});
  assert.equal(map.handler, null);
  assert.equal(layers.altitude.visibility, 'none');
  assert.equal(layers.stations.visibility, 'none');
  assert.equal(sources.landmarks.data.coordinates.length, 0);
  assert.equal(sources.junctions.data.coordinates.length, 0);
});
