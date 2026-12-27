import { ImageData, loadImage, type SKRSContext2D as C } from '@napi-rs/canvas'
import { closeSync, existsSync, openSync, readSync, unlinkSync, renameSync } from 'node:fs'
import {
  artwork,
  brand,
  canvas,
  device,
  heading,
  line,
  mix,
  night,
  ramp,
  sizes,
  smooth,
  trail,
  valley,
  type Art,
  type Picture,
} from './art'
import { credit, photos, fps, frames, trailer, takeFile, type TrailerShot, W, H } from './campaign'
import {
  cache,
  check,
  dir,
  ff,
  fileInfo,
  listing,
  master,
  probe,
  qa,
  read,
  save,
  sha,
  source,
} from './common'
import { playback } from './playback'
import { renderKey } from './stills'

export const formats = ['16x9', '9x16'] as const
export type Format = (typeof formats)[number]
export const movie = (format: Format) => 'trailer-' + format + '.mp4'
export const recordFile = (format: Format) => listing + '/trailer-' + format + '.json'
const clip = (p: TrailerShot) => source + '/' + takeFile(p.id)
const replayShot = (p: TrailerShot) => ['immersion', 'rues', 'souvenirs'].includes(p.id)
const transition = 9
const masterCrf = 11
const offsets = [0, 1000, 1750, 2590, 3400, 4550, 5570, 6660]
type Setup = {
  weather?: Picture
  art: Art
  vertical: boolean
  back: Picture
  w: number
  h: number
  ratio: number
}

