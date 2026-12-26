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
import { W, H, credit, photos, panels } from './campaign'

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
    pass: await loadImage('packages/app/tool/studio/data/galibier.jpg'),
    village: await loadImage('packages/app/tool/studio/data/grave.jpg'),
    meadow: await loadImage('packages/app/tool/studio/data/alpages.jpg'),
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
// Photographs overlap under a single wash and an uninterrupted contour field.
// Crossfades are inside panels, away from the export seams.
export function valley(c: C, width: number, art: Art) {
  c.save()
  c.fillStyle = night.base
  c.fillRect(0, 0, width, H)
  const shots = [art.pass, art.village, art.meadow]
  const span = width / 3,
    overlap = 430
  for (const [i, pic] of shots.entries()) {
    const x = i * span - overlap
    const w = span + overlap * 2
    const h = (w * pic.height) / pic.width
    const y = (H - h) * 0.5
    // Draw the overlap in narrow strips with gradually increasing opacity.
    if (i > 0) {
      for (let j = 0; j < 2 * overlap; j += 2) {
        c.globalAlpha = smooth(j / (2 * overlap))
        c.drawImage(pic, (j / w) * pic.width, 0, (2 / w) * pic.width, pic.height, x + j, y, 2, h)
      }
    }
    c.globalAlpha = 1
    const skip = i === 0 ? 0 : overlap * 2
    c.drawImage(
      pic,
      (skip / w) * pic.width,
      0,
      (1 - skip / w) * pic.width,
      pic.height,
      x + skip,
      y,
      w - skip,
      h,
    )
  }
  c.fillStyle = ramp(c, 0, 0, 0, H, [
    night.base,
    '#0a1e26f0',
    '#0c293586',
    '#0724326a',
    '#0a151c99',
    night.base,
  ])
  c.fillRect(0, 0, width, H)
  c.strokeStyle = '#55e1c322'
  c.lineWidth = 2
  for (let n = 0; n < 12; n++) {
    c.beginPath()
    for (let x = 0; x <= width; x += 8) {
      const y =
        390 + 145 * Math.cos(x / 212) + 115 * Math.sin(x / 363) + n * 18 + 40 * Math.sin(n * 0.18 + x / 125)
      if (!x) c.moveTo(x, y)
      else c.lineTo(x, y)
    }
    c.stroke()
  }
  c.restore()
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
export const sizes = [145, 157, 153, 148, 136, 157, 142, 153]
export function poster(c: C, i: number, art: Art, image: Picture) {
  const p = panels[i]
  c.save()
  c.translate(p.left, 0)
  if (i === 0) brand(c, art, 562, 36, 90)
  const size = sizes[i]
  heading(
    c,
    p.lines,
    W / 2,
    i === 0 ? 257 : 189,
    size,
    W - 146,
    true,
    [3, 4, 7].includes(i) ? '#ffab6b' : night.accent,
  )
  device(c, image, p.x, p.top + p.width, p.width, p.yaw, p.roll)
  line(c, credit, W / 2, 2497, 30, night.muted, 1340, true, 600)
  line(c, photos, W / 2, 2535, 30, night.muted, 1340, true, 600)
  c.restore()
}
export function feature(art: Art) {
  const result = canvas(2048, 1000),
    c = result.getContext('2d')
  c.scale(2, 2)
  c.drawImage(art.pass, 0, -103, 1024, (1024 * art.pass.height) / art.pass.width)
  c.fillStyle = ramp(c, 0, 0, 920, 0, [night.base, '#0a151ce9', '#12304170', '#0a151c00'])
  c.fillRect(0, 0, 920, 500)
  c.fillStyle = ramp(c, 0, 375, 0, 500, ['#0a151c00', '#0a151c94'])
  c.fillRect(0, 375, 1024, 125)
  brand(c, art, 129, 186, 115, false)
  line(c, 'Robbie Shade · CC BY 2.0', 131, 427, 15, night.ink, 380, false, 600)
  return result
}
