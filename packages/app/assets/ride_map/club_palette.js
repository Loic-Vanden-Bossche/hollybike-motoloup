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
  // Keep the club hue in captions, reserving stronger color for selections.
  const muted = day ? toneAt(.10, .09) : toneAt(.11, .51);
  const pair = a.color.toLowerCase() !== b.color.toLowerCase();
  function selectionColor(seed) {
    if (!pair) return seed;
    const { saturation } = pigment(seed);
    const floor = day ? .70 : .67;
    const lift = saturation > 0 && saturation < floor;
    // Keep near-white and near-black selections away from the body text.
    const light = luminance(seed);
    const boost = lift ? Math.min(.124, light * 1.5) : 0;
    const target = day ? Math.max(.078, light, boost) : Math.min(.48, light);
    if (!lift && target === light) return seed;
    return toneAt(lift ? floor : saturation, target);
  }
  const accent = readable(selectionColor(vivid(a, false)));
  function buttonColor(fill) {
    if (!pair) return fill;
    // Fade out the treatment when either RGB distance or luminance
    // separates the roles. Distances use the same 8-bit scale as the picker.
    const channels = rgb(accent);
    const distance = color => Math.hypot(...rgb(color).map((v, i) => v - channels[i]));
    const ratio = (luminance(accent) + .05) / (luminance(fill) + .05);
    const gap = 46;
    const proximity = Math.min(1, 2 - distance(fill) / gap, (1.36 - Math.max(ratio, 1 / ratio)) / .15);
    if (proximity <= 0) return fill;
    // Some custom pairs converge before separating again. A large change
    // to the red channel alone can be barely visible on dark greens.
    const end = day ? '#000000' : '#ffffff';
    for (let t = proximity * (day ? .32 : .22); t < 1; t += .04) {
      const color = blend(fill, end, t);
      if (distance(color) < gap) continue;
      const [r, g, b] = rgb(color).map((v, i) => (v ** 2 - channels[i] ** 2) / 255 ** 2);
      if (.2126 * r * r + .7152 * g * g + .0722 * b * b >= .065 ** 2) return color;
    }
    return end;
  }
  const action = buttonColor(readable(vivid(b, true)));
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
