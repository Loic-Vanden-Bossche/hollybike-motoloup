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
import { credit, fps, frames, panels, type Panel, W, H } from './campaign'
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
import { renderKey } from './stills'

export const formats = ['16x9', '9x16'] as const
export type Format = (typeof formats)[number]
export const movie = (format: Format) => 'trailer-' + format + '.mp4'
export const recordFile = (format: Format) => listing + '/trailer-' + format + '.json'
const clip = (p: Panel) => source + '/' + p.id + '.mp4'
const transition = 18
const cardStart = 790
const masterCrf = 11
const offsets = [0, 1220, 1920, 3020, 3650, 4680, 5650, 6720]
type Setup = { art: Art; vertical: boolean; back: Picture; w: number; h: number; ratio: number }
function layer(c: C, setup: Setup, p: Panel, texture: Picture, frame: number, slide: number) {
  const { w, h, art, vertical } = setup
  const i = p.index
  const t = Math.max(0, frame - p.start) / (p.end - p.start)
  const left = i === 3 || i === 4
  const inMotion = smooth(t)
  const sweep = i === 5 ? t / 2 : i === 6 ? 0.5 + t / 2 : t
  const yaw = mix(left ? 9 : -9, left ? -3 : 3, smooth(sweep))
  const roll = mix(left ? 2.8 : -2.8, left ? -0.7 : 0.7, smooth(sweep))
  const zoom = [1.32, 1.02, 1, 1.48, 1.37, 1, 1, 1.15][i]
  const dw = vertical ? mix(652, 693, smooth(sweep)) : mix(463, 493, smooth(sweep)) * zoom
  const cx = vertical ? w / 2 : left ? 462 : 1400
  const cy = vertical ? 1145 : i === 0 ? mix(685, 512, inMotion) : i === 3 ? 477 : i === 4 ? 486 : 540
  const titleX = vertical ? 540 : left ? 905 : 136
  const accent = left ? '#ffab6b' : night.accent
  c.save()
  const matched = (i === 5 && slide < 0) || (i === 6 && slide > 0)
  const reverse = !vertical && ((i === 4 && slide < 0) || (i === 5 && slide > 0))
  const delta = matched ? 0 : slide * w * (reverse ? -1 : 1)
  c.translate(delta, 0)
  c.save()
  // When the handset crosses the copy column, clear it before the wipe
  // and wait for the incoming handset to settle before the next headline.
  const leavesAcross = !vertical && [0, 1, 2, 4, 6].includes(i)
  const entersAcross = !vertical && [3, 4, 5].includes(i)
  const fadeIn = entersAcross ? smooth((frame - p.start + 2) / 7) : 1
  const fadeOut = leavesAcross ? smooth((p.end - transition - frame + 2) / 7) : 1
  c.globalAlpha = Math.min(fadeIn, fadeOut, 1 - smooth(Math.abs(slide) * 2))
  c.translate(-delta * 0.92, (1 - smooth(t * 3)) * 24)
  if (vertical) {
    heading(c, p.lines, titleX, 178, sizes[i] * 0.72, 961, true, accent)
  } else {
    if (!left) brand(c, art, titleX, 223, 88)
    heading(c, p.lines, titleX, left ? 480 : 485, sizes[i] * 0.76, 906, false, accent)
    if (i === 2) {
      // Enlarged live instruction, sourced from this very frame.
      c.beginPath()
      c.roundRect(138, 690, 786, 214, 42)
      c.clip()
      c.drawImage(
        texture,
        0.038 * texture.width,
        0.076 * texture.height,
        0.924 * texture.width,
        0.126 * texture.height,
        138,
        690,
        786,
        214,
      )
    }
  }
  c.restore()
  if (!(matched && slide > 0)) device(c, texture, cx, cy, dw, yaw, roll, false)
  if (p.atlas && !(matched && slide > 0))
    line(
      c,
      credit,
      vertical ? w / 2 : titleX,
      h - (vertical ? 34 : 52),
      vertical ? 25 : 22,
      night.ink,
      650,
      vertical,
      600,
    )
  c.restore()
}
function endcard(c: C, { art, w, h, vertical }: Setup, t: number) {
  c.save()
  c.globalAlpha = smooth(t * 3.2)
  if (vertical) {
    c.fillStyle = night.base
    c.fillRect(0, 0, w, h)
    const wide = 2.4 * 1050
    c.drawImage(art.landscape, -wide * 0.52 - 42 * t, 870, wide, 1050)
    c.fillStyle = ramp(c, 0, 870, 0, 1230, [night.base, '#0a151c00'])
    c.fillRect(0, 870, w, 360)
    c.drawImage(art.logo, 392, 300, 296, 296)
    brand(c, art, 212, 628, 290, false)
  } else {
    const wide = h * 2.4
    c.drawImage(art.landscape, -312 - 40 * t, 0, wide, h)
    c.fillStyle = ramp(c, 0, 0, 1180, 0, [night.base, '#0a151cdd', '#0a151c00'])
    c.fillRect(0, 0, 1180, h)
    brand(c, art, 181, 423, 182)
  }
  c.restore()
}
function draw(c: C, setup: Setup, p: Panel, current: Picture, next: Picture | undefined, f: number) {
  const { w, h, back, ratio, vertical } = setup
  const t = (f - p.start) / (p.end - p.start)
  const shift = next ? smooth((f - p.end + transition) / transition) : 0
  const x = mix(offsets[p.index] + t * 182, offsets[p.index + 1] ?? offsets[p.index], shift)
  const span = (H * w) / h
  const offset = x + (vertical ? 1250 : 0)
  c.drawImage(back, offset * ratio, 0, span * ratio, H * ratio, 0, 0, w, h)
  if (!vertical) {
    for (const [index, alpha] of [
      [p.index, 1 - shift],
      [p.index + 1, shift],
    ]) {
      if (!alpha) continue
      const left = index === 3 || index === 4
      c.globalAlpha = alpha
      c.fillStyle = ramp(c, left ? w : 0, 0, left ? 545 : 1380, 0, ['#0a151ce6', '#0a151cb0', '#0a151c00'])
      c.fillRect(0, 0, w, h)
    }
    c.globalAlpha = 1
  }
  layer(c, setup, p, current, f, -shift)
  if (next && shift > 0) layer(c, setup, panels[p.index + 1], next, f, 1 - shift)
  if (f >= cardStart) endcard(c, setup, (f - cardStart) / (frames - cardStart - 1))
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
  valley(bg, 8 * W)
  trail(bg, 8 * W)
  const setup = { art, back, w, h, ratio, vertical }
  const frame = canvas(w * scale, h * scale),
    c = frame.getContext('2d')
  c.scale(scale, scale)
  const sw = preview ? 240 : vertical ? 810 : 720,
    sh = 2 * sw
  const screen = canvas(sw, sh),
    sc = screen.getContext('2d')
  const bytes = new Uint8ClampedArray(sw * sh * 4)
  const raw = cache + '/input-' + format + '.rgba'
  const headers = []
  for (const p of panels) {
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
    for (const p of panels) {
      console.log(format, p.id, p.start, p.end)
      // Screenrecord writes VFR and stops at the last change. Keep real PTS and hold the final frame.
      ff(
        '-i',
        clip(p),
        '-an',
        '-vf',
        'fps=' + fps + ',tpad=stop_mode=clone:stop_duration=5,scale=' + sw + ':-1:flags=lanczos',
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
    'expr:' + panels.map((p) => 'eq(n,' + p.start + ')').join('+'),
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
    clips: panels.map((p) => ({ id: p.id, start: p.start, end: p.end, ...fileInfo(clip(p)) })),
    transition,
    cardStart,
  })
}
