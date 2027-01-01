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
  const hue = a.saturation ? a : b;
  // Equal HSL lightness makes greens glow and violets recede. Keep each
  // hue, but place each surface at a consistent perceived brightness.
  // Very small RGB differences in near-grey seeds must stay subtle.
  const strength = Math.min(1, hue.saturation / .06);
  const tone = (s, l) => hue.tone(s * strength, l);
  function toneAt(saturation, target) {
    let low = 0, high = 1;
    for (let i = 0; i < 10; i++) {
      const mid = (low + high) / 2;
      if (luminance(tone(saturation, mid)) < target) low = mid;
      else high = mid;
    }
    return tone(saturation, (low + high) / 2);
  }
  const base = day ? toneAt(.46, .89) : toneAt(.42, .0075);
  const panel = day ? tone(.48, .993) : toneAt(.34, .016);
  const deep = day ? toneAt(.38, .84) : toneAt(.48, .0038);
  const ink = day ? tone(.44, .15) : tone(.64, .96);
  const on = day ? tone(.65, .997) : tone(.70, .075);
  const background = luminance(day ? deep : panel) + .05;
  function readable(seed) {
    for (let i = 0; i < 100; i++) {
      const color = blend(seed, ink, i / 100);
      const light = luminance(color) + .05;
      if ((day ? background / light : light / background) < 4.55) continue;
      const wash = luminance(blend(panel, color, .12)) + .05;
      if ((day ? wash / light : light / wash) >= 4.55) return color;
    }
    return ink;
  }
  function vivid({ color, saturation: s, tone }, button) {
    if (!s || s >= .24) return color;
    const target = tone(button ? .78 : .94, day ? (button ? .41 : .35) : (button ? .77 : .69));
    return blend(color, target, Math.min(1, s / .06, (.24 - s) / .08));
  }
  const muted = day ? toneAt(.27, .09) : toneAt(.31, .51);
  const accent = readable(vivid(a, false)), action = readable(vivid(b, true));
  return { base, panel, deep, ink, muted, accent, action, on };
}

// Texture derives its brightness from the original drawing, and all its
// pigments from the action, exactly as with Flutter's clubDuotone.
export function finishMatrix(action, day, chrome, on) {
  function readableEdge(edge) {
    if (!on) return edge;
    const ink = luminance(on) + .05;
    const readable = (color) => {
      const fill = luminance(color) + .05;
      return (day ? ink / fill : fill / ink) >= 4.65;
    };
    if (readable(edge)) return edge;
    let low = 0, high = 1;
    for (let i = 0; i < 8; i++) {
      const t = (low + high) / 2;
      if (readable(blend(edge, action, t))) high = t;
      else low = t;
    }
    return blend(edge, action, high);
  }
  const shadow = blend(action, '#000000', chrome ? .76 : day ? (on ? .60 : .26) : .48);
  const highlight = blend(action, '#ffffff', chrome ? .36 : day ? .32 : .40);
  const low = rgb(day ? shadow : readableEdge(shadow));
  const high = rgb(day ? readableEdge(highlight) : highlight);
  return [
    ...low.flatMap((v, i) => {
      const range = (high[i] - v) / 255;
      return [.2126 * range, .7152 * range, .0722 * range, 0, v / 255];
    }),
    0, 0, 0, 1, 0,
  ].join(' ');
}
