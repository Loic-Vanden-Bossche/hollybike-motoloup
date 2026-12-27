import { checkTour, tourFile, actionFile, immersionFile } from './tour'
import { existsSync, readdirSync } from 'node:fs'
import sharp from 'sharp'
import { artwork, canvas, heading, night, sizes } from './art'
import { contract, panels, trailer, takeFile, frames, fps, W, H, featureAlt, videoText } from './campaign'
import { scenarios, trusted } from './capture'
import {
  dir,
  check,
  ff,
  hash,
  listing,
  locale,
  master,
  out,
  probe,
  qa,
  read,
  revision,
  run,
  save,
  sha,
  source,
  studio,
} from './common'
import { listingFile, panorama, phone, renderKey } from './stills'
import { formats, movie, recordFile, type Format } from './video'
import { playback } from './playback'
import { makeStudio } from './studio'

export const report = qa + '/validation.json'
const reviewFile = studio + '/review.json'
type Review = {
  fingerprint: string
  inspected: string[]
  reviewer: string
  method: string[]
  locale: string
  rights: string
  store: string
  date: string
}
export function matchingReview(candidate: Partial<Review> | null, id: string): candidate is Review {
  const expected = [...panels.map((p) => p.file), 'feature-graphic.png', ...formats.map(movie)]
  const names = candidate?.inspected
  return !!(
    candidate &&
    candidate.locale === locale &&
    candidate.fingerprint === id &&
    /^[a-f0-9]{64}$/.test(id) &&
    candidate.reviewer?.trim() &&
    candidate.rights?.trim() &&
    candidate.date &&
    Number.isFinite(Date.parse(candidate.date)) &&
    candidate.store?.startsWith('https://support.google.com/googleplay/android-developer/answer/9866151') &&
    Array.isArray(candidate.method) &&
    candidate.method.length &&
    Array.isArray(names) &&
    names.length === expected.length &&
    expected.every((name) => names.includes(name))
  )
}
type Entry = { file: string; width: number; height: number; bytes: number; sha256: string; reviewed: boolean }
const digest = (file: string) => ({ file, bytes: Bun.file(file).size, sha256: sha(file) })
export function checkConfig() {
  contract()
  check(
    locale === 'fr-FR' &&
      panels.every((p, i) => p.id === scenarios[i].id && scenarios[i].widget && scenarios[i].play.length),
    'Scénarios et textes incohérents',
  )
  const sources = read(studio + '/assets/manifest.json')
  check(
    sources.generativeAI === false && sources.audio === false && sources.sources.length >= 6,
    'Provenance incomplète',
  )
  for (const s of sources.sources)
    check(
      s.owner && s.origin && s.rights && s.files.every((path: string) => existsSync(path)),
      'Source non documentée ' + s.name,
    )
}
export async function inspectImage(file: string, width: number, height: number, publication = true) {
  const image = sharp(file, { failOn: 'warning' })
  const m = await image.metadata()
  check(
    m.width === width &&
      m.height === height &&
      m.format === 'png' &&
      m.depth === 'uchar' &&
      m.space === 'srgb',
    'PNG invalide ' + file,
  )
  const data = digest(file)
  if (publication)
    check(
      data.bytes <= 8000000 && !m.hasAlpha && m.channels === 3 && m.hasProfile,
      'PNG non publiable ' + file,
    )
  const stats = await image.stats()
  check(stats.isOpaque && stats.channels[0].stdev > 12, 'Image vide ou transparente ' + file)
  return { ...data, width, height }
}
export async function compareCrop(masterPath: string, file: string, left: number, width = W) {
  const a = await sharp(masterPath).extract({ left, top: 0, width, height: H }).raw().toBuffer()
  const b = await sharp(file).raw().toBuffer()
  check(a.equals(b), 'Découpe décalée ' + file)
}
export function checkMovie(file: string, format: Format) {
  const data = probe(file),
    v = data.streams[0]
  const [width, height] = format === '16x9' ? [1920, 1080] : [1080, 1920]
  check(
    data.streams.length === 1 &&
      v.codec_name === 'h264' &&
      v.pix_fmt === 'yuv420p' &&
      v.width === width &&
      v.height === height &&
      v.color_space === 'bt709' &&
      +v.nb_frames === frames &&
      v.avg_frame_rate === fps + '/1' &&
      +v.duration === frames / fps,
    'Vidéo hors spécification ' + file,
  )
  const packets = run('ffprobe', [
    '-v',
    'error',
    '-select_streams',
    'v',
    '-show_entries',
    'packet=pts_time,flags',
    '-of',
    'csv=p=0',
    file,
  ])
    .split(/\s+/)
    .map((row) => row.split(','))
  const stamps = packets.map(([stamp]) => Number(stamp)).sort((a, b) => a - b)
  const keys = packets
    .filter(([, flags]) => flags.includes('K'))
    .map(([stamp]) => Math.round(Number(stamp) * fps))
  if (file.startsWith(listing + '/'))
    check(
      panels.every((p) => keys.some((k) => Math.abs(k - p.start) <= 1)),
      'Images clés manquantes ' + file,
    )
  check(
    stamps.length === frames && stamps.every((stamp, i) => Math.abs(stamp - i / fps) < 0.00001),
    'Horodatage irrégulier ' + file,
  )
  const result = run('ffmpeg', [
    '-hide_banner',
    '-nostdin',
    '-v',
    'error',
    '-xerror',
    '-i',
    file,
    '-vf',
    'blackdetect=d=0.02:pic_th=0.98:pix_th=0.04,metadata=mode=print:key=lavfi.black_start:file=-',
    '-f',
    'null',
    '-',
  ])
  check(!result.includes('black_start'), 'Image noire ' + file)
  return {
    ...digest(file),
    width,
    height,
    frames,
    fps,
    seconds: frames / fps,
    sound: false,
    black: false,
    keys,
  }
}

