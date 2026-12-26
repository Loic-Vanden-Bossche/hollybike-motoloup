import { tour } from './tour'
import { spawn } from 'node:child_process'
import { existsSync, readFileSync, readdirSync, statfsSync } from 'node:fs'
import { delimiter, join } from 'node:path'
import { parseArgs } from 'node:util'
import { artwork } from './art'
import { capture, trusted, scenarios } from './capture'
import {
  app,
  brandFile,
  check,
  delay,
  dir,
  listing,
  locale,
  out,
  read,
  root,
  run,
  save,
  studio,
  tree,
} from './common'
import { images } from './stills'
import { serve } from './studio'
import { checkConfig, pack, validate } from './validation'
import { formats, video } from './video'

const win = process.platform === 'win32'
const device = 'emulator-5564',
  avd = 'HollyBike_Studio'
const lock = studio + '/brand.lock.json'
const stamp = () => {
  const b = read(brandFile)
  return tree([
    ...b.origins.map((f: string) => app + '/' + f),
    app + '/tool/studio/export.dart',
    b.font,
    b.logo,
    b.wordmark,
    brandFile,
    studio + '/assets/landscape.png',
  ])
}
function environment() {
  const local = app + '/android/local.properties'
  const properties = existsSync(local) ? readFileSync(local, 'utf8').split(/\r?\n/) : []
  const path = (key: string) =>
    properties
      .find((s) => s.startsWith(key + '='))
      ?.slice(key.length + 1)
      .replaceAll('\\\\', '\\')
  const sdk = process.env.ANDROID_HOME || process.env.ANDROID_SDK_ROOT || path('sdk.dir')
  const flutter = process.env.FLUTTER_ROOT || path('flutter.sdk')
  const paths: string[] = []
  if (flutter) paths.push(join(flutter, 'bin'))
  if (sdk) {
    process.env.ANDROID_HOME = sdk
    for (const bin of ['emulator', 'platform-tools', 'cmdline-tools/latest/bin']) paths.push(join(sdk, bin))
  }
  if (win && process.env.USERPROFILE) {
    const jdks = join(process.env.USERPROFILE, '.jdks')
    if (existsSync(jdks)) {
      const jdk = readdirSync(jdks)
        .sort((a, b) => b.localeCompare(a, 'en', { numeric: true }))
        .find((name) => /[-.]21[.-]/.test(name) && existsSync(join(jdks, name, 'bin/java.exe')))
      if (jdk && !process.env.JAVA_HOME?.includes('21')) process.env.JAVA_HOME = join(jdks, jdk)
    }
  }
  if (process.env.JAVA_HOME) paths.push(join(process.env.JAVA_HOME, 'bin'))
  const key = Object.keys(process.env).find((k) => k.toLowerCase() === 'path') || 'PATH'
  process.env[key] = [...paths, process.env[key]].join(delimiter)
}
const flutter = (args: string[]) =>
  win ? run('cmd.exe', ['/d', '/c', 'flutter', ...args], app, 300000) : run('flutter', args, app, 300000)
const cacheReady = () => {
  try {
    trusted(true)
    return true
  } catch {
    return false
  }
}
const running = () => run('adb', ['devices']).includes(device + '\tdevice')
function disk() {
  dir(out)
  const { bavail, bsize } = statfsSync(out)
  const free = (bavail * bsize) / 1e9
  console.log(listing, free.toFixed(1) + ' Go libres')
  check(free >= 2, 'Libérer 2 Go pour le rendu, davantage pour un nouvel AVD')
}
async function doctor() {
  checkConfig()
  disk()
  await artwork()
  const tools: Record<string, () => string> = {
    Flutter: () => flutter(['--version']),
    Dart: () => (win ? run('cmd.exe', ['/d', '/c', 'dart', '--version']) : run('dart', ['--version'])),
    Java: () => run('java', ['--version']),
    Node: () => run('node', ['--version']),
    Bun: () => Bun.version,
    FFmpeg: () => run('ffmpeg', ['-version']),
    FFprobe: () => run('ffprobe', ['-version']),
    adb: () => run('adb', ['version']),
    Android: () => {
      check(
        run('emulator', ['-list-avds']).split(/\r?\n/).includes(avd),
        'Créer ' + avd + ' selon docs/capture-guide.md',
      )
      return avd + ' API 36 · ' + (running() ? 'actif' : 'arrêté, démarrage automatique à la capture')
    },
  }
  const failures: string[] = []
  const expected: Record<string, RegExp> = { Dart: /version: 3\.(1[4-9]|[2-9]\d)\./, Java: /\b21\./ }
  for (const [name, get] of Object.entries(tools)) {
    try {
      const version = get().split('\n')[0]
      console.log(name, version)
      if (expected[name] && !expected[name].test(version))
        failures.push(name === 'Java' ? 'JDK 21' : 'Dart 3.14+')
    } catch {
      failures.push(name)
    }
  }
  console.log(locale, scenarios.map((s) => s.id).join(', '), '· 1440×2560, 1024×500, 1080p 16:9 + 9:16')
  console.log(
    'Inter et ressources locales chargées. Pour recapturer, accès aux cartes OpenFreeMap et au relief Mapzen requis. Voir assets/manifest.json.',
  )
  console.log('Rendu natif Skia et libx264 · sources Android', cacheReady() ? 'vérifiées' : 'à capturer')
  check(
    !failures.length,
    'Installer ou configurer ' + failures.join(', ') + ' · voir marketing/docs/capture-guide.md',
  )
  check(run('ffmpeg', ['-hide_banner', '-encoders']).includes('libx264 '), 'Installer FFmpeg avec libx264')
}
async function acquire(mode: string) {
  if (mode === 'build' && cacheReady()) {
    console.log('Captures Android vérifiées et réutilisées')
    return
  }
  check(
    run('emulator', ['-list-avds']).split(/\r?\n/).includes(avd),
    'Créer ' + avd + ' selon marketing/docs/capture-guide.md',
  )
  const existing = run('adb', ['devices']).includes(device + '\t')
  flutter(['pub', 'get', '--enforce-lockfile'])
  const proc = existing
    ? null
    : spawn(
        'emulator',
        [
          '-avd',
          avd,
          '-port',
          '5564',
          '-no-boot-anim',
          '-no-window',
          '-no-snapshot',
          '-no-audio',
          '-gpu',
          'host',
          '-memory',
          '4096',
          '-timezone',
          'Europe/Paris',
          '-prop',
          'persist.sys.locale=fr-FR',
        ],
        { windowsHide: true, stdio: 'ignore' },
      )
  const own = () => running() && run('adb', ['-s', device, 'emu', 'avd', 'name']).split(/\s/)[0] === avd
  try {
    const end = Date.now() + 150000
    while (!running() || run('adb', ['-s', device, 'shell', 'getprop', 'sys.boot_completed']) !== '1') {
      check(Date.now() < end && proc?.exitCode == null, 'Échec du démarrage de ' + avd)
      await delay(1200)
    }
    await capture(mode)
  } finally {
    if (proc && own()) run('adb', ['-s', device, 'emu', 'kill'])
    proc?.unref()
  }
}

