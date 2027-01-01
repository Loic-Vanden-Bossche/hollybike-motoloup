const test = require('node:test');
const assert = require('node:assert/strict');
const { normalize, tint, colorsFor, changedImages, changes, material } = require('../assets/ride_map/club_brand.js');
const { blend, clubPalette, finishMatrix } = require('../assets/ride_map/club_palette.js');
const { styles } = require('../assets/ride_map/club_effects.js');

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

test('existing clubs keep the original HollyBike rendering and can save on older servers', () => {
  for (const effect of [undefined, null, '', 'not-a-style', 'toString', '__proto__']) {
    const original = normalize({ effect, revision: 3 });
    assert.equal(original.effect, 'none');
    assert.equal(original.effectIntensity, 100);
    assert.equal(material(original, true), null);
    const payload = changes(original, { ...original, tagline: 'Sortons ensemble' });
    assert.equal(Object.hasOwn(payload, 'effect'), false);
    assert.equal(Object.hasOwn(payload, 'effectIntensity'), false);
    assert.equal(payload.tagline, 'Sortons ensemble');
    assert.equal(payload.revision, 3);
  }
});

test('eight independent finishes preserve the selected colors, names and images', () => {
  assert.deepEqual(Object.keys(styles), [
    'virage', 'grenat', 'glacier', 'dune', 'lilas', 'foret', 'rallye', 'chrome',
  ]);
  const original = normalize({
    revision: 7,
    accent: '#481a35',
    action: '#284396',
    clubLabel: 'La Tanière',
    images: { logo: 'existing' },
  });
  for (const [effect, preset] of Object.entries(styles)) {
    const draft = normalize({ ...original, effect, effectIntensity: 65 });
    const payload = changes(original, draft);
    assert.deepEqual(payload, { ...original, effect, effectIntensity: 65, images: {} });
    for (const day of [true, false]) {
      const { action } = colorsFor(original, day);
      assert.deepEqual(material(draft, day), { effect, intensity: 65, action, day, custom: true });
      const sample = { ...draft, action: preset.action };
      assert.equal(material(sample, day).action, colorsFor(sample, day).action);
    }
  }
});

test('zero, clear and reset are distinct from an absent intensity', () => {
  const current = normalize({ effect: 'chrome', effectIntensity: 85, revision: 8 });
  const paused = normalize({ ...current, effectIntensity: 0 });
  assert.equal(material(paused, false), null);
  assert.equal(changes(current, paused).effectIntensity, 0);
  assert.equal(changes(current, paused).effect, 'chrome');
  const clear = changes(paused, { ...paused, effect: 'none' });
  assert.equal(clear.effect, 'none');
  assert.equal(clear.effectIntensity, 0);
  const reset = changes(current, normalize({ revision: current.revision }));
  assert.equal(reset.effect, 'none');
  assert.equal(reset.effectIntensity, 100);
  for (const effectIntensity of [null, 100.1, 13.5, '20', -1]) {
    assert.equal(normalize({ ...current, effectIntensity }).effectIntensity, 100);
  }
});

const luminance = (hex) =>
  hex
    .slice(1)
    .match(/../g)
    .reduce((sum, pair, i) => {
      const n = parseInt(pair, 16) / 255;
      const linear = n <= 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4;
      return sum + linear * [0.2126, 0.7152, 0.0722][i];
    }, 0.05);

test('all studio palettes keep labels readable on cards, washes and both ends of a finish', () => {
  for (const day of [true, false]) {
    for (const [name, style] of Object.entries(styles)) {
      const colors = clubPalette({ accent: tint(style.accent, day), action: tint(style.action, day) }, day);
      if (name === 'virage') {
        assert.equal(colors, undefined);
        continue;
      }
      const { base, panel, accent, action, on, muted } = colors;
      const check = (a, b) => {
        const ratio = luminance(a) / luminance(b);
        assert.ok(Math.max(ratio, 1 / ratio) >= 4.5, name + ' ' + a + ' / ' + b);
      };
      check(muted, panel);
      for (const fill of [accent, action]) {
        check(fill, base);
        check(fill, blend(panel, fill, .12));
        check(on, fill);
      }
      for (const chrome of [true, false]) {
        const matrix = finishMatrix(action, day, chrome, on).split(' ').map(Number);
        // Apply the SVG matrix to black and white, the endpoints of the texture.
        for (const pixel of [0, 1]) {
          const fill = [0, 5, 10].map((i) => {
            const range = matrix[i] + matrix[i + 1] + matrix[i + 2];
            return Math.round(255 * (matrix[i + 4] + pixel * range)).toString(16).padStart(2, '0');
          });
          check(on, '#' + fill.join(''));
        }
      }
    }
  }
});

test('theme previews preserve compatible colors and adapt extremes', () => {
  assert.equal(tint('#00695f', true), '#00695f');
  assert.equal(tint('#ff9456', false), '#ff9456');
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

test('old styles use HollyBike colors or adapt custom colors for both modes', () => {
  for (const style of ['roadbook', 'modern']) {
    assert.equal(normalize({ style }).style, '');
    for (const day of [true, false]) {
      assert.deepEqual(colorsFor({ style }, day), colorsFor({}, day));
    }
    const grenat = normalize({ style, accent: '#8d4558', action: '#aa6046' });
    assert.deepEqual(colorsFor(grenat, true), { accent: '#8d4558', action: '#99563f' });
    assert.deepEqual(colorsFor(grenat, false), { accent: '#bb8f9b', action: '#c38e7c' });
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
  assert.equal(edited.style, '');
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

test('Chrome lifts the chosen blue in both modes and never supplies a fallback orange', () => {
  assert.deepEqual(colorsFor(styles.chrome, true), { accent: '#285386', action: '#175aba' });
  assert.deepEqual(colorsFor(styles.chrome, false), { accent: '#66a9fa', action: '#97baf2' });
  for (const day of [true, false]) {
    const single = colorsFor({ accent: '#7c35a1' }, day);
    assert.deepEqual(colorsFor({ action: '#7c35a1' }, day), single);
    assert.equal(single.accent, single.action);
  }
});
