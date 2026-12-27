// Still artwork for the live club. The app supplies its own text on each cover.
import { createCanvas, GlobalFonts, loadImage } from '@napi-rs/canvas'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'
import sharp from 'sharp'

const dest = process.argv[2]
const data = JSON.parse(readFileSync(0, 'utf8'))
const brand = JSON.parse(readFileSync('marketing/assets/brand.json', 'utf8'))
const media = 'packages/app/tool/studio/data'
if (!GlobalFonts.registerFromPath(brand.font, 'Inter')) throw Error('Police Inter manquante')
sharp.concurrency(1)
const path = name => join(dest, name)
const hash = text => createHash('sha256').update(text).digest().readUInt32LE(0)
const seed = key => {
  let n = hash(key)
  return () => (n = (Math.imul(n, 1664525) + 1013904223) >>> 0) / 4294967296
}

function rect(c, fill, x, y, w, h) {
  c.fillStyle = fill
  c.fillRect(x, y, w, h)
}
function ellipse(c, fill, x, y, rx, ry = rx) {
  c.fillStyle = fill
  c.beginPath()
  c.ellipse(x, y, rx, ry, 0, 0, 2 * Math.PI)
  c.fill()
}
function shape(c, fill, points) {
  c.beginPath()
  for (const [x, y] of points) c.lineTo(x, y)
  c.fillStyle = fill
  c.fill()
}
function gradient(c, y, y2, ...colors) {
  const g = c.createLinearGradient(0, y, 0, y2)
  colors.forEach((v, i) => g.addColorStop(i / (colors.length - 1), v))
  return g
}
function line(c, ink, width) {
  c.strokeStyle = ink
  c.lineWidth = width
  c.stroke()
}
function type(c, text, x, y, maxWidth, size, weight, color) {
  do {
    c.font = weight + ' ' + size-- + 'px Inter'
  } while (c.measureText(text).width > maxWidth && size >= 18)
  c.fillStyle = color
  c.fillText(text, x, y, maxWidth)
}

// The adaptive app icon includes transparent safe-area padding. Remove it for club avatars.
const logo = await sharp(brand.logo).trim({ threshold: 1 }).resize(448, 448).png().toBuffer()
writeFileSync(path('jour.png'), logo)
const badge = await loadImage(logo)
const night = createCanvas(480, 480)
const nc = night.getContext('2d')
nc.fillStyle = brand.dark.accent
nc.beginPath()
nc.roundRect(2, 2, 476, 476, 137)
nc.fill()
nc.drawImage(badge, 16, 16)
writeFileSync(path('nuit.png'), night.toBuffer('image/png'))

// JPEG encoding budgets also allow these photos to be used on places and bikes.
async function exportJpeg(image, filename, limit = 175000) {
  for (const quality of [89, 84, 78, 70, 60, 50]) {
    const bytes = await image.clone().jpeg({ quality }).toBuffer()
    if (bytes.length <= limit) return writeFileSync(path(filename), bytes)
  }
  throw Error('Image trop lourde ' + filename)
}
const album = {}
for (const key of ['galibier', 'grave', 'alpages']) {
  const photo = sharp(join(media, key + '.jpg')).resize({ width: 960 })
  await exportJpeg(photo, key + '.jpg', 196608)
  const { width, height } = await sharp(path(key + '.jpg')).metadata()
  album[key] = [width, height]
}
for (let i = 0; i < 6; i++) {
  const { width, height } = await sharp(join(media, 'rider' + i + '.jpg')).metadata()
  album['rider' + i] = [width, height]
}
writeFileSync(path('photos.json'), JSON.stringify(album))
await exportJpeg(sharp('marketing/assets/landscape.png').resize(1440, 600), 'banniere.jpg')

