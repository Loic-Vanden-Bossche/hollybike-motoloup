import { existsSync, renameSync, writeFileSync } from 'node:fs'
import { artwork, brand, canvas, line, night } from './art'
import { credit, fps, photos, videoText } from './campaign'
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
  ['immersion.mp4', 'Le Galibier en 3D', 4],
  ['agenda.mp4', 'Les sorties du club', 3.5],
  ['roadbook.png', 'Six étapes', 2.5],
  ['roadbook.mp4', 'Survol du parcours', 3.5],
  ['details/survol.png', 'Vers La Grave', 2],
  ['meteo.mp4', 'La météo du trajet', 4],
  ['details/creneaux.png', 'Comparer les départs', 2],
  ['guidage.mp4', 'Cap sur le Galibier', 5.5],
  ['groupe.mp4', 'Le mode Ride', 3],
  ['groupe.png', 'Positions partagées', 2.5],
  ['details/profil.png', 'Le profil du parcours', 2.5],
  ['details/vitesse.png', 'La vitesse', 2.5],
  ['details/pente.png', 'La pente', 2.5],
  ['details/rues.png', 'À hauteur de route', 2.5],
  ['details/motards.png', 'Qui roule avec vous ?', 3],
  ['souvenirs.png', 'Au km 45,1', 2.5],
  ['souvenirs.mp4', 'L’album de la sortie', 3.5],
  ['bilan.mp4', 'Le bilan moto', 3.5],
  ['details/temps.png', 'Pauses et dénivelé', 2.5],
  ['details/comparaison.png', 'La médiane du groupe', 2.5],
] as const
export const tourFile = listing + '/visite-galibier.mp4'
const info = listing + '/visite-galibier.json'
function key() {
  trusted(true)
  return hash(
    [
      tree([
        'marketing/src/tour.ts',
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
  const { streams } = probe(tourFile)
  const v = streams[0]
  check(data.key === key() && data.media.sha256 === sha(tourFile), 'Visite périmée')
  check(
    streams.length === 1 &&
      v.codec_name === 'h264' &&
      v.width === 1080 &&
      v.height === 1920 &&
      v.pix_fmt === 'yuv420p' &&
      +v.nb_frames === 60 * fps &&
      v.avg_frame_rate === '30/1' &&
      +v.duration === 60,
    'Visite incomplète',
  )
  ff('-xerror', '-i', tourFile, '-f', 'null', '-')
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
  const shots = []
  const segments = []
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
    c.fillRect(0, 0, (1080 * (i + 1)) / chapters.length, 6)
    const cover = cache + '/chapter.png'
    writeFileSync(cover, bg.toBuffer('image/png'))
    const path = 'shot-' + i + '.mp4'
    const count = Math.round(duration * fps)
    ff(
      '-i',
      src,
      '-loop',
      '1',
      '-framerate',
      '30',
      '-i',
      cover,
      '-filter_complex',
      '[0:v]fps=30,tpad=stop_mode=clone:stop_duration=6,scale=844:1688:flags=lanczos,setsar=1[screen];[1:v][screen]overlay=118:132:shortest=1,format=yuv420p',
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
    shots.push({ ...fileInfo(src), label, start: at, duration })
    at += duration
  }
  check(at === 60, 'Durée de visite')
  writeFileSync(cache + '/chapters.txt', segments.join('\n') + '\n')
  const temp = cache + '/visite.mp4'
  ff('-f', 'concat', '-i', cache + '/chapters.txt', '-c', 'copy', '-movflags', '+faststart', temp)
  renameSync(temp, tourFile)
  save(info, { key: fingerprint, media: fileInfo(tourFile), shots, description: videoText.description })
  checkTour()
  console.log(tourFile)
}
