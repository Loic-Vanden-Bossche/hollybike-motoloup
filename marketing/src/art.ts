import {
  type SKRSContext2D as C,
  type Canvas,
  GlobalFonts,
  type Image,
  loadImage,
  createCanvas,
} from '@napi-rs/canvas'
import sharp from 'sharp'
import b from '../assets/brand.json'
import { check, source } from './common'
import { W, H, credit, panels } from './campaign'

export const night = b.dark
export type Picture = Canvas | Image
export const canvas = (w: number, h: number) => createCanvas(w, h)
export const rad = (a: number) => (a * Math.PI) / 180
export const smooth = (x: number) => {
  const a = Math.min(1, Math.max(0, x))
  return a * a * (3 - 2 * a)
}
export const mix = (a: number, b: number, t: number) => a + (b - a) * t
export async function artwork() {
  check(GlobalFonts.registerFromPath(b.font, 'Virage'), 'Police Inter manquante')
  const crop = async (file: string) => loadImage(await sharp(file).trim({ threshold: 1 }).png().toBuffer())
  return {
    logo: await crop(b.logo),
    name: await crop(b.wordmark),
    landscape: await loadImage('marketing/assets/landscape.png'),
  }
}
export type Art = Awaited<ReturnType<typeof artwork>>
export const screen = (id: string) => loadImage(source + '/' + id + '.png')
export function brand(c: C, art: Art, x: number, y: number, h: number, mark = true) {
  if (mark) c.drawImage(art.logo, x, y, h, h)
  const height = h * 0.52
  c.drawImage(
    art.name,
    x + (mark ? h * 1.22 : 0),
    y + (h - height) / 2,
    (height * art.name.width) / art.name.height,
    height,
  )
}
export function line(
  c: C,
  text: string,
  x: number,
  y: number,
  size: number,
  color: string,
  max: number,
  center = true,
  weight = 800,
) {
  c.save()
  c.font = weight + ' ' + size + 'px Virage'
  c.letterSpacing = -size * (weight === 800 ? 0.047 : 0.018) + 'px'
  c.fillStyle = color
  const metrics = c.measureText(text)
  check(metrics.width <= max + 1, 'Débordement : ' + text + ' (' + metrics.width + ' > ' + max + ')')
  c.fillText(text, x - (center ? metrics.width / 2 : 0), y)
  c.restore()
  return metrics.width
}
export function heading(
  c: C,
  lines: string[],
  x: number,
  y: number,
  size: number,
  space: number,
  center = true,
  accent = night.accent,
) {
  for (let i = 0; i < 2; i++)
    line(c, lines[i], x, y + i * size * 1.02, size, i ? accent : night.ink, space, center)
}
export function dot(c: C, x: number, y: number, r: number, color: string) {
  c.fillStyle = color
  c.beginPath()
  c.arc(x, y, r, 0, Math.PI * 2)
  c.fill()
}
export function ramp(c: C, x: number, y: number, u: number, v: number, colors: string[]) {
  const g = c.createLinearGradient(x, y, u, v)
  colors.forEach((s, i) => g.addColorStop(i / (colors.length - 1), s))
  return g
}
function poly(c: C, color: string, points: number[]) {
  c.beginPath()
  c.moveTo(points[0], points[1])
  for (let i = 2; i < points.length; i += 2) c.lineTo(points[i], points[i + 1])
  c.closePath()
  c.fillStyle = color
  c.fill()
}
function pine(c: C, x: number, y: number, h: number, color: string) {
  for (let i = 0; i < 3; i++) {
    const w = h * (0.12 + i * 0.045),
      base = y - h * (0.42 - 0.22 * i)
    poly(c, color, [x - w, base, x, base - 0.58 * h, x + w, base])
  }
}
// A single continuous alpine skyline. All geometry is decorative, never GPS.
export function valley(c: C, width: number, seed = 132) {
  let state = seed
  const random = () => {
    state = (1664525 * state + 1013904223) >>> 0
    return state / 4294967296
  }
  c.fillStyle = ramp(c, 0, 0, 0, H * 0.8, [night.base, '#092633', '#1a4c65', '#316478', '#afcfe0'])
  c.fillRect(0, 0, width, H)
  for (const [x, y, r] of [
    [W * 2, 1110, 1840],
    [W * 4.4, 1470, 1800],
    [W * 7.7, 1170, 2380],
  ]) {
    const glow = c.createRadialGradient(x, y, 0, x, y, r)
    ;['#ffbc81', '#ffbc81aa', '#74537066', '#74537000'].forEach((a, i) => glow.addColorStop(i / 3, a))
    c.fillStyle = glow
    c.fillRect(x - r, y - r, 2 * r, 2 * r)
  }
  c.fillStyle = ramp(c, 0, 0, 0, 850, ['#0a151cfa', '#0a151caa', '#0a151c00'])
  c.fillRect(0, 0, width, 850)
  for (let i = 0; i < width * 0.031; i++) {
    const x = random() * width,
      y = random() * 1100
    if (y > 460 || x % W < 89 || x % W > W - 89) dot(c, x, y, 1 + random() * 3, '#ecf7f69a')
  }
  // Parallel hairpins from the RideBackdrop family.
  c.save()
  c.lineWidth = 2
  c.strokeStyle = '#55e1c32b'
  for (let j = 0; j < 19; j++) {
    c.beginPath()
    c.moveTo(-1450, 820)
    for (let i = -1; i < width / W; i++) {
      const x = i * W + j * 30
      c.bezierCurveTo(x + 400, 850 - j * 18, x + 324, 112 - j * 6, x + 938, 670 - j * 11)
      c.bezierCurveTo(x + 1250, 950 - j * 12, x + 1210, 820 - j * 18, x + W, 820 - j * 18)
    }
    c.stroke()
  }
  c.restore()
  for (const [x, y, r, moon] of [
    [1303, 694, 83, 1],
    [2880, 1010, 182, 0],
    [5710, 920, 91, 0],
    [10148, 765, 135, 0],
  ]) {
    const sun = moon ? '#edfcff' : '#ffefb9'
    for (const [size, alpha] of [
      [1.63, '14'],
      [1.28, '28'],
      [1, 'ff'],
    ] as const)
      dot(c, x, y, r * size, sun + alpha)
    if (moon) dot(c, x + r * 0.39, y - r * 0.27, r * 0.87, '#1a4c65')
  }
  for (let j = 0; j < 3; j++) {
    for (let x = -1300; x < width; ) {
      const size = 540 + random() * 725,
        top = 885 + j * 221 + random() * 347,
        peak = x + size * (0.35 + random() * 0.32)
      const bottom = top + size * 0.58
      const color = ['#316478', '#1c4656', '#0b3241'][j]
      poly(c, color, [
        x - size * 0.22,
        bottom,
        peak,
        top,
        peak + size * 0.19,
        top + size * 0.145,
        peak + size * 0.26,
        top + size * 0.12,
        x + size * 1.38,
        bottom,
        x + size * 1.4,
        H,
        x - size * 0.24,
        H,
      ])
      poly(c, ['#3f8494', '#245567', '#123c46'][j], [
        peak,
        top,
        peak + size * 0.19,
        top + size * 0.145,
        peak + size * 0.26,
        top + size * 0.12,
        peak + size * 0.55,
        top + size * 0.34,
        peak + size * 0.21,
        top + size * 0.24,
        peak + size * 0.15,
        top + size * 0.26,
      ])
      if (j === 0) {
        const d = size * 0.12
        poly(c, '#afcfe0', [
          peak - d * 1.35,
          top + d,
          peak,
          top,
          peak + d * 1.42,
          top + 1.08 * d,
          peak + 0.51 * d,
          top + 0.61 * d,
          peak + 0.65 * d,
          top + 0.85 * d,
          peak - 0.1 * d,
          top + 0.42 * d,
          peak - 0.43 * d,
          top + 0.75 * d,
          peak - 0.42 * d,
          top + 0.58 * d,
        ])
      }
      x += size * 0.78
    }
  }
  for (const [j, color] of ['#104650', '#092633', '#071823'].entries()) {
    const slope = (x: number) => 1700 + j * 222 + 120 * Math.sin(x / 328 + j) + 159 * Math.cos(x / 885 + j)
    const points = [-100, H]
    for (let x = -100; x < width + 200; x += 28) {
      const y = slope(x)
      points.push(x, y)
      pine(c, x, y + 14, (0.38 + random() ** 2) * [174, 278, 384][j], color)
    }
    poly(c, color, [...points, width + 200, H])
  }
  c.fillStyle = ramp(c, 0, 2100, 0, H, ['#07182300', night.base])
  c.fillRect(0, 2100, width, 460)
}
// The route and its copper waypoints traverse several joins.
export function trail(c: C, width: number, progress = 1) {
  c.save()
  c.lineCap = 'round'
  c.lineJoin = 'round'
  c.beginPath()
  c.moveTo(-80, 2240)
  const markers = []
  for (let i = 1; i <= width / W; i++) {
    const x = i * W,
      y = [1910, 2050, 1580, 1880, 1530, 2140, 1900, 1660][(i - 1) % 8]
    c.bezierCurveTo(x - 510, 2190, x + 240, y - 400, x - 112, y - 135)
    c.bezierCurveTo(x - 332, y + 35, x - 116, y - 48, x, y)
    c.bezierCurveTo(x + 402, y + 166, x + 80, 2190, x + 590, 2190)
    markers.push([x + (i % 2 ? 70 : -112), y + (i % 2 ? 32 : -135)])
  }
  if (progress < 1) c.setLineDash([width * 2.35 * progress, width * 3])
  for (const [color, size] of [
    ['#061117b3', 35],
    ['#183c3b', 25],
    [night.accent, 11],
  ] as const) {
    c.strokeStyle = color
    c.lineWidth = size
    c.stroke()
  }
  for (const [x, y] of markers) {
    if (x > width * progress) continue
    dot(c, x, y, 62, '#ff945626')
    dot(c, x, y, 37, night.base)
    dot(c, x, y, 27, night.copper)
  }
  c.restore()
}