function jersey({ index, name }) {
  if (!Number.isSafeInteger(index) || index < 1) throw Error('Numéro de membre invalide')
  const c = createCanvas(336, 336).getContext('2d')
  const s = hash(name)
  const atlas = brand.dark.atlas
  const i = s % atlas.visited.length
  const ink = [brand.dark.accent, brand.dark.warm, brand.dark.graph, '#c7e6a1', '#ffbc98'][i]
  rect(c, gradient(c, 0, 336, atlas.visited[i], atlas.shade), 0, 0, 336, 336)
  c.save()
  c.translate(168, 168)
  c.rotate((s % 13 - 6) * .17)
  for (let x = -270; x < 280; x += 18) {
    c.beginPath()
    c.moveTo(x, -235)
    c.bezierCurveTo(x + 190, -20, x - 138, -47, x - 18, 230)
    line(c, ink + '33', 2)
  }
  c.restore()
  ellipse(c, ink, 168, 168, 124)
  ellipse(c, atlas.shade, 168, 168, 118)
  const names = name.split(/[\s-]+/)
  const initials = (names[0][0] + (names.length > 1 ? names.at(-1)[0] : '')).toUpperCase()
  c.textAlign = 'center'
  type(c, initials, 168, 202, 177, 104, 800, '#ffffff')
  shape(c, ink, [[130, 234], [146, 216], [179, 216], [163, 234]])
  shape(c, brand.dark.copper, [[177, 234], [193, 216], [208, 216], [192, 234]])
  writeFileSync(path('member-' + index + '.jpg'), c.canvas.toBuffer('image/jpeg', 92))
}

// Poster inks, in order: sky, glow, sun, ridge, sunlit rock, tree line,
// meadow, foreground, lake. A postcard can use golden hour, snow or moonlight.
const paints = [
  ['#498fbd','#ffe3b2','#fff7cc','#647a98','#e8af78','#294f57','#8ea373','#112d37','#47a8aa'],
  ['#312953','#e4826e','#ffd787','#653e5f','#ec8461','#422d4e','#945449','#1c1934','#986275'],
  ['#206698','#fff2c2','#fff6c1','#457998','#8cc8cf','#1b6170','#42a088','#0b3442','#4dc9bb'],
  ['#3a638b','#f2dbc5','#ffe6ab','#4a6781','#91aebf','#274b62','#bdd2d8','#0f2c40','#53a7bd'],
  ['#0d1b3c','#497697','#e2f5ff','#213c5c','#618db5','#102e44','#285166','#061827','#356783'],
  ['#324f74','#dfafa0','#ffcb8c','#715661','#b77154','#453b4a','#c08440','#182537','#38818d'],
]
function pine(c, color, x, y, h) {
  rect(c, color, x - h * .017, y - h * .64, h * .034, h * .64)
  for (let j = 0; j < 3; j++) {
    const w = h * (.091 + j * .038)
    const b = y - h * (.52 - j * .193)
    shape(c, color, [[x-w, b], [x, b-h*.48], [x+w, b], [x, b-h*.038]])
  }
}
function peaks(c, random, colors, shift) {
  const [, , , deep, light] = colors
  for (let x = -300; x < 1400; x += 150 + 160 * random()) {
    const y = 110 + 144 * random() + shift
    const spine = [[x, y], [x-7, y+64], [x+55, y+114], [x+28, y+152], [x+151, 467]]
    shape(c, deep, [...spine, [x-425,467], [x-236, y+138], [x-193, y+128], [x-150, y+99], [x-117,y+110]])
    shape(c, light, [...spine, [x+389,467], [x+195, y+112], [x+136, y+120], [x+89, y+77]])
    shape(c, '#f4f6e8ed', [[x,y], [x+56,y+49], [x+15,y+34], [x+19,y+48],
      [x-6,y+35], [x-30,y+58], [x-25,y+42], [x-67,y+65]])
    shape(c, '#ffffff25', [[x-12,y+54], [x-195,y+194], [x-115,y+149], [x-223,y+236]])
  }
}
function village(c, random, colors) {
  const [, , sun, , light, forest, , ink] = colors
  for (let i = 0; i < 32; i++) {
    const x = 420 + random() * 400, y = 407 + i * .79
    const h = 11 + random() * 21, w = h * 1.28
    rect(c, forest, x, y-h, w, h)
    rect(c, light, x+w*.6, y-h, w*.4, h)
    shape(c, ink, [[x-4,y-h],[x+5,y-h-8],[x+w-6,y-h-8],[x+w+4,y-h]])
    for (let j = 0; j < 2; j++) rect(c, sun, x+3+6*j, y-h+5, 3, 5)
    if (i === 17) {
      rect(c, '#f4d8ae', x-16, y-65, 16, 72)
      shape(c, ink, [[x-19,y-65], [x-8,y-103], [x+3,y-65]])
      ellipse(c, ink, x-8, y-53, 5)
      ellipse(c, sun, x-8, y-53, 3)
    }
  }
}

