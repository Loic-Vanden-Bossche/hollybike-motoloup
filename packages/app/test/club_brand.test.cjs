const test = require('node:test');
const assert = require('node:assert/strict');
const { normalize, tint, changedImages } = require('../assets/ride_map/club_brand.js');

test('only changed image slots cross the bridge, including explicit removals', () => {
  const original = normalize({
    revision: 9,
    images: { logo: 'one', cover: 'trip' },
    day: { action: '#fff' },
  });
  const draft = normalize(original);
  draft.images.darkLogo = 'two';
  delete draft.images.cover;
  assert.deepEqual(changedImages(original.images, draft.images), { darkLogo: 'two', cover: '' });
  assert.equal(original.images.cover, 'trip');
  assert.equal(draft.revision, 9);
  assert.equal(draft.day, undefined);
  assert.deepEqual(changedImages(original.images, normalize({}).images), { logo: '', cover: '' });
});

test('theme previews preserve compatible colors and adapt extremes', () => {
  assert.equal(tint('#00695f', true), '#00695f');
  assert.equal(tint('#ff9456', false), '#ff9456');
  const luminance = (hex) =>
    hex
      .slice(1)
      .match(/../g)
      .reduce((sum, pair, i) => {
        const n = parseInt(pair, 16) / 255;
        const linear = n <= 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4;
        return sum + linear * [0.2126, 0.7152, 0.0722][i];
      }, 0.05);
  for (const seed of ['#000000', '#ffffff', '#00ff00', '#ee1c1c', '#00a1ff', '#bb6622']) {
    assert.ok(luminance('#eff5f4') / luminance(tint(seed, true)) >= 4.5);
    assert.ok(luminance(tint(seed, false)) / luminance('#13252e') >= 4.5);
  }
});
