import { web, watch, quality } from './webview'
import { takeFile } from './campaign'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { existsSync, renameSync } from 'node:fs'
import sharp from 'sharp'
import {
  app,
  cache,
  check,
  delay,
  dir,
  fileInfo,
  inputs,
  locale,
  probe,
  read,
  revision,
  run,
  save,
  sha,
  source,
  tree,
} from './common'

const serial = 'emulator-5564',
  avd = 'HollyBike_Studio',
  pkg = 'com.hollybike.hollybike'
const endpoint = 'http://127.0.0.1:18431/'
const adb = (...args: string[]) => run('adb', ['-s', serial, ...args])
const shell = (...args: string[]) => adb('shell', ...args)
type Scenario = {
  id: string
  theme: 'night' | 'day'
  setup: string[]
  visible: string
  widget: string
  play: string[]
  end: string
}
const scene = (
  id: string,
  setup: string[],
  visible: string,
  widget: string,
  play: string[],
  end: string,
): Scenario => ({ id, setup, visible, widget, play, end, theme: setup.includes('day') ? 'day' : 'night' })
export const scenarios = [
  scene(
    'immersion',
    [
      'home',
      'day',
      'replay',
      'web-map:index',
      'web-seek:6470',
      'detail-profil',
      'web-metric:1',
      'detail-vitesse',
      'web-metric:2',
      'detail-pente',
      'web-metric:0',
      'web-seek:9820',
      'web-street',
      'web-town',
      'detail-rues',
      'web-seek:6470',
      'web-panorama',
      'web-warm',
    ],
    'Agenda',
    'UserJourneyMapScreen',
    ['web-play'],
    'Agenda',
  ),
  scene(
    'agenda',
    ['home', 'night', 'tap-Club'],
    'La route du Galibier',
    'EventPreviewCard',
    ['scroll'],
    'Les alpages de Valloire',
  ),
  scene(
    'roadbook',
    ['home', 'day', 'book', 'tap-Roadbook et horaires', 'web-map:roadbook'],
    'Agenda',
    'RoadbookScreen',
    ['web-fly'],
    'Agenda',
  ),
  scene(
    'meteo',
    ['home', 'day', 'weather', 'web-map:weather', 'web-forecast:3'],
    'Agenda',
    'RouteWeatherScreen',
    ['web-forecast:4', 'web-compare'],
    'Agenda',
  ),
  scene(
    'guidage',
    [
      'home',
      'night',
      'guide',
      'park',
      'tap-Météo +',
      'tap-Météo sur le trajet',
      'tap-Retour au guidage',
      'fix',
      'web-map:guide',
    ],
    'Agenda',
    'GuidancePage',
    ['drive'],
    'Agenda',
  ),
  scene(
    'groupe',
    ['home', 'night', 'live', 'web-map:live', 'park', 'web-crew', 'web-check:group'],
    'Agenda',
    'RideMap',
    ['convoy'],
    'Agenda',
  ),
  scene(
    'souvenirs',
    [
      'home',
      'night',
      'replay',
      'web-map:index',
      'web-seek:6927',
      'web-street',
      'web-panorama:photo',
      'web-warm',
    ],
    'Agenda',
    'UserJourneyMapScreen',
    ['web-play'],
    'Agenda',
  ),
  scene(
    'bilan',
    ['home', 'night', 'report'],
    'Bilan moto',
    'TurnProfile',
    ['tap-Comparer'],
    'Médiane du groupe',
  ),
]
const details: Record<string, string[]> = {
  immersion: ['web-check:relief', 'web-group', 'detail-motards', 'web-closeGroup'],
  roadbook: ['detail-survol'],
  meteo: ['detail-creneaux'],
  souvenirs: ['web-seek:4410', 'web-postcard:28.7', 'web-moment', 'web-albumReady', 'detail-album'],
  bilan: ['detail-comparaison', 'tap-Bilan moto', 'scroll', 'detail-temps'],
}
export const sourcesFile = source + '/captures.json'
export function assertDevice() {
  check(
    adb('emu', 'avd', 'name').split(/\s/)[0] === avd,
    'Démarrer uniquement HollyBike_Studio sur le port 5564',
  )
  check(shell('getprop', 'ro.build.version.sdk') === '36', 'AVD Android 36 requis')
}
function install() {
  assertDevice()
  for (const command of [
    'wm size 1080x2160',
    'wm density 440',
    'settings put system system_locales fr-FR',
    'settings put secure immersive_mode_confirmations confirmed',
    'settings put system font_scale 1',
    'settings put system accelerometer_rotation 0',
    'settings put system user_rotation 0',
    'settings put system screen_off_timeout 1800000',
    'input keyevent KEYCODE_WAKEUP',
    'wm dismiss-keyguard',
  ])
    shell(command)
  const args = [
    'build',
    'apk',
    '--debug',
    '--no-pub',
    '--target-platform',
    'android-x64',
    '-t',
    'tool/studio/main.dart',
  ]
  if (process.platform === 'win32') run('cmd.exe', ['/d', '/c', 'flutter', ...args], app, 600000)
  else run('flutter', args, app, 600000)
  adb('install', '-r', '-t', app + '/build/app/outputs/flutter-apk/app-debug.apk')
  shell('run-as', pkg, 'mkdir', '-p', 'files/studio')
  for (const name of [
    'galibier.json',
    'grave.jpg',
    'galibier.jpg',
    'alpages.jpg',
    'romanche.jpg',
    ...Array.from({ length: 6 }, (_, i) => 'rider' + i + '.jpg'),
  ]) {
    const tmp = '/data/local/tmp/hb-' + name
    adb('push', app + '/tool/studio/data/' + name, tmp)
    shell('run-as', pkg, 'cp', tmp, 'files/studio/' + name)
  }
  adb('forward', 'tcp:18431', 'tcp:8431')
  shell('am', 'start', '-S', '-n', pkg + '/.MainActivity')
}
async function request(action: string) {
  const res = await fetch(endpoint + encodeURIComponent(action), {
    method: action === 'state' ? 'GET' : 'POST',
    signal: AbortSignal.timeout(6000),
  })
  if (!res.ok) throw Error(action + ' ' + (await res.text()))
  return res
}
async function waitFor(text: string, widget?: string) {
  const limit = Date.now() + 20000
  while (Date.now() < limit) {
    const res = await request('state').catch(() => undefined)
    if (res) {
      const s = (await res.json()) as { labels: string[]; types: string[]; images: number; errors: string[] }
      check(!s.errors.length, s.errors.join(' / '))
      if (!s.images && (!widget || s.types.includes(widget)) && s.labels.some((l) => l.includes(text))) return
    }
    await delay(175)
  }
  throw Error('État Flutter absent après 20 s : ' + text + ' ' + (widget ?? ''))
}
async function act(action: string) {
  if (action.startsWith('web-')) return web(action.slice(4))
  if (action.startsWith('detail-')) {
    await delay(800)
    dir(source + '/details')
    grab(source + '/details/' + action.slice(7) + '.png')
    return
  }
  if (action.startsWith('tap-')) await waitFor(action.slice(4))
  await request(action)
  // Allow the longest route/ink animation to finish after the state is present.
  await delay(480)
}
function grab(file: string) {
  shell('screencap', '-p', '/sdcard/studio.png')
  adb('pull', '/sdcard/studio.png', file)
}
// Start the long takes after the camera, tiles, portraits and souvenirs
// have settled. The exported films only use moving portions of these takes.
export const runIn: Record<string, string[]> = {
  immersion: ['web-seek:7240', 'web-loaded', 'web-play'],
  // Warm the next tiles northwards through Valloire, then seek back to
  // the straight approach. The entire recorded interval is in motion.
  rues: [
    'web-seek:9960', 'web-tiles',
    'web-seek:9930', 'web-tiles',
    'web-seek:9900', 'web-tiles',
    'web-seek:9860', 'web-tiles',
    'web-seek:9820', 'web-tiles',
    'web-seek:9805', 'web-town', 'web-play',
  ],
  roadbook: ['web-fly', 'web-loaded'],
  guidage: [
    'home',
    'night',
    'bends',
    'park',
    'tap-Météo +',
    'tap-Météo sur le trajet',
    'tap-Retour au guidage',
    'fix',
    'web-map:guide',
    'web-loaded',
    'drive',
  ],
  groupe: ['park', 'web-loaded', 'convoy'],
  souvenirs: [
    'web-seek:4410',
    'web-postcard:28.7',
    'web-seek:3658',
    'web-postcard:23.8',
    'web-seek:3190',
    'web-loaded',
    'web-play',
  ],
}
const lengths: Record<string, number> = {
  immersion: 4,
  rues: 4,
  agenda: 3,
  roadbook: 8,
  meteo: 5,
  guidage: 24,
  groupe: 9,
  souvenirs: 10,
  bilan: 4,
  profil: 7,
}