// Coastal edition. A glimpse of the Corniche d'Or, or the lavender plateau inland.
function south(random, plateau) {
  const c = createCanvas(1200,675).getContext('2d')
  const gold = random() > .5
  const ink = '#132e39', green = '#17534e', sun = '#fff6c1'
  rect(c, gradient(c, 0, 360, gold ? '#407898' : '#1f7ba7', gold ? '#ffd297' : '#cce0d4'), 0, 0, 1200, 675)
  const sx = 585 + random()*150
  ellipse(c, sun, sx, 92 + random()*74, 59)
  for (let i=0; i<20; i++) ellipse(c,'#fff6c149',random()*1200,random()*300,random()*162,3)
  rect(c, gradient(c, 315, 610, plateau ? '#dfab57' : '#3289a0', plateau ? '#ba6a2c' : '#75d9bb'), 0,315,1200,360)
  if (plateau) {
    shape(c, '#7b7692', [[0,315],[0,200],[220,277],[530,212],[730,260],[1022,178],[1200,211],[1200,315]])
    for(let i=-16; i<16; i++) {
      const x = 520+i*124
      shape(c, '#664868', [[520+i*39,323],[x,675],[x+99,675]])
      shape(c, '#a08baa', [[520+i*39,323],[x+61,675],[x+102,675]])
    }
    for(const x of [214,275,309,340,750,780]) ellipse(c,green,x,302,11,45+random()*44)
  } else {
    for (let i = 0; i < 180; i++) {
      const x = i%2 ? sx+random()*112-56 : random()*1200
      rect(c, i%2 ? '#ffefadaa':'#f9dfae63', x, 324+random()*218, random()*42+3, 2)
    }
    for (const x of [400,665]) {
      const y = 333 + random()*64
      shape(c, '#fffaea', [[x,y+40],[x+21,y],[x+21,y+40]])
      shape(c, '#ffbf83', [[x+25,y+40],[x+25,y+6],[x+42,y+40]])
      shape(c, ink, [[x-4,y+43],[x+47,y+43],[x+41,y+50],[x+2,y+50]])
    }
    for (let i=0;i<3;i++) {
      const x = 705 + 119*i, y = 360+53*i
      shape(c,['#de8a48','#c4532d','#813b39'][i],[[x,y],[x+54,y-56],[x+175,y-110],[x+184,y-141],
        [x+241,y-179],[x+300,y-145],[x+397,y-245],[1200,y-201],[1200,y]])
      shape(c, '#6d354077', [[x+100,y],[x+184,y-138],[x+170,y-80],[x+212,y-116],[x+180,y]])
    }
  }
  shape(c,green,[[0,274],[265,418],[519,482],[743,480],[1200,385],[1200,675],[0,675]])
  shape(c,ink,[[0,371],[266,479],[514,535],[918,500],[1200,451],[1200,675],[0,675]])
  for (const [x,y,h] of [[121,612,445],[287,505,202],[1097,561,310]]) {
    barUmbrella(x,y,h)
  }
  function barUmbrella(x,y,h) {
    const side = x > 600 ? -1 : 1
    c.beginPath()
    c.moveTo(x,y)
    c.bezierCurveTo(x,y-h*.51,x+h*.32*side,y-h*.71,x+h*.28*side,y-h)
    line(c,ink,h*.068)
    for(let i=0;i<19;i++) {
      const t = random()-.5
      ellipse(c,ink,x+(t+.33*side)*h,y-h+h*(t*t*.6+random()*.08),.19*h,.082*h)
    }
  }
  c.beginPath()
  c.moveTo(1200,453)
  c.bezierCurveTo(45,530,1150,551,314,689)
  c.lineTo(701,689)
  c.bezierCurveTo(1025,555,218,549,1200,457)
  c.fillStyle='#455260'
  c.fill()
  c.beginPath()
  c.moveTo(1200,455)
  c.bezierCurveTo(140,541,1091,552,506,685)
  line(c,brand.dark.accent,7)
  return c.canvas
}