async function main() {
  // Bun 1.3 on Windows resolves child executables using the initial process PATH.
  if (win && !process.env.HOLLY_STUDIO_ENV) {
    environment()
    const child = Bun.spawn([process.execPath, import.meta.path, ...Bun.argv.slice(2)], {
      env: { ...process.env, HOLLY_STUDIO_ENV: '1' },
      stdin: 'inherit',
      stdout: 'inherit',
      stderr: 'inherit',
      windowsHide: true,
    })
    process.exitCode = await child.exited
    return
  }
  if (!win) environment()
  const [cmd, ...args] = Bun.argv.slice(2)
  const { values: v } = parseArgs({
    args,
    strict: true,
    options: {
      strict: { type: 'boolean' },
      force: { type: 'boolean' },
      panel: { type: 'string' },
      locale: { type: 'string', default: locale },
      preset: { type: 'string', default: 'final' },
      target: { type: 'string' },
      jobs: { type: 'string', default: '1' },
    },
  })
  check(v.locale === locale, 'Seule la locale fr-FR est disponible dans HollyBike')
  check(
    v.preset === 'final' || (v.preset === 'preview' && (cmd === 'images' || cmd === 'videos')),
    'Preset incompatible',
  )
  check(
    v.panel === undefined || (cmd === 'images' && /^0?[1-8]$/.test(v.panel) && !v.target),
    'Panneau attendu de 01 à 08',
  )
  check(
    !v.target ||
      (cmd === 'images' && v.target === 'feature-graphic') ||
      (cmd === 'videos' && formats.some((f) => f === v.target)),
    'Cible inconnue',
  )
  check(v.jobs === '1' || v.jobs === '2', 'Choisir --jobs 1 ou 2')
  if (cmd === 'doctor') return doctor()
  if (cmd === 'studio') return serve()
  if (cmd === 'sync-brand') {
    flutter(['test', '--no-pub', 'tool/studio/export.dart'])
    save(lock, { source: stamp() })
    console.log(brandFile, stamp())
    return
  }
  if (cmd === 'build') {
    await doctor()
    if (!existsSync(lock) || read(lock).source !== stamp()) {
      console.log(run(process.execPath, [studio + '/src/cli.ts', 'sync-brand'], root, 330000))
      // Reload the JSON imported by the campaign in a fresh process.
      console.log(run(process.execPath, [studio + '/src/cli.ts', cmd, ...args], root, 1800000))
      return
    }
  }
  check(existsSync(lock) && read(lock).source === stamp(), 'DA modifiée, lancer bun run marketing:sync-brand')
  checkConfig()
  if (cmd === 'capture' || cmd === 'record') return acquire(cmd)
  if (cmd === 'tour') return tour(v.force)
  if (cmd === 'build') await acquire(cmd)
  const preview = v.preset === 'preview'
  if (cmd === 'images' || cmd === 'build') {
    await images(v.panel ? Number(v.panel) : undefined, v.target, preview)
    if (cmd === 'images') return
  }
  if (cmd === 'videos' || cmd === 'build') {
    if (v.jobs === '2' && !v.target) {
      const jobs = formats.map((f) =>
        Bun.spawn(
          [
            process.execPath,
            studio + '/src/cli.ts',
            'videos',
            '--target',
            f,
            '--preset',
            v.preset,
            ...(v.force ? ['--force'] : []),
          ],
          { stdout: 'inherit', stderr: 'inherit', windowsHide: true },
        ),
      )
      check(
        (await Promise.all(jobs.map((p) => p.exited))).every((code) => code === 0),
        'Échec du rendu parallèle',
      )
    } else for (const f of formats) if (!v.target || v.target === f) await video(f, preview, v.force)
    if (cmd === 'videos') return
  }
  check(['validate', 'package', 'build'].includes(cmd), 'Commande inconnue')
  if (cmd === 'build') await tour(v.force)
  const result = await validate(v.strict || cmd === 'package')
  if (cmd !== 'validate' && result.ready) pack()
  else if (!result.ready)
    console.log('Inspecter les épreuves dans marketing:studio avant de préparer le ZIP.')
}
main().catch((e) => {
  console.error(e.message)
  process.exitCode = 1
})