export const times = [
  ...new Set([
    0,
    30,
    90,
    ...panels.slice(1).map((p) => p.start + 9),
    ...panels.flatMap((p) => [p.start, Math.floor((p.start + p.end) / 2), p.end - 1]),
    336,
    381,
    430,
    537,
    590,
    675,
    730,
    780,
    815,
    875,
  ]),
].sort((a, b) => a - b)
export const edges = panels
  .slice(1)
  .flatMap((p) => [-10, -9, -7, -5, -2, -1, 0].map((delta) => p.start + delta))
export function proofs(format: Format) {
  const wide = format === '16x9'
  for (const [name, indices, cols, size] of [
    ['keyframes', times, wide ? 4 : 6, wide ? 384 : 198],
    ['transitions', edges, 7, wide ? 244 : 134],
  ] as const) {
    const select = indices.map((index) => 'eq(n\\,' + index + ')').join('+')
    ff(
      '-i',
      listing + '/' + movie(format),
      '-vf',
      'select=' +
        select +
        ',scale=' +
        size +
        ':-1:flags=lanczos,tile=' +
        cols +
        'x' +
        Math.ceil(indices.length / cols) +
        ':padding=2:color=0x48616a',
      '-frames:v',
      '1',
      qa + '/trailer-' + format + '-' + name + '.png',
    )
  }
}
export function fingerprint() {
  const m = trusted(true)
  return hash(
    [
      m.sourceHash,
      ...Object.keys(m.files)
        .sort()
        .map((f) => m.files[f].sha256),
      ...panels.map((p) => sha(phone(p.file))),
      sha(listing + '/feature-graphic.png'),
      sha(panorama),
      ...formats.flatMap((f) => [sha(listing + '/' + movie(f)), sha(master + '/' + movie(f))]),
      ...[tourFile, actionFile, immersionFile].filter((file) => existsSync(file)).map(sha),
      sha(studio + '/assets/manifest.json'),
      sha(listing + '/alt-text.json'),
      JSON.stringify(videoText),
    ].join('|'),
  )
}
// Compare the same native regions at four instants in the short film.
// Use the delivery file so this check also reveals a mistimed edit.
function actionProof() {
  // Look only at the moving map, excluding titles, the frame and credits.
  const motion = run('ffmpeg', [
    '-hide_banner',
    '-nostdin',
    '-v',
    'error',
    '-xerror',
    '-i',
    actionFile,
    '-vf',
    'crop=844:900:118:380,scale=360:-2,freezedetect=n=-52dB:d=0.32,metadata=mode=print:key=lavfi.freezedetect.freeze_start:file=-',
    '-f',
    'null',
    '-',
  ])
  check(!motion.includes('freeze_start'), 'Carte figée pendant au moins 320 ms dans Sur la route')
  const tiles = [
    { seconds: [0.1, 2.5, 5, 7.3], y: 366, height: 812 },
    { seconds: [8.6, 12.2, 15.1, 20.25], y: 248, height: 1130 },
    { seconds: [23.53, 26.4, 31.4, 34.6], y: 368, height: 960 },
  ]
  const rows = tiles.map(({ seconds, y, height }, i) => {
    const pick = seconds.map((t) => 'eq(n\\,' + Math.round(t * fps) + ')').join('+')
    return (
      '[in' +
      i +
      ']select=' +
      pick +
      ',crop=844:' +
      height +
      ':118:' +
      y +
      ',scale=336:-1:flags=lanczos,tile=4x1:padding=6:margin=3:color=0x0a151c[row' +
      i +
      ']'
    )
  })
  ff(
    '-i',
    actionFile,
    '-filter_complex',
    ['[0:v]split=3[in0][in1][in2]', ...rows, '[row0][row1][row2]vstack=inputs=3'].join(';'),
    '-frames:v',
    '1',
    qa + '/mouvement.png',
  )
}
export async function validate(strict = false) {
  dir(qa)
  const errors: string[] = [],
    warnings: string[] = [],
    entries: Entry[] = []
  let motion
  let review: Review | null = null,
    id = ''
  try {
    checkConfig()
    id = fingerprint()
    if (existsSync(tourFile) || existsSync(actionFile) || existsSync(immersionFile)) {
      checkTour()
      actionProof()
      motion = {
        file: actionFile,
        sha256: sha(actionFile),
        proof: qa + '/mouvement.png',
        freezeThresholdMs: 320,
        freezes: 0,
      }
    }
    const candidate = existsSync(reviewFile) ? read(reviewFile) : null
    if (matchingReview(candidate, id)) review = candidate
    else warnings.push('Revue visuelle, droits et règles Play à reconfirmer pour cette empreinte.')
    const listingData = read(listingFile),
      alt = read(listing + '/alt-text.json'),
      m = trusted(true)
    check(
      JSON.stringify(listingData.youtube) === JSON.stringify(videoText) && Object.keys(alt).length === 9,
      'Métadonnées de la fiche',
    )
    check(
      listingData.locale === locale &&
        listingData.key === renderKey('images') &&
        listingData.phone.length === 8 &&
        readdirSync(listing + '/phone').length === 8,
      'Images à régénérer',
    )
    const visual = (file: string) => !!review?.inspected.includes(file.split('/').pop()!)
    await artwork()
    const c = canvas(W, 500).getContext('2d')
    for (const p of panels) {
      const file = phone(p.file),
        entry = listingData.phone[p.index]
      heading(c, p.lines, W / 2, 240, sizes[p.index], W - 146, true, night.accent)
      check(
        Object.entries({ ...p, file, width: W, height: H, screenWidth: p.width }).every(
          ([key, value]) => JSON.stringify(entry[key]) === JSON.stringify(value),
        ) &&
          sha(file) === entry.sha256 &&
          entry.source.file === source + '/' + p.id + '.png' &&
          entry.source.sha256 === m.files[p.id + '.png'].sha256 &&
          alt[p.file] === p.alt,
        'Métadonnées ' + p.id,
      )
      await inspectImage(entry.source.file, 1080, 2160, false)
      const video = probe(source + '/' + takeFile(trailer[p.index].id)).streams
      check(
        video[0].width === 1080 &&
          video[0].height === 2160 &&
          video[0].codec_name === 'h264' &&
          +video[0].nb_frames >= 8 &&
          +video[0].duration >= 1 &&
          !video.some((s: { codec_type: string }) => s.codec_type === 'audio'),
        'Prise Android ' + trailer[p.index].id,
      )
      const info = await inspectImage(file, W, H)
      check(!entries.some((item) => item.sha256 === info.sha256), 'Doublon ' + file)
      await compareCrop(panorama, file, p.left)
      entries.push({ ...info, reviewed: visual(file) })
    }
    for (const n of [1, 5])
      await compareCrop(panorama, master + '/pair-' + (n + 1) + (n + 2) + '.png', W * n, W * 2)
    check(sha(panorama) === listingData.panorama.sha256, 'Master modifié')
    const banner = listing + '/feature-graphic.png'
    check(
      sha(banner) === listingData.feature.sha256 && alt['feature-graphic.png'] === featureAlt,
      'Bannière modifiée',
    )
    entries.push({ ...(await inspectImage(banner, 1024, 500)), reviewed: visual(banner) })
    const videoKey = renderKey('videos')
    for (const format of formats) {
      const info = read(recordFile(format)),
        file = listing + '/' + movie(format)
      check(
        info.key === videoKey &&
          info.file.sha256 === sha(file) &&
          info.master.sha256 === sha(master + '/' + movie(format)),
        'Vidéo à régénérer ' + format,
      )
      check(
        info.format === format &&
          info.frames === frames &&
          info.fps === fps &&
          trailer.every((p) => {
            const clip = info.clips[p.index]
            const take = takeFile(p.id)
            return (
              clip.id === p.id &&
              clip.start === p.start &&
              clip.end === p.end &&
              clip.file === source + '/' + take &&
              clip.filter === playback(source + '/' + take, p.end - p.start).filter &&
              clip.sha256 === m.files[take].sha256
            )
          }),
        'Montage inattendu ' + format,
      )
      checkMovie(master + '/' + movie(format), format)
      entries.push({ ...checkMovie(file, format), reviewed: visual(file) })
      proofs(format)
    }
    if (entries.some((e) => !e.reviewed) && strict)
      errors.push('Revue visuelle requise pour tous les exports')
  } catch (e) {
    errors.push(String(e))
  }
  const result = {
    locale,
    revision: revision(),
    date: new Date().toISOString(),
    fingerprint: id,
    review,
    errors,
    warnings,
    ready: !!review && !errors.length && entries.length === 11 && entries.every((e) => e.reviewed),
    assets: entries,
    sources: source + '/captures.json',
    motion,
    limits: ['fr-FR uniquement', 'Données fictives', 'Contrôle final Play Console par le propriétaire'],
    keyframes: times,
    transitions: edges,
    ffmpeg: run('ffmpeg', ['-version']).split(/\r?\n/)[0],
    bun: Bun.version,
  }
  save(report, result)
  makeStudio()
  console.log(report, JSON.stringify({ errors, warnings, ready: result.ready, fingerprint: id }))
  check(!errors.length, errors.join('\n'))
  return result
}
export function pack() {
  const data = read(report)
  check(data.ready && data.fingerprint === fingerprint(), 'Validation stricte nécessaire')
  const files = [
    ...panels.map((p) => 'phone/' + p.file),
    'feature-graphic.png',
    ...formats.map(movie),
    'alt-text.json',
    'listing-assets.json',
    ...formats.map((f) => 'trailer-' + f + '.json'),
  ]
  const path = 'HollyBike-' + locale + '-' + data.fingerprint.slice(0, 12) + '.zip'
  if (process.platform === 'win32') run('tar', ['-a', '-cf', '../' + path, ...files], listing)
  else run('zip', ['-q', '../' + path, ...files], listing)
  const names = run(process.platform === 'win32' ? 'tar' : 'unzip', [
    process.platform === 'win32' ? '-tf' : '-Z1',
    out + '/' + path,
  ]).split(/\r?\n/)
  check(names.length === files.length && files.every((f) => names.includes(f)), 'Archive inattendue')
  save(out + '/package.json', digest(out + '/' + path))
  console.log(out + '/' + path)
}
