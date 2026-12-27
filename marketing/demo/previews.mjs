// Read {slug:{city,end_city,coords:[[lon,lat,alt],...],km}} on stdin.
// node marketing/demo/previews.mjs <existing-directory> < routes.json
import { createCanvas, GlobalFonts } from '@napi-rs/canvas'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = resolve(import.meta.dirname, '../..')
const tokens = JSON.parse(readFileSync(resolve(root, 'marketing/assets/brand.json'), 'utf8'))
if (!GlobalFonts.registerFromPath(resolve(root, tokens.font), 'Inter')) throw Error('Police Inter manquante')
const W = 1000, H = 600
const clamp = (x, a, b) => Math.max(a, Math.min(b, x))
const radians = d => d * Math.PI / 180

function project(coords) {
  if (coords.length < 2) throw Error('Un tracé exige au moins deux points')
  let left = Infinity, right = -Infinity, top = Infinity, bottom = -Infinity
  const projected = coords.map(([lon, lat]) => {
    if (!Number.isFinite(lon) || !Number.isFinite(lat) || Math.abs(lon) > 180 || Math.abs(lat) > 85.05113)
      throw Error('Point hors du domaine de Mercator')
    const x = radians(lon), y = -Math.asinh(Math.tan(radians(lat)))
    left = Math.min(left, x)
    right = Math.max(right, x)
    top = Math.min(top, y)
    bottom = Math.max(bottom, y)
    return { x, y }
  })
  const scale = Math.min(780 / (right - left), 382 / (bottom - top))
  if (!Number.isFinite(scale)) throw Error('Itinéraire sans longueur')
  return projected.map(p => ({
    x: W/2 + (p.x - (right + left)/2) * scale,
    y: H/2 + (p.y - (top + bottom)/2) * scale,
  }))
}

function disk(c, x, y, radius, fill) {
  c.beginPath()
  c.arc(x, y, radius, 0, Math.PI * 2)
  c.fillStyle = fill
  c.fill()
}

function paper(c, a, phase) {
  c.fillStyle = a.paper
  c.fillRect(0, 0, W, H)
  c.strokeStyle = a.edge
  c.lineWidth = 1
  c.globalAlpha = .13
  c.beginPath()
  for (let x = 20; x < W; x += 48) { c.moveTo(x, 0); c.lineTo(x, H) }
  for (let y = 12; y < H; y += 48) { c.moveTo(0, y); c.lineTo(W, y) }
  c.stroke()
  // Decorative contours only. They are deliberately independent of the GPS altitude.
  for (let i = -10; i < 36; i++) {
    c.globalAlpha = i % 5 ? .17 : .27
    c.lineWidth = i % 5 ? 1.2 : 2
    c.beginPath()
    for (let x = 0; x <= W; x += 5) {
      const y = 24 * i + 55 * Math.cos(x/121 + i/6 + phase)
        + 19 * Math.cos(x/53 - i/4) + 77 * Math.sin(x/194 + phase)
      c.lineTo(x, y)
    }
    c.stroke()
  }
  c.globalAlpha = 1
}

function collision(a, b, pad = 12) {
  return a.x - pad < b.x + b.w && a.x + a.w + pad > b.x &&
    a.y - pad < b.y + b.h && a.y + a.h + pad > b.y
}

