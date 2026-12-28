const test = require('node:test');
const assert = require('node:assert/strict');
const { normalize, tint, colorsFor, changedImages } = require('../assets/ride_map/club_brand.js');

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

test('legacy studios retain the original rendering and discard read-only palette fields', () => {
  const legacy = normalize({ day: { accent: '#000000' }, night: { action: '#ffffff' } });
  assert.equal(legacy.style, '');
  assert.equal(legacy.day, undefined);
  assert.equal(legacy.night, undefined);
  assert.deepEqual(colorsFor(legacy, true), { accent: '#00695f', action: '#b04416' });
  assert.deepEqual(colorsFor(legacy, false), { accent: '#55e1c3', action: '#ff9456' });
  assert.equal(colorsFor({ action: '#ffda1a' }, true).action, '#78660c');
});

test('shared styles preserve button colors and choose a contrasting label in both modes', () => {
  for (const style of ['roadbook', 'modern']) {
    for (const day of [true, false]) {
      assert.deepEqual(colorsFor({ style }, day), {
        accent: day ? '#101112' : '#ffda1a',
        action: '#ffda1a',
        onAction: '#101112',
      });
      for (const [action, label] of [
        ['#FFFFFF', '#101112'],
        ['#232425', '#ffffff'],
        ['#FFDA1A', '#101112'],
        ['#777777', '#000000'],
      ]) {
        assert.deepEqual(colorsFor({ style, action, accent: '#70ddce' }, day), {
          accent: tint('#70ddce', day),
          action,
          onAction: label,
        });
      }
    }
  }
});

test('the compact badge and labels survive editing and can be reset independently of other logos', () => {
  const original = normalize({
    revision: 4,
    style: 'roadbook',
    clubLabel: 'La Tanière',
    membersLabel: 'La Meute',
    meetup: 'Le vendredi à 21 h',
    images: { logo: 'grand', darkLogo: 'nuit', compactLogo: 'petit' },
  });
  const edited = normalize(original);
  assert.equal(edited.style, 'roadbook');
  assert.equal(edited.clubLabel, 'La Tanière');
  assert.equal(edited.membersLabel, 'La Meute');
  assert.equal(edited.meetup, 'Le vendredi à 21 h');
  edited.images.compactLogo = 'symbole';
  assert.deepEqual(changedImages(original.images, edited.images), { compactLogo: 'symbole' });
  delete edited.images.compactLogo;
  assert.deepEqual(changedImages(original.images, edited.images), { compactLogo: '' });
  const reset = normalize({ revision: 4 });
  for (const key of ['style', 'clubLabel', 'membersLabel', 'meetup']) assert.equal(reset[key], '');
});
