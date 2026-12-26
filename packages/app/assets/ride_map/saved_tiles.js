'use strict';
// No HTTP fallback. Only the local, authenticated pack can resolve these keys.
let hasLand = false;
const decode = value => Uint8Array.from(atob(value), c => c.charCodeAt(0)).buffer;
function packKey(url) {
  const tile = /^holly:\/\/tiles\/([vr]-\d+-\d+-\d+)$/.exec(url);
  if (tile) return tile[1];
  const glyph = /^holly:\/\/fonts\/Noto Sans (Regular|Bold)\/(\d+)-\d+\.pbf$/.exec(decodeURIComponent(url));
  if (glyph) return 'f-' + (glyph[1] === 'Bold' ? 'b' : 'r') + '-' + glyph[2];
  return null;
}
maplibregl.addProtocol('holly', async ({url}) => {
  const key = packKey(url);
  const bytes = key && await window.flutter_inappwebview.callHandler('offlineTile', key);
  if (!bytes) {
    if (key?.startsWith('r-')) throw new Error('Relief hors zone');
    return {data: new ArrayBuffer(0)};
  }
  if (key.startsWith('v-')) hasLand = true;
  return {data:decode(bytes)};
});

function savedStyle(style, vector, terrain) {
  style.glyphs = 'holly://fonts/{fontstack}/{range}.pbf';
  style.sources.land = {type: 'vector', tiles: ['holly://tiles/v-{z}-{x}-{y}'], minzoom: 7, maxzoom: vector};
  if (terrain >= 7) {
    Object.assign(style.sources.shading, {tiles: ['holly://tiles/r-{z}-{x}-{y}'], minzoom: 7, maxzoom: terrain});
  } else {
    style.layers = style.layers.filter(layer => layer.source !== 'shading');
    delete style.sources.shading;
  }
}