// The live crops share the handset frame. Only weather uses a complementary
// still while the handset drills into the details.
// Rectangles refer to the unscaled 1080 x 2160 Android recording.
function closeUp(c: C, texture: Picture, i: number, t: number, art: Art) {
  const rects = [
    [0, 821, 1080, 664],
    null,
    [0, 555, 1080, 765],
    [0, 295, 1080, 360],
    [26, 143, 1028, 480],
    [0, 298, 1080, 1018],
    [0, 304, 1080, 1252],
    null,
  ]
  const rect = rects[i]
  c.save()
  const x = 111,
    w = 925
  const h = rect ? Math.round((w * rect[3]) / rect[2]) : 493
  if (i === 4) {
    c.beginPath()
    c.roundRect(x, 465, w, h, 46)
    c.clip()
    const scale = texture.width / 1080
    c.drawImage(texture, rect![0] * scale, rect![1] * scale, rect![2] * scale, rect![3] * scale, x, 465, w, h)
  } else if (rect && i !== 0) {
    const scale = texture.width / 1080
    // Keep the bottom of each live crop above the first line of the title.
    const width = i === 6 ? 578 : i === 5 ? 715 : i === 3 ? 1080 : w
    const height = (width * rect[3]) / rect[2]
    const left = i === 6 ? 281 : i === 5 ? 212 : i === 3 ? 53 : x
    const top = i === 3 ? 181 : 22
    c.beginPath()
    c.roundRect(left, top, width, height, 42)
    c.clip()
    c.drawImage(
      texture,
      rect[0] * scale,
      rect[1] * scale,
      rect[2] * scale,
      rect[3] * scale,
      left,
      top,
      width,
      height,
    )
  } else if (rect) {
    const scale = texture.width / 1080
    const width = 1190
    const height = (width * rect[3]) / rect[2]
    c.drawImage(
      texture,
      rect[0] * scale,
      rect[1] * scale,
      rect[2] * scale,
      rect[3] * scale,
      0,
      0,
      width,
      height,
    )
    c.fillStyle = ramp(c, 0, height * 0.64, 0, height, ['#0a151c00', '#0a151ca8', night.base])
    c.fillRect(0, height * 0.64, width, height * 0.36 + 2)
    c.fillStyle = night.base
    c.fillRect(0, height, width, 1080 - height)
    c.fillStyle = ramp(c, 1060, 0, width, 0, ['#0a151c00', night.base])
    c.fillRect(1060, 0, width - 1060, 1080)
  } else {
    const photo = i === 1 ? art.village : i === 3 || i === 7 ? art.meadow : art.pass
    const width = 1360 + 60 * smooth(t)
    c.drawImage(photo, 0, 0, width, (width * photo.height) / photo.width)
    c.fillStyle = ramp(c, 0, 310, 0, 889, ['#0a151c00', '#0a151ca6', night.base])
    c.fillRect(0, 310, width, 579)
    c.fillStyle = night.base
    c.fillRect(0, 889, width, 191)
    c.fillStyle = ramp(c, 1040, 0, width, 0, ['#0a151c00', night.base])
    c.fillRect(1040, 0, width - 1040, 1080)
  }
  c.restore()
}
function layer(c: C, setup: Setup, p: TrailerShot, texture: Picture, frame: number, slide: number) {
  const { w, art, vertical } = setup
  const i = p.index,
    t = Math.max(0, frame - p.start) / (p.end - p.start)
  const turn = i % 2 ? -1 : 1
  // Keep the frame still while the landscape and the portraits move.
  const replay = replayShot(p)
  const dw = replay
    ? vertical ? 752 : 486
    : vertical ? mix(731, 758, smooth(t)) : 486 + 8 * Math.sin(Math.PI * t)
  const cx = vertical ? 540 : 1498
  const cy = vertical ? 1094 : 540
  const accent = [3, 4, 7].includes(i) ? '#ffab6b' : night.accent
  c.save()
  if (vertical) {
    c.globalAlpha = 1 - smooth(Math.abs(slide) * 1.6)
    heading(c, p.lines, 540, 132 + (1 - smooth(t * 3)) * 21, sizes[i] * 0.72, 961, true, accent)
  } else {
    closeUp(c, p.id === 'meteo' ? setup.weather! : texture, i, t, art)
    const y = i === 4 ? 258 : 808
    if (![2, 3, 5, 6].includes(i)) brand(c, art, 107, y - 209, 78)
    if (i === 4) line(c, 'GPS simulé en accéléré', 112, 945, 31, night.ink, 900, false, 600)
    heading(c, p.lines, 110 + (1 - smooth(t * 3)) * 24, y, sizes[i] * 0.76, 906, false, accent)
  }
  c.restore()
  // Match the angle and scale across the wide cut. The phone never crosses
  // the detail crop. Portrait uses the existing full-width carousel.
  const tilt = turn * (1 - 2 * smooth(t))
  c.save()
  device(
    c,
    texture,
    cx + slide * w,
    cy,
    dw,
    replay ? 0 : vertical ? turn * (5 - 6 * smooth(t)) : 3.2 * tilt,
    replay ? 0 : vertical ? turn * (1.55 - 1.95 * smooth(t)) : tilt,
    false,
  )
  c.restore()
}
function draw(c: C, setup: Setup, p: TrailerShot, current: Picture, next: Picture | undefined, f: number) {
  const { w, h, back, ratio, vertical } = setup
  const t = (f - p.start) / (p.end - p.start)
  const shift = p.index < trailer.length - 1 && !replayShot(p) && !replayShot(trailer[p.index + 1])
    ? smooth((f - p.end + transition) / transition)
    : 0
  const travel = replayShot(p) ? 0 : t * 182
  const x = mix(offsets[p.index] + travel, offsets[p.index + 1] ?? offsets[p.index] + 182, shift)
  const span = (H * w) / h
  const offset = x + (vertical ? 1250 : 0)
  c.drawImage(back, offset * ratio, 0, span * ratio, H * ratio, 0, 0, w, h)
  if (!vertical) {
    c.fillStyle = ramp(c, 0, 0, 1400, 0, [night.base, night.base, '#0a151c00'])
    c.fillRect(0, 0, w, h)
  }
  layer(c, setup, p, current, f, vertical ? -shift : 0)
  if (vertical && next && shift > 0) layer(c, setup, trailer[p.index + 1], next, f, 1 - shift)
  const size = vertical ? 24 : 21
  c.fillStyle = ramp(c, 0, h - 94, 0, h, ['#0a151c00', '#0a151cec', night.base])
  c.fillRect(0, h - 94, vertical ? w : 1140, 94)
  line(c, credit, vertical ? w / 2 : 110, h - 49, size, night.ink, 1030, vertical, 600)
  line(c, photos, vertical ? w / 2 : 110, h - 20, size, night.ink, 1030, vertical, 600)
}
export async function video(format: Format, preview = false, force = false) {
  const key = renderKey('videos')
  const vertical = format === '9x16',
    w = vertical ? 1080 : 1920,
    h = vertical ? 1920 : 1080
  const scale = preview ? 1 / 3 : 1
  const output = (preview ? qa : listing) + '/' + movie(format)
  const archive = master + '/' + movie(format)
  const meta = recordFile(format)
  for (const d of [cache, master, qa]) dir(d)
  if (!force && !preview && existsSync(meta) && existsSync(output) && existsSync(archive)) {
    const info = read(meta)
    if (info.key === key && info.file.sha256 === sha(output) && info.master.sha256 === sha(archive)) {
      console.log(format, 'vérifié')
      return
    }
  }
  const art = await artwork(),
    ratio = preview ? 0.25 : 0.75
  const back = canvas(8 * W * ratio, H * ratio),
    bg = back.getContext('2d')
  bg.scale(ratio, ratio)
  valley(bg, 8 * W, art)
  trail(bg, 8 * W)
  const weather = vertical ? undefined : await loadImage(source + '/meteo.png')
  const setup = { art, back, w, h, ratio, vertical, weather }
  const frame = canvas(w * scale, h * scale),
    c = frame.getContext('2d')
  c.scale(scale, scale)
  const sw = preview ? 240 : vertical ? 810 : 1080,
    sh = 2 * sw
  const screen = canvas(sw, sh),
    sc = screen.getContext('2d')
  const bytes = new Uint8ClampedArray(sw * sh * 4)
  const raw = cache + '/input-' + format + '.rgba'
  const edits = trailer.map((p) => playback(clip(p), p.end - p.start))
  const headers: Picture[] = []
  if (vertical)
    for (const p of trailer) {
      const start = cache + '/' + format + '-' + p.id + '.png'
      ff('-i', clip(p), '-vf', 'scale=' + sw + ':-1:flags=lanczos', '-frames:v', '1', start)
      headers.push(await loadImage(start))
    }
  const temp = cache + '/' + movie(format)
  const encoder = Bun.spawn(
    [
      'ffmpeg',
      '-hide_banner',
      '-v',
      'error',
      '-y',
      '-f',
      'rawvideo',
      '-pix_fmt',
      'rgba',
      '-s',
      frame.width + 'x' + frame.height,
      '-framerate',
      String(fps),
      '-i',
      'pipe:0',
      '-an',
      '-vf',
      'scale=out_color_matrix=bt709:out_range=tv',
      '-c:v',
      'libx264',
      '-preset',
      preview ? 'veryfast' : 'fast',
      '-threads',
      '6',
      '-crf',
      preview ? '18' : String(masterCrf),
      '-g',
      '60',
      '-pix_fmt',
      'yuv420p',
      '-colorspace',
      'bt709',
      '-color_primaries',
      'bt709',
      '-color_trc',
      'bt709',
      '-movflags',
      '+faststart',
      temp,
    ],
    { stdin: 'pipe', stdout: 'ignore', stderr: 'inherit', windowsHide: true },
  )
  const begin = performance.now()
  try {
    for (const p of trailer) {
      console.log(format, p.id, p.start, p.end)
      // Preserve Android timing within each shot, then sample at the delivery rate.
      ff(
        '-i',
        clip(p),
        '-an',
        '-vf',
        edits[p.index].filter + ',scale=' + sw + ':-1:flags=lanczos',
        '-frames:v',
        String(p.end - p.start),
        '-pix_fmt',
        'rgba',
        '-f',
        'rawvideo',
        raw,
      )
      const fd = openSync(raw, 'r')
      try {
        for (let f = p.start; f < p.end; f++) {
          check(readSync(fd, bytes, 0, bytes.length, null) === bytes.length, 'Clip tronqué : ' + p.id)
          sc.putImageData(new ImageData(bytes, sw, sh), 0, 0)
          draw(c, setup, p, screen, headers[p.index + 1], f)
          encoder.stdin.write(frame.data())
          await encoder.stdin.flush()
          if (f % 30 === 0) Bun.gc(false)
        }
      } finally {
        closeSync(fd)
        unlinkSync(raw)
      }
    }
  } finally {
    await encoder.stdin.end()
  }
  check((await encoder.exited) === 0 && +probe(temp).streams[0].nb_frames === frames, 'Échec encodage')
  if (preview) {
    renameSync(temp, output)
    return
  }
  renameSync(temp, archive)
  ff(
    '-i',
    archive,
    '-an',
    '-c:v',
    'libx264',
    '-threads',
    '8',
    '-preset',
    'medium',
    '-crf',
    '16',
    '-pix_fmt',
    'yuv420p',
    '-force_key_frames',
    'expr:' + trailer.map((p) => 'eq(n,' + p.start + ')').join('+'),
    '-movflags',
    '+faststart',
    output,
  )
  save(meta, {
    key,
    format,
    fps,
    frames,
    seconds: (performance.now() - begin) / 1000,
    file: fileInfo(output),
    master: fileInfo(archive),
    clips: trailer.map((p) => ({
      id: p.id,
      start: p.start,
      end: p.end,
      ...edits[p.index],
      ...fileInfo(clip(p)),
    })),
    transition,
    deviceCut: vertical ? 'carousel' : 'match',
  })
}