function round(c: C, w: number, h: number, r: number) {
  c.beginPath()
  c.roundRect(-w / 2, -h / 2, w, h, r)
  c.closePath()
}
// Orthographic projection of a rounded extrusion. The front UV rectangle
// and the whole glass share the exact same transform, with no screen glare.
export function device(
  c: C,
  image: Picture,
  x: number,
  y: number,
  width: number,
  yaw = 0,
  roll = 0,
  shadow = true,
) {
  const turn = rad(yaw),
    sx = Math.cos(turn),
    depth = 96 * Math.sin(turn)
  c.save()
  c.translate(x, y)
  c.rotate(rad(roll))
  c.scale(width / 1080, width / 1080)
  c.scale(sx, 1)
  if (shadow) {
    c.save()
    c.shadowBlur = (54 * width) / 1080
    c.shadowOffsetX = depth * 0.45
    c.shadowOffsetY = 42
    c.shadowColor = '#060f1599'
    c.fillStyle = night.surface
    round(c, 1140, 2220, 112)
    c.fill()
    c.restore()
  }
  const metal = ramp(c, 0, -1118, 0, 1118, [
    '#496572',
    '#c8dedd',
    '#48616a',
    '#132e36',
    '#9db4b7',
    '#364f58',
    '#060f15',
    '#9db4b7',
    '#364f58',
  ])
  c.fillStyle = metal
  for (let j = Math.ceil(Math.abs(depth)); j > 0; j--) {
    c.save()
    c.translate(j * Math.sign(depth), 0)
    round(c, 1135, 2215, 109)
    c.fill()
    c.restore()
  }
  for (const [side, top, length] of [
    [1, -370, 175],
    [-1, -590, 260],
    [-1, -282, 118],
  ]) {
    c.fillStyle = metal
    c.beginPath()
    c.roundRect(side * 566 + (side < 0 ? -15 : 0) + depth * 0.52, top, 16, length, 7)
    c.fill()
  }
  round(c, 1138, 2218, 110)
  c.fillStyle = ramp(c, -550, -1060, 550, 1060, [
    night.muted,
    night.line,
    night.surface,
    night.line,
    night.ink,
    night.line,
  ])
  c.fill()
  c.strokeStyle = '#c8deddaf'
  c.lineWidth = 2.2
  c.stroke()
  round(c, 1124, 2204, 104)
  c.fillStyle = night.surface
  c.fill()
  round(c, 1082, 2162, 84)
  c.strokeStyle = '#49657294'
  c.lineWidth = 2
  c.stroke()
  round(c, 1080, 2160, 83)
  c.clip()
  c.imageSmoothingEnabled = true
  c.imageSmoothingQuality = 'high'
  c.drawImage(image, -540, -1080, 1080, 2160)
  c.restore()
}
export const sizes = [151, 163, 165, 155, 151, 154, 144, 141]
export function bridge(c: C, map: Picture) {
  // Only decorative terrain crosses the gutter. The same view remains intact on 07.
  c.save()
  c.translate(W * 6, 1510)
  c.rotate(rad(-12))
  dot(c, 0, 0, 654, night.base)
  dot(c, 0, 0, 638, night.line)
  dot(c, 0, 0, 632, night.card)
  dot(c, 0, 0, 610, night.base)
  c.clip()
  c.drawImage(map, 4, 704, 480, 480, -610, -610, 1220, 1220)
  c.restore()
}
export function poster(c: C, i: number, art: Art, image: Picture) {
  const p = panels[i]
  c.save()
  c.translate(p.left, 0)
  if (i === 0) brand(c, art, 551, 53, 96)
  const size = sizes[i]
  if (i === 4) {
    const fade = c.createRadialGradient(W / 2, 2240, 415, W / 2, 2240, 735)
    fade.addColorStop(0, night.base)
    fade.addColorStop(1, '#0a151c00')
    c.fillStyle = fade
    c.fillRect(0, 1700, W, H - 1700)
  }
  heading(
    c,
    p.lines,
    W / 2,
    i === 0 ? 304 : i === 4 ? 2180 : 238,
    size,
    W - 146,
    true,
    [3, 4].includes(i) ? '#ffab6b' : night.accent,
  )
  device(c, image, p.x, p.top + p.width, p.width, p.yaw, p.roll)
  if (p.atlas) line(c, credit, W / 2, 2512, 30, night.muted, 900, true, 600)
  c.restore()
}
export function feature(art: Art) {
  const result = canvas(2048, 1000),
    c = result.getContext('2d')
  c.scale(2, 2)
  c.drawImage(art.landscape, -85, 0, 1200, 500)
  c.fillStyle = ramp(c, 0, 0, 540, 0, [night.base, '#0a151ce6', '#0a151c99', '#0a151c00'])
  c.fillRect(0, 0, 540, 500)
  brand(c, art, 128, 185, 118, false)
  return result
}
