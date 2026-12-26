import { createHash } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import assert from 'node:assert/strict'
import sharp from 'sharp'

export const root = resolve(import.meta.dir, '../..')
process.chdir(root)
export const studio = 'marketing',
  out = studio + '/output',
  locale = 'fr-FR'
export const listing = out + '/' + locale,
  qa = listing + '/qa',
  master = out + '/masters/' + locale
export const source = out + '/sources/' + locale,
  cache = studio + '/.cache'
export const app = 'packages/app',
  brandFile = studio + '/assets/brand.json'
export const inputs = [
  app + '/lib',
  app + '/assets',
  app + '/fonts',
  app + '/pubspec.yaml',
  app + '/pubspec.lock',
  app + '/android/app/src/main',
  app + '/tool/studio',
  brandFile,
  studio + '/src/capture.ts',
  studio + '/src/webview.ts',
]
export const dir = (path: string) => mkdirSync(path, { recursive: true })
export function save(path: string, data: unknown) {
  dir(dirname(path))
  writeFileSync(path, JSON.stringify(data, null, 2) + '\n')
}
export const read = (file: string) => JSON.parse(readFileSync(file, 'utf8'))
export const hash = (data: Buffer | string) => createHash('sha256').update(data).digest('hex')
export const sha = (file: string) => hash(readFileSync(file))
export function run(cmd: string, args: string[], cwd = root, timeout = 120000) {
  return execFileSync(cmd, args, {
    encoding: 'utf8',
    cwd,
    windowsHide: true,
    timeout,
    maxBuffer: 16000000,
  }).trim()
}
export const revision = () => run('git', ['rev-parse', 'HEAD'])
export function tree(paths: string[]) {
  const files = run('git', ['ls-files', '-co', '--exclude-standard', '-z', '--', ...paths])
    .split('\0')
    .filter(Boolean)
    .sort()
  assert(files.length > 0)
  return hash(files.map((f) => f + ' ' + (existsSync(f) ? sha(f) : 'deleted')).join('\n'))
}
export const probe = (file: string) =>
  JSON.parse(run('ffprobe', ['-v', 'error', '-show_streams', '-show_format', '-of', 'json', file]))
export const ff = (...args: string[]) =>
  run('ffmpeg', ['-hide_banner', '-nostdin', '-v', 'error', '-y', ...args], root, 600000)
export const check = (condition: unknown, message: string) => assert(condition, message)
export const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms))
export const png = (image: ReturnType<typeof sharp>) =>
  image.removeAlpha().toColourspace('srgb').withIccProfile('srgb').png({ compressionLevel: 7 })
export const fileInfo = (file: string) => ({ file, sha256: sha(file), bytes: Bun.file(file).size })
sharp.cache(false)
sharp.concurrency(3)
