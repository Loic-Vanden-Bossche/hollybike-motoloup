// Shared by the Android studio and the back office. Match club_palette.dart.
const valid = (color) => /^#[a-f0-9]{6}$/i.test(color);
const rgb = (color) => color.slice(1).match(/../g).map((v) => parseInt(v, 16));
const hex = (values) => '#' + values.map((v) => Math.round(v).toString(16).padStart(2, '0')).join('');

export function blend(a, b, weight) {
  const end = rgb(b);
  return hex(rgb(a).map((v, i) => v + (end[i] - v) * weight));
}

function luminance(color) {
  const [r, g, b] = rgb(color)
    .map((c) => c / 255)
    .map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

// The API sends this pair for each seed. The studio needs it before saving.
export function tint(seed, day) {
  if (!valid(seed)) return;
  for (let i = 0; i <= 100; i++) {
    const color = blend(seed, day ? '#000000' : '#ffffff', i / 100);
    const l = luminance(color);
    if (day ? l <= 0.14 : l >= 0.32) return color;
  }
}

function pigment(color) {
  const [r, g, b] = rgb(color).map((v) => v / 255);
  const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
  const saturation = d ? d / (1 - Math.abs(max + min - 1)) : 0;
  // Unit RGB hue, with its lowest and highest components at zero and one.
  const hue = [r, g, b].map((v) => d ? (v - min) / d : 0);
  function tone(s, l) {
    const chroma = d ? (1 - Math.abs(2 * l - 1)) * s : 0;
    return hex(hue.map((v) => 255 * (l + (v - 0.5) * chroma)));
  }
  return { color, saturation, tone };
}

export function clubPalette(colors, day) {
  const first = valid(colors?.accent) ? colors.accent : null;
  const second = valid(colors?.action) ? colors.action : null;
  if (!first && !second) return;
  const a = pigment(first || second), b = pigment(second || first);
  const { tone } = a.saturation ? a : b;
  const base = day ? tone(.62, .955) : tone(.56, .112);
  const panel = day ? tone(.64, .993) : tone(.46, .18);
  const deep = day ? tone(.52, .94) : tone(.62, .078);
  const ink = day ? tone(.61, .15) : tone(.85, .96);
  const on = day ? tone(.65, .997) : tone(.70, .075);
  const background = luminance(day ? deep : panel) + .05;
  function readable(seed) {
    for (let i = 0; i < 100; i++) {
      const color = blend(seed, ink, i / 100);
      const light = luminance(color) + .05;
      if ((day ? background / light : light / background) >= 4.55) return color;
    }
    return ink;
  }
  function vivid({ color, saturation: s, tone }, button) {
    if (!s || s >= .24) return color;
    const target = tone(button ? .78 : .94, day ? (button ? .41 : .35) : (button ? .77 : .69));
    return blend(color, target, Math.min(1, (.24 - s) / .08));
  }
  const muted = readable(day ? tone(.34, .35) : tone(.4, .78));
  const accent = readable(vivid(a, false)), action = readable(vivid(b, true));
  return { base, panel, deep, ink, muted, accent, action, on };
}

// Texture derives its brightness from the original drawing, and all its
// pigments from the action, exactly as with Flutter's clubDuotone.
export function finishMatrix(action, day, chrome) {
  const low = rgb(blend(action, '#000000', chrome ? .76 : day ? .26 : .48));
  const high = rgb(blend(action, '#ffffff', chrome ? .36 : day ? .32 : .40));
  return [
    ...low.flatMap((v, i) => {
      const range = (high[i] - v) / 255;
      return [.2126 * range, .7152 * range, .0722 * range, 0, v / 255];
    }),
    0, 0, 0, 1, 0,
  ].join(' ');
}