const replayDetails = ['profil', 'rues']
async function recordDetail(id: string, play: string[]) {
  const sceneInfo = scene(id, ['day'], 'Agenda', 'UserJourneyMapScreen', play, 'Agenda')
  const path = cache + '/' + id + '.mp4'
  const stats = await record(sceneInfo, path)
  dir(source + '/details')
  const file = source + '/' + takeFile(id)
  renameSync(path, file)
  return { ...fileInfo(file), ...stats, theme: sceneInfo.theme, scenario: id }
}

async function record(s: Scenario, file: string) {
  const path = '/sdcard/studio.mp4'
  const actions = [] as { action: string; ms: number }[]
  let begin = performance.now()
  const cues = runIn[s.id] ?? []
  for (const action of cues) {
    actions.push({ action, ms: Math.round(performance.now()) })
    await act(action)
  }
  begin = performance.now()
  for (const entry of actions) entry.ms -= Math.round(begin)
  const seconds = lengths[s.id]
  let active = true
  const job = promisify(execFile)(
    'adb',
    ['-s', serial, 'shell', 'screenrecord', '--bit-rate', '32000000', '--time-limit', String(seconds), path],
    { windowsHide: true, timeout: (seconds + 12) * 1000 },
  ).finally(() => {
    active = false
  })
  const monitor = watch(s.id, begin, () => active)
  const interact = async () => {
    if (cues.length) return
    await delay(s.id === 'bilan' ? 900 : 610)
    for (const action of s.play) {
      actions.push({ action, ms: Math.round(performance.now() - begin) })
      await act(action)
      if (s.play.length > 1) await delay(s.id === 'profil' ? 1700 : 270)
    }
  }
  const [, samples] = await Promise.all([job, monitor, interact()]).catch(async (e) => {
    await job.catch(() => undefined)
    throw e
  })
  await waitFor(s.end)
  adb('pull', path, file)
  save(cache + '/motion-' + s.id + '.json', samples)
  quality(s.id, samples)
  const stream = probe(file).streams[0]
  check(
    stream.width === 1080 &&
      stream.height === 2160 &&
      stream.codec_name === 'h264' &&
      +stream.nb_frames >= 8 &&
      +stream.duration > 1,
    'Clip insuffisant ' + file,
  )
  return {
    actions,
    samples,
    frames: +stream.nb_frames,
    duration: +stream.duration,
    rate: stream.avg_frame_rate,
  }
}
export function trusted(video: boolean) {
  const m = read(sourcesFile)
  check(
    m.sourceHash === tree(inputs) && m.locale === locale,
    'Sources obsolètes. Relancer marketing:capture et marketing:record.',
  )
  for (const { id, theme } of scenarios) {
    for (const ext of video ? ['png', 'mp4'] : ['png']) {
      const name = id + '.' + ext
      const media = m.files[name]
      check(
        media?.theme === theme && media.file === source + '/' + name && media.sha256 === sha(media.file),
        'Capture invalide : ' + name,
      )
    }
  }
  if (video) {
    for (const id of [...replayDetails, ...scenarios.map((s) => s.id)]) {
      const name = takeFile(id)
      const media = m.files[name]
      check(media?.scenario === id && media.file === source + '/' + name &&
        media.sha256 === sha(media.file), 'Prise invalide ' + name)
      check(Array.isArray(media.samples), 'Mesures absentes ' + name)
      quality(id, media.samples)
    }
  }
  return m
}
export async function capture(mode: string) {
  dir(source)
  dir(cache)
  const together = mode === 'build'
  const video = mode !== 'capture'
  const fingerprint = tree(inputs)
  if (together && existsSync(sourcesFile)) {
    try {
      trusted(true)
      console.log('Captures vérifiées, réutilisation')
      return
    } catch {
      console.log('Nouvelles captures requises')
    }
  }
  const old = existsSync(sourcesFile) ? read(sourcesFile) : null
  const files = old?.sourceHash === fingerprint ? old.files : {}
  const batch = {
    locale,
    sourceHash: fingerprint,
    revision: revision(),
    device: avd,
    fixture: 'galibier-convoy',
    width: 1080,
    height: 2160,
    density: 440,
    files,
  }
  install()
  try {
    await waitFor('La route du Galibier', 'HomeCard')
    const pid = shell('pidof', pkg)
    check(/^\d+$/.test(pid), 'PID Android manquant')
    adb('forward', 'tcp:18432', 'localabstract:webview_devtools_remote_' + pid)
    // The agenda returns to the club tab when the other routes are popped.
    for (const s of [scenarios[1], ...scenarios.filter((p) => p.id !== 'agenda')]) {
      if (
        together &&
        (s.id !== 'immersion' || replayDetails.every((id) => {
          const item = files[takeFile(id)]
          return item && existsSync(item.file) && item.sha256 === sha(item.file)
        })) &&
        ['png', 'mp4'].every((ext) => {
          const item = files[s.id + '.' + ext]
          return item && existsSync(item.file) && item.sha256 === sha(item.file)
        })
      )
        continue
      console.log('Android', s.id)
      for (const action of s.setup) {
        if (action === 'web-seek:9820' && s.id === 'immersion' && video) {
          await act('web-seek:4140')
          files[takeFile('profil')] = await recordDetail('profil', ['web-play', 'web-metric:1', 'web-metric:2'])
          await act('web-metric:0')
        }
        await act(action)
        if (action === 'detail-rues' && s.id === 'immersion' && video) {
          files[takeFile('rues')] = await recordDetail('rues', ['web-play'])
        }
      }
      await waitFor(s.visible, s.widget)
      await delay(1150)
      check(
        shell('dumpsys', 'window', 'windows').includes(pkg + '/.MainActivity'),
        'Fenêtre Android inattendue',
      )
      const afterMotion = s.id === 'agenda'
      for (const ext of together
        ? afterMotion
          ? ['mp4', 'png']
          : ['png', 'mp4']
        : [video ? 'mp4' : 'png']) {
        const name = s.id + '.' + ext,
          file = source + '/' + name,
          temp = cache + '/' + name
        let stats = {}
        if (ext === 'png') {
          if (afterMotion && !video) for (const action of s.play) await act(action)
          if (s.id === 'groupe') {
            await act('park')
            await web('check:group')
            await delay(2150)
          }
          grab(temp)
          const data = await sharp(temp).metadata()
          check(data.width === 1080 && data.height === 2160, 'Format AVD incorrect')
        } else {
          stats = await record(s, temp)
          for (const action of details[s.id] ?? []) await act(action)
        }
        renameSync(temp, file)
        files[name] = {
          ...fileInfo(file),
          ...stats,
          theme: s.theme,
          scenario: s.id,
          at: new Date().toISOString(),
        }
        save(sourcesFile, batch)
      }
    }
  } catch (e) {
    grab(cache + '/failure.png')
    throw e
  } finally {
    shell('am', 'force-stop', pkg)
    adb('forward', '--remove', 'tcp:18431')
    adb('forward', '--remove', 'tcp:18432')
  }
}
