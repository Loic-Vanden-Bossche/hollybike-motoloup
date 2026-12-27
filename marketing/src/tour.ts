import { existsSync, renameSync, writeFileSync } from 'node:fs'
import { artwork, brand, canvas, line, night } from './art'
import { credit, fps, photos, videoText } from './campaign'
import { playback } from './playback'
import { trusted } from './capture'
import {
  cache,
  check,
  dir,
  ff,
  fileInfo,
  hash,
  listing,
  probe,
  qa,
  read,
  save,
  sha,
  source,
  tree,
} from './common'

// A slower, full-screen walkthrough for the product gallery, kept outside the Play ZIP.
export const chapters = [
  ['immersion.mp4', 'Le Galibier en 3D', 3.5],
  ['agenda.mp4', 'Les sorties du club', 2],
  ['roadbook.mp4', 'Survol du parcours', 6],
  ['details/rues.mp4', 'Les rues de Valloire', 3],
  ['meteo.mp4', 'Comparer les départs', 3.5],
  ['guidage.mp4', 'Guidage en accéléré', 16],
  ['groupe.mp4', 'Positions du groupe', 7.5],
  ['details/profil.mp4', 'Altitude, vitesse et pente', 4.5],
  ['souvenirs.mp4', 'Souvenirs en 3D', 11.5],
  ['bilan.mp4', 'Le bilan moto', 2.5],
] as const
export const tourFile = listing + '/visite-galibier.mp4'
export const actionFile = listing + '/sur-la-route.mp4'
export const immersionFile = listing + '/immersion-3d.mp4'
const action = ['groupe.mp4', 'guidage.mp4', 'souvenirs.mp4']
const immersion = ['immersion.mp4', 'details/rues.mp4', 'souvenirs.mp4']
const info = listing + '/visite-galibier.json'
function key() {
  trusted(true)
  return hash(
    [
      tree([
        'marketing/src/tour.ts',
        'marketing/src/playback.ts',
        'marketing/src/art.ts',
        'marketing/src/campaign.ts',
        'marketing/assets',
      ]),
      ...chapters.map(([file]) => sha(source + '/' + file)),
    ].join('|'),
  )
}
export function checkTour() {
  const data = read(info)
  check(
    data.key === key() && data.media.sha256 === sha(tourFile) &&
      data.action?.sha256 === sha(actionFile) && data.immersion?.sha256 === sha(immersionFile),
    'Visite périmée',
  )
  for (const [file, seconds] of [
    [tourFile, 60],
    [actionFile, 35],
    [immersionFile, 18],
  ] as const) {
    const { streams } = probe(file)
    const v = streams[0]
    check(
      streams.length === 1 &&
        v.codec_name === 'h264' &&
        v.width === 1080 &&
        v.height === 1920 &&
        v.pix_fmt === 'yuv420p' &&
        +v.nb_frames === seconds * fps &&
        v.avg_frame_rate === '30/1' &&
        +v.duration === seconds,
      'Montage incomplet ' + file,
    )
    ff('-xerror', '-i', file, '-f', 'null', '-')
  }
}
function joinShots(segments: string[], file: string) {
  writeFileSync(cache + '/chapters.txt', segments.join('\n') + '\n')
  const temp = cache + '/visite.mp4'
  ff('-f', 'concat', '-i', cache + '/chapters.txt', '-c', 'copy', '-movflags', '+faststart', temp)
  renameSync(temp, file)
}
export async function tour(force = false) {
  if (!force && existsSync(info) && existsSync(tourFile)) {
    try {
      checkTour()
      return
    } catch {
      console.log('Nouvelle visite nécessaire')
    }
  }
  const fingerprint = key()
  dir(cache)
  dir(qa)
  const art = await artwork()
  const shots: (ReturnType<typeof fileInfo> & {
    label: string
    start: number
    duration: number
    edit: ReturnType<typeof playback> | null
  })[] = []
  const segments: string[] = []
  let at = 0
  for (const [i, [name, label, duration]] of chapters.entries()) {
    const src = source + '/' + name
    const bg = canvas(1080, 1920),
      c = bg.getContext('2d')
    const pic = at < 15 ? art.village : at < 40 ? art.pass : art.meadow
    c.drawImage(pic, -890, 0, (pic.width / pic.height) * 1920, 1920)
    c.fillStyle = '#0a151ce8'
    c.fillRect(0, 0, 1080, 1920)
    brand(c, art, 68, 31, 75)
    line(c, label, 694, 83, 47, night.ink, 637, true)
    line(c, credit, 540, 1862, 25, night.ink, 1020, true, 600)
    line(c, photos, 540, 1894, 25, night.ink, 1020, true, 600)
    c.fillStyle = night.accent
    c.fillRect(69, 111, 209, 4)
    const cover = cache + '/chapter.png'
    writeFileSync(cover, bg.toBuffer('image/png'))
    const path = 'shot-' + i + '.mp4'
    const count = Math.round(duration * fps)
    const edit = name.endsWith('.mp4') ? playback(src, count) : null
    ff(
      ...(edit ? [] : ['-loop', '1', '-framerate', String(fps)]),
      '-i',
      src,
      '-loop',
      '1',
      '-framerate',
      '30',
      '-i',
      cover,
      '-filter_complex',
      '[0:v]' +
        (edit?.filter ?? 'fps=30') +
        ',scale=844:1688:flags=lanczos,setsar=1[screen];[1:v][screen]overlay=118:132:shortest=1,format=yuv420p',
      '-frames:v',
      String(count),
      '-an',
      '-c:v',
      'libx264',
      '-threads',
      '6',
      '-preset',
      'veryfast',
      '-crf',
      '15',
      '-colorspace',
      'bt709',
      '-color_primaries',
      'bt709',
      '-color_trc',
      'bt709',
      cache + '/' + path,
    )
    check(+probe(cache + '/' + path).streams[0].nb_frames === count, 'Prise trop courte ' + name)
    segments.push("file '" + path + "'")
    shots.push({ ...fileInfo(src), label, start: at, duration, edit })
    at += duration
  }
  check(at === 60, 'Durée de visite')
  joinShots(segments, tourFile)
  function excerpt(names: string[], file: string) {
    const indices = names.map((name) => chapters.findIndex(([src]) => src === name))
    check(indices.every((i) => i >= 0), 'Chapitre absent de ' + file)
    joinShots(indices.map((i) => segments[i]), file)
    let start = 0
    const sequence = indices.map((i) => {
      const clip = { ...shots[i], start }
      start += clip.duration
      return clip
    })
    return { ...fileInfo(file), sequence }
  }
  save(info, {
    key: fingerprint,
    media: fileInfo(tourFile),
    shots,
    action: excerpt(action, actionFile),
    immersion: excerpt(immersion, immersionFile),
    description: videoText.description,
  })
  checkTour()
  console.log(tourFile)
}