function panorama(event) {
  const random = seed(event.slug)
  const place = [event.title, event.city, event.end].join(' ').toLowerCase()
  if (/estérel|corniche d’or|mandelieu|valensole|provence|verdon/.test(place)) {
    return south(random, /valensole|provence|verdon/.test(place))
  }
  const lake = /\blacs?\b|bourget|aix-|annecy|rives|rive |du port|quai|canal|chanaz/.test(place)
  const town = /chambéry|grenoble|atelier|marché|brunch|village|ville|relais|quai|café|chanaz/.test(place)
  const winter = [11,12,1,2].includes(event.month)
  let palette = [0, 1, 2, 0, 5, 2][hash(event.slug) % 6]
  if (winter) palette = [0, 3, 5, 3][hash(event.slug) % 4]
  if (/nocturne|nuit|lumières|crépuscule/.test(place)) palette = 4
  const colors = paints[palette]
  const [sky, glow, sun, , light, forest, field, ink, water] = colors
  const canvas = createCanvas(1200, 675)
  const c = canvas.getContext('2d')
  rect(c, gradient(c, 0, 366, sky, glow), 0, 0, 1200, 675)
  const sx = 335 + 510 * random(), sy = 96 + 92 * random()
  const halo = c.createRadialGradient(sx, sy, 30, sx, sy, 240)
  halo.addColorStop(0, sun + 'a4')
  halo.addColorStop(1, sun + '00')
  rect(c, halo, 0, 0, 1200, 380)
  ellipse(c, sun, sx, sy, palette === 4 ? 34 : 51)
  for (let i = 0; i < 19; i++) {
    const x = 1200 * random(), y = 225 * random()
    ellipse(c, '#fffde936', x, y, 120 * random(), 1 + 3 * random())
  }
  peaks(c, random, colors, town || lake ? 28 : -16)
  const valley = 488 + random() * 200
  const bottom = x => 397 - Math.abs(x - valley) ** 1.4 * .021 + 13*Math.sin(x / 88)
  const outline = Array.from({length: 151}, (_, i) => [8*i, bottom(8*i)])
  shape(c, forest, [[0,510], ...outline, [1200,510]])
  for (let x = 0; x < 1200; x += 4) pine(c, forest, x, bottom(x)+4, random() * 29)
  rect(c, gradient(c, 421, 668, lake ? water : field, forest), 0, 428, 1200, 280)
  if (town) {
    village(c, random, colors)
    rect(c, ink, 360, 427, 500, 7)
  }
  if (lake) {
    for (let i = 0; i < 111; i++) {
      const x = i % 2 ? sx + (random() - .5) * 180 : 1200 * random()
      rect(c, sun + (i % 2 ? '6b' : '41'), x, 431 + random()*116, random()*53 + 3, 2)
    }
    const bx = 525 + 125 * random()
    shape(c, sun, [[bx, 479],[bx+15,444],[bx+15,479]])
    shape(c, '#ffd2ae', [[bx+17,479],[bx+17,451],[bx+28,479]])
    shape(c, ink, [[bx-4,482],[bx+34,481],[bx+27,487],[bx+2,487]])
  }
  const mirror = random() > .5
  c.save()
  if (mirror) { c.translate(1200, 0); c.scale(-1, 1) }
  const rise = x => 510 + Math.sin((x-180) / 154) * 36 - Math.abs(x-500)*.23
  const ridge = []
  for (let x = 0; x <= 1200; x += 8) ridge.push([x, rise(x)])
  shape(c, gradient(c, 407, 675, field, forest), [[0,675], ...ridge, [1200,675]])
  for (let x = 0; x < 1200; x += 9) {
    if (x < 330 || x > 850) pine(c, forest, x, rise(x)+12, random()*90)
  }
  // Both edges and the painted centre line use the same path, widening with depth.
  const far = 870 + 70*random(), near = 220 + random()*265
  const bend = 185 + 180*random()
  const road = side => {
    c.beginPath()
    c.moveTo(far, 437 + 4*side)
    c.bezierCurveTo(bend, 496 + 15*side, 1160 + 80*side, 553 + 29*side, near + 157*side, 685)
  }
  road(-1)
  c.lineTo(near+157, 685)
  c.bezierCurveTo(1240, 582, bend, 511, far, 441)
  c.closePath()
  c.fillStyle = ink
  c.fill()
  line(c, light, 5)
  road(0)
  line(c, brand.dark.accent, 6)
  for (let i = 0; i < 13; i++) {
    const x = far - 33 + random()*68
    pine(c, forest, x, 459 + random()*33, 80 + random()*90)
  }
  for (let i = 0; i < 58; i++) {
    const x = i % 2 ? random()*159 : 935+random()*267
    pine(c, ink, x, rise(x) + random() * 180, 90 + random()*245)
  }
  shape(c, ink, [[558,675],[810,608],[1200,540],[1200,675]])
  for (const [x, y, h] of [[1060,640,324],[43,572,426],[967,604,178]]) pine(c, ink, x, y, h)
  c.restore()
  return canvas
}