function label(c, points, p, title, reserved, color, a) {
  c.font = '700 31px Inter'
  const w = Math.min(436, Math.ceil(c.measureText(title).width) + 65), h = 58
  const candidates = []
  for (const [dx, dy] of [[0,-1],[0,1],[1,0],[-1,0],[-1,-1],[1,-1],[-1,1],[1,1]]) {
    const x = clamp(p.x + dx * (w/2 + 28) - w/2, 20, W-w-20)
    const y = clamp(p.y + dy * (h/2 + 27) - h/2, 20, H-h-20)
    candidates.push({x, y, w, h})
  }
  // The upper and lower margins are always free of the projected line.
  for (const y of [20, H-h-20]) {
    for (const x of [20, W-w-20]) candidates.push({x, y, w, h})
  }
  const score = box => {
    if (reserved.some(other => collision(box, other))) return Infinity
    let cost = Math.hypot(box.x+w/2-p.x, box.y+h/2-p.y)
    for (const q of points) {
      if (q.x >= box.x-13 && q.x <= box.x+w+13 && q.y >= box.y-13 && q.y <= box.y+h+13)
        cost += 75
    }
    return cost
  }
  const best = candidates.map(box => ({box, cost:score(box)})).sort((l,r) => l.cost-r.cost)[0]
  if (!Number.isFinite(best.cost)) throw Error('Étiquette hors du cadre')
  const { x, y } = best.box
  reserved.push(best.box)
  c.strokeStyle = color
  c.lineWidth = 3
  c.beginPath()
  c.moveTo(p.x, p.y)
  c.lineTo(clamp(p.x, x+14, x+w-14), clamp(p.y, y+14, y+h-14))
  c.stroke()
  c.fillStyle = a.paper
  c.strokeStyle = a.edge
  c.lineWidth = 1.5
  c.beginPath()
  c.roundRect(x, y, w, h, 17)
  c.fill()
  c.stroke()
  disk(c, x+25, y+h/2, 8, color)
  c.fillStyle = a.ink
  c.fillText(title, x+45, y+40, w-61)
}

function preview(route, points, theme) {
  const c = createCanvas(W, H).getContext('2d')
  const a = theme.atlas
  paper(c, a, radians(route.coords[0][0]) * 60)
  c.lineJoin = c.lineCap = 'round'
  c.beginPath()
  for (const p of points) c.lineTo(p.x, p.y)
  for (const [width, ink] of [[21, a.shade+'33'],[18, a.paper],[10, a.trail]]) {
    c.lineWidth = width
    c.strokeStyle = ink
    c.stroke()
  }
  const first = points[0], last = points.at(-1)
  const overlap = Math.hypot(last.x-first.x, last.y-first.y) < 44
  const same = route.city === route.end_city
  const start = a.trail, finish = theme.copper
  const boxes = [first, last].map(p => ({x:p.x-16, y:p.y-16, w:32, h:32}))
  boxes.push({x:W-302, y:H-40, w:302, h:40}, {x:0, y:H-45, w:150, h:45})
  label(c, points, first, same && overlap ? 'Boucle · ' + route.city : route.city, boxes, start, a)
  if (!same || !overlap) label(c, points, last, route.end_city, boxes, finish, a)
  for (const p of overlap ? [first] : [first,last]) {
    disk(c, p.x, p.y, 22, a.paper)
    disk(c, p.x, p.y, 18, p === first ? start : finish)
    disk(c, p.x, p.y, 9, overlap ? finish : a.paper)
  }
  c.font = '700 23px Inter'
  c.fillStyle = a.ink
  c.fillText(route.km.toLocaleString('fr-FR', {maximumFractionDigits: 1}) + ' km', 24, H-19, 122)
  c.textAlign = 'right'
  c.font = '500 18px Inter'
  c.fillText('© contributeurs OpenStreetMap', W-23, H-19)
  return c.canvas.toBuffer('image/png')
}

const routes = JSON.parse(readFileSync(0, 'utf8'))
const seen = new Set()
for (const [slug, route] of Object.entries(routes)) {
  if (!/^[a-z0-9][a-z0-9_-]*$/.test(slug) || seen.has(slug) || seen.has(slug+'-light'))
    throw Error('Identifiant de trajet invalide ou dupliqué')
  if (!route.city || !route.end_city || !Number.isFinite(route.km) || route.km <= 0)
    throw Error('Itinéraire sans villes ou distance')
  const points = project(route.coords)
  for (const [key, theme] of [[slug, tokens.dark], [slug+'-light', tokens.light]]) {
    writeFileSync(resolve(process.argv[2], key+'.png'), preview(route, points, theme))
    seen.add(key)
  }
}
