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
const start = ['night', 'home']
const carnet = ['home', 'night', 'journal']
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
  scene('agenda', start, 'Le tour des Bauges', 'HomeCard', ['scroll'], 'Les balcons du lac'),
  scene(
    'boucle',
    [...start, 'ride', 'tap-Boucle'],
    'Environ 80 km',
    'Slider',
    ['tap-Libre', 'tap-Boucle'],
    'Environ 80 km',
  ),
  scene('guidage', [...start, 'guide', 'fix'], 'Tournez à droite', 'GuideCanvas', ['drive'], 'Route du col'),
  scene('bilan', [...carnet, 'report'], 'Bilan moto', 'TurnProfile', ['scroll'], 'Temps de route'),
  scene(
    'groupe',
    [...carnet, 'report', 'tap-Comparer'],
    'Médiane du groupe',
    'RideComparison',
    ['tap-Comparer'],
    'Durée totale',
  ),
  scene('carnet', carnet, 'Mes routes', 'AtlasSketch', ['tap-Mes routes'], 'Choisir un trajet'),
  scene(
    'atlas',
    [...carnet, 'tap-Mes routes'],
    'Choisir un trajet',
    'RiderMap',
    ['tap-Choisir un trajet'],
    'La traversée des Aravis',
  ),
  scene(
    'badges',
    ['home', 'day', 'journal', 'tap-Badges'],
    'Mes badges',
    'Achievements',
    ['tap-Obtenus', 'scroll'],
    'Obtenus',
  ),
]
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
  if (action === 'tap-Mes routes' || action === 'report') await waitFor('Mes routes', 'AtlasSketch')
  if (action.startsWith('tap-')) await waitFor(action.slice(4))
  await request(action)
  // Allow the longest route/ink animation to finish after the state is present.
  await delay(480)
}
function grab(file: string) {
  shell('screencap', '-p', '/sdcard/studio.png')
  adb('pull', '/sdcard/studio.png', file)
}
async function record(s: Scenario, file: string) {
  if (s.id === 'groupe') await act('tap-Bilan moto')
  const path = '/sdcard/studio.mp4'
  const job = promisify(execFile)(
    'adb',
    ['-s', serial, 'shell', 'screenrecord', '--bit-rate', '24000000', '--time-limit', '6', path],
    { windowsHide: true, timeout: 16000 },
  )
  const begin = performance.now()
  await delay(s.id === 'atlas' || s.id === 'bilan' ? 1850 : 1100)
  const actions = []
  for (const action of s.play) {
    actions.push({ action, ms: Math.round(performance.now() - begin) })
    await act(action)
    if (s.play.length > 1) await delay(810)
  }
  await job
  await waitFor(s.end)
  adb('pull', path, file)
  const stream = probe(file).streams[0]
  check(
    stream.width === 1080 &&
      stream.height === 2160 &&
      stream.codec_name === 'h264' &&
      +stream.nb_frames >= 8 &&
      +stream.duration > 1,
    'Clip insuffisant ' + file,
  )
  return { actions, frames: +stream.nb_frames, duration: +stream.duration, rate: stream.avg_frame_rate }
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
    fixture: 'alpes-1700',
    width: 1080,
    height: 2160,
    density: 440,
    files,
  }
  install()
  try {
    await waitFor('Le tour des Bauges', 'HomeCard')
    for (const s of scenarios) {
      console.log('Android', s.id)
      for (const action of s.setup) await act(action)
      await waitFor(s.visible, s.widget)
      await delay(s.id === 'agenda' || s.id === 'boucle' ? 2400 : 850)
      check(
        shell('dumpsys', 'window', 'windows').includes(pkg + '/.MainActivity'),
        'Fenêtre Android inattendue',
      )
      for (const ext of together ? ['png', 'mp4'] : [video ? 'mp4' : 'png']) {
        const name = s.id + '.' + ext,
          file = source + '/' + name,
          temp = cache + '/' + name
        let stats = {}
        if (ext === 'png') {
          grab(temp)
          const data = await sharp(temp).metadata()
          check(data.width === 1080 && data.height === 2160, 'Format AVD incorrect')
        } else stats = await record(s, temp)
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
  }
}