function postcard(scene, event) {
  const canvas = createCanvas(1200, 800), c = canvas.getContext('2d')
  const paper = brand.light.atlas
  rect(c, paper.paper, 0, 0, 1200, 800)
  c.drawImage(scene, 0, 12, 1200, 635, 24, 24, 1152, 609)
  const destination = event.end && event.city !== event.end ? event.city + '  →  ' + event.end : event.city
  type(c, destination.toUpperCase(), 57, 693, 777, 25, 700, paper.trail)
  type(c, event.title, 54, 751, 840, 51, 800, paper.ink)
  type(c, 'HOLLYBIKE', 948, 693, 220, 25, 800, paper.trail)
  type(c, Math.round(event.km) + ' km', 948, 751, 220, 44, 700, paper.pin)
  return canvas
}

for (const rider of data.members) jersey(rider)
for (const [i, place] of data.places.entries()) {
  if (![2, 3, 4].includes(i)) {
    writeFileSync(path('place-' + i + '.jpg'), panorama(place).toBuffer('image/jpeg', 90))
  }
}
const defaultCover = panorama({ title: 'Les rives du Bourget', month: 8, slug: 'club-virage' })
writeFileSync(path('panorama.jpg'), defaultCover.toBuffer('image/jpeg', 90))
for (const [i, event] of data.events.entries()) {
  const scene = panorama(event)
  const title = event.title.toLowerCase()
  const photo = title === 'la route du galibier' ? 'galibier' : title === 'la meije par la grave' ? 'grave' :
    title === 'les alpages de valloire' ? 'alpages' : null
  const cover = photo ? readFileSync(path(photo + '.jpg')) : scene.toBuffer('image/jpeg', 90)
  writeFileSync(path('cover-' + i + '.jpg'), cover)
  writeFileSync(path('card-' + i + '.jpg'), postcard(scene, event).toBuffer('image/jpeg', 91))
}

