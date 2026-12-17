// Run with Bun. Only disposable local resources are used, never a provided API URL.
import { mkdirSync, mkdtempSync, rmSync, writeFileSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { randomBytes } from 'node:crypto'
import { createServer } from 'node:net'
import { runScenarios } from './scenarios.mjs'
import { browserScenario } from './browser.mjs'

const root = resolve(import.meta.dir, '../..')
const dir = mkdtempSync(join(tmpdir(), 'hollybike-e2e-'))
const win = process.platform === 'win32'
const secret = () => randomBytes(32).toString('hex')
const password = secret()
const port = process.argv.includes('--web') && !process.argv.includes('--android') ? 18088 : 18087
const origin = 'http://127.0.0.1:' + port
let db, api, mail

async function portFor(container, number) {
  if (!/^[a-f0-9]{64}$/.test(container)) throw new Error('Unexpected Docker container ID')
  const address = await command(['docker', 'port', container, number + '/tcp'], root, {}, true)
  if (!/^127\.0\.0\.1:\d+$/.test(address)) throw new Error('Expected loopback binding')
  return Number(address.split(':')[1])
}

async function command(cmd, cwd = root, env = {}, capture = false) {
  const proc = Bun.spawn(cmd, {cwd, env: {...process.env, ...env},
    stdout: capture ? 'pipe' : 'inherit', stderr: 'inherit'})
  const output = capture ? await new Response(proc.stdout).text() : ''
  if (await proc.exited !== 0) throw new Error(cmd[0] + ' failed')
  return output.trim()
}

try {
  const probe = createServer()
  await new Promise((ok, fail) => probe.once('error', fail).listen(port, '127.0.0.1', ok))
  await new Promise(ok => probe.close(ok))
  await command(['bun', 'run', 'build', '--outDir', join(dir, 'front')],
    join(root, 'packages/frontend'), {VITE_BACKEND_BASE_URL: '/api'})
  // Retry dependency resolution in CI before creating any fixtures or running scenarios.
  const gradle = win ? ['cmd.exe', '/c', 'gradlew.bat'] : ['./gradlew']
  if (!win && process.env.GITHUB_ACTIONS === 'true') {
    gradle.unshift('bash', join(root, '.github/scripts/retry-download.sh'))
  }
  await command([...gradle,
    '-I', join(import.meta.dir, 'classpath.gradle'), 'e2eClasspath',
    '-Pis_on_premise=true', '--max-workers=2'], join(root, 'packages/backend'),
    {HOLLYBIKE_E2E_DIR: dir})
  db = await command(['docker', 'run', '-d', '--rm', '-p', '127.0.0.1::5432',
    '-e', 'POSTGRES_PASSWORD', 'postgres:17.12-alpine'], root, {POSTGRES_PASSWORD: password}, true)
  const address = '127.0.0.1:' + await portFor(db, 5432)
  const tls = join(dir, 'tls')
  mkdirSync(tls)
  const openssl = Bun.which('openssl') ?? (win ? 'C:/Program Files/Git/usr/bin/openssl.exe' : 'openssl')
  await command([openssl, 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1',
    '-keyout', 'key.pem', '-out', 'cert.pem', '-subj', '/CN=127.0.0.1',
    '-addext', 'subjectAltName=IP:127.0.0.1'], tls)
  await command(['keytool', '-importcert', '-noprompt', '-alias', 'e2e', '-file', 'cert.pem',
    '-keystore', '../trust.p12', '-storepass', 'changeit'], tls)
  mail = await command(['docker', 'run', '-d', '--rm', '-p', '127.0.0.1::1025', '-p', '127.0.0.1::8025',
    '--mount', 'type=bind,src=' + tls + ',dst=/tls,readonly', 'axllent/mailpit:v1.27.8',
    '--smtp-tls-cert', '/tls/cert.pem', '--smtp-tls-key', '/tls/key.pem',
    '--smtp-require-starttls', '--smtp-auth-accept-any', '--smtp-disable-rdns'], root, {}, true)
  const mailbox = 'http://127.0.0.1:' + await portFor(mail, 8025)
  mkdirSync(join(dir, 'storage'))
  writeFileSync(join(dir, 'app.json'), JSON.stringify({
    smtp: {url: '127.0.0.1', port: await portFor(mail, 1025), username: 'test',
      password: secret(), sender: 'team@example.invalid'},
    db: {url: 'jdbc:postgresql://' + address + '/postgres', username: 'postgres', password},
    security: {audience: 'e2e', domain: origin, realm: 'e2e', secret: secret()},
    storage: {localPath: join(dir, 'storage')},
  }), {mode: 0o600})
  for (let i = 0; i < 40; i++) {
    const ready = Bun.spawn(['docker', 'exec', db, 'pg_isready', '-h', '127.0.0.1', '-U', 'postgres'],
      {stdout: 'ignore'})
    if (await ready.exited === 0) break
    if (i === 39) throw new Error('Postgres unavailable')
    await Bun.sleep(500)
  }
  api = Bun.spawn(['java', '-Xmx680m', '-Dport=' + port, '-Dis_test_env=true',
    '-Djavax.net.ssl.trustStore=trust.p12', '-Djavax.net.ssl.trustStorePassword=changeit', '@server.args'],
    {cwd: dir, stdout: Bun.file(join(dir, 'server.log')), stderr: 'inherit'})
  for (let i = 0; i < 120; i++) {
    if (api.exitCode !== null) throw new Error('Ktor stopped during startup')
    const status = await fetch(origin + '/api/conf-done').then(r => r.json()).catch(() => null)
    if (status?.conf_done) break
    if (i === 119) throw new Error('Ktor did not initialize')
    await Bun.sleep(500)
  }
  console.log('READY', origin)
  if (process.argv.includes('--interactive')) {
    console.log('Local session:', dir)
    console.log('Create a stop file in this directory to shut down. Timeout 45 min.')
    let interrupted = false
    const interrupt = () => { interrupted = true }
    process.once('SIGINT', interrupt)
    process.once('SIGTERM', interrupt)
    try {
      for (let i = 0; i < 2700 && !interrupted && !existsSync(join(dir, 'stop')); i++) {
        if (api.exitCode !== null) throw new Error('Ktor stopped during the interactive session')
        await Bun.sleep(1000)
      }
    } finally {
      process.off('SIGINT', interrupt)
      process.off('SIGTERM', interrupt)
    }
  } else {
    const web = process.argv.includes('--web')
    await runScenarios(origin, {mailbox, web: web && (account => browserScenario(origin, dir, account))})
    if (process.argv.includes('--android')) {
      const ride = await runScenarios(origin, {prepareRide: true})
      const version = process.argv.includes('--api36') ? '36' : '37'
      try {
        await command([win ? 'python' : 'python3', join(import.meta.dir, 'android.py'), dir, version])
        if (ride.count() < 2) throw new Error('Missing live GPS updates')
        if (!ride.stopped()) throw new Error('Other clients did not receive the end of sharing')
        console.log('PASS live location updates and stop notification', ride.count())
      } finally {
        ride.observer.close()
      }
      const distance = await command(['docker', 'exec', db, 'psql', '-U', 'postgres', '-Atc',
        'SELECT total_distance FROM users_journeys WHERE event = ' + Number(ride.rideId)], root, {}, true)
      if (!(Number(distance) > 0)) throw new Error('No recorded ride in Postgres')
      const copies = await command(['docker', 'exec', db, 'psql', '-U', 'postgres', '-Atc',
        "SELECT count(*) FROM users_journeys WHERE name LIKE '[DEBUG RAW]%'"], root, {}, true)
      if (copies !== '0') throw new Error('Unexpected raw GPS debug journey')
      console.log('PASS saved ride in Postgres (m)', distance)
    }
  }
} finally {
  if (api) {
    if (api.exitCode === null) api.kill()
    await api.exited
  }
  const containers = [db, mail].filter(id => /^[a-f0-9]{64}$/.test(id))
  try {
    if (containers.length) await command(['docker', 'stop', '-t', '3', ...containers])
  } finally {
    rmSync(dir, {recursive: true, force: true, maxRetries: 3})
  }
}