// Three club illustrations for the garage. They stay independent of model photos.
function garage(key, paint) {
  const bike = createCanvas(1080, 756)
  const c = bike.getContext('2d')
  const roadster = key === 'spare', gt = key === 'b0'
  const ink = '#091921', bright = '#d5e8e9', steel = '#8ea8b0', shock = '#ffc67a'
  const scene = panorama({ title: roadster ? 'Rives' : 'Belvédère', slug: key, month: 8 })
  c.drawImage(scene, 0, 0, 1200, 530, 0, 0, 1080, 572)
  rect(c, gradient(c, 450, 735, '#fff1c500', ink), 0, 300, 1080, 456)
  rect(c, gradient(c, 565, 756, '#506168', '#1d333e'), 0, 565, 1080, 191)
  ellipse(c, '#10252aab', 539, 620, 412, 27)
  c.lineCap = 'round'
  const bar = (color, width, ...points) => {
    c.beginPath()
    for (const [x, y] of points) c.lineTo(x, y)
    line(c, color, width)
  }
  for (const x of [295, 796]) {
    ellipse(c, ink, x, 496, 130)
    ellipse(c, steel, x, 496, 99)
    ellipse(c, '#223941', x, 496, 93)
    for (let i = 0; i < (roadster ? 24 : 9); i++) {
      const t = i * Math.PI * 2 / (roadster ? 24 : 9)
      bar(steel, roadster ? 2 : 7, [x, 496], [x + 95*Math.cos(t), 496 + 95*Math.sin(t)])
    }
    ellipse(c, ink, x, 496, 66)
    ellipse(c, steel, x, 496, 58)
    ellipse(c, '#203440', x, 496, 41)
    for (let i = 0; i < 16; i++) {
      const t = i * Math.PI / 8
      ellipse(c, ink, x + 49*Math.cos(t), 496 + 49*Math.sin(t), 4)
    }
  }
  bar(ink, 36, [295,496], [506,464], [405,321], [325,440])
  bar(steel, 13, [295,496], [506,464])
  bar(ink, 30, [667,242], [796,496])
  bar(shock, 15, [667,242], [744,395])
  bar(steel, 13, [744,395], [796,496])
  bar(ink, 15, [650,273], [633,211], [597,212])
  bar(ink, 6, [632,211], [622,166], [649,152])
  ellipse(c, ink, 657, 149, 27, 12)
  bar(ink, 24, [278,305], [393,327], [516,529], [599,505], [662,284])
  for (const x of [295,796]) ellipse(c, bright, x,496,11)
  shape(c, ink, [[384,317],[538,258],[649,311],[633,491],[555,533],[453,494]])
  for (let i = 0; i < 7; i++) bar(steel, 6, [500 + i*2,359 + i*12], [603 + i*2,352 + i*12])
  ellipse(c, '#455760', 500,461,56)
  ellipse(c, ink, 500,461,43)
  ellipse(c, steel, 500,461,23)
  for (const x of [0,14]) bar(steel, 11, [646-x,400], [633-x,488], [581,517+x], [370,493+x])
  bar(ink, 36, [390,499], [285,466])
  bar(bright, 21, [387,499], [279,464])
  bar(ink, 30, [269,268], [396,296], [485,301])
  bar(roadster ? '#994d30' : '#303e47', 11, [269,261], [396,289], [485,294])
  if (roadster) {
    ellipse(c, ink, 549,298,102,57)
    ellipse(c, paint, 555,294,94,49)
    bar('#ffe9b0', 5, [485,297], [629,290])
    ellipse(c, ink, 700,239,35)
    ellipse(c, '#ffeecb', 719,239,17,28)
  } else {
    shape(c, paint, [[427,298],[511,243],[612,236],[666,270],[567,349],[476,330]])
    shape(c, bright, [[427,298],[511,243],[612,236],[525,265]])
    shape(c, paint, [[562,350],[684,203],[748,210],[726,280],[612,415]])
    shape(c, ink, [[633,314],[748,210],[726,280],[679,305]])
    shape(c, bright, [[666,297],[747,226],[739,253]])
    shape(c, '#162d39c9', [[688,208],[718,108],[734,116],[743,209]])
    bar(paint, 14, [705,371], [783,355], [849,370])
  }
  bar(ink, 17, [287,288], [238,275])
  bar('#ff9464', 9, [254,280], [237,276])
  if (gt) {
    rect(c, ink, 222,284,161,120)
    rect(c, '#4e6673',231,294,143,36)
    bar(paint, 7,[234,349],[370,349])
    for (const x of [245,343]) rect(c, bright, x, 290, 12, 31)
  }
  return bike.toBuffer('image/jpeg', 87)
}
for (const [key, paint] of Object.entries({ b0:'#438ac6', spare:'#bc4d38', archive:'#e6893f' })) {
  writeFileSync(path('bike-' + key + '.jpg'), garage(key, paint))
}
