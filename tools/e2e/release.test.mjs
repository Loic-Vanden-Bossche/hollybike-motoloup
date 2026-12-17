import {expect, test} from 'bun:test'
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'

const root = resolve(import.meta.dir, '../..')
const read = path => readFileSync(resolve(root, path), 'utf8')
const config = name => Bun.YAML.parse(read('.github/workflows/' + name + '.yml'))
const workflow = name => config(name).jobs
const release = workflow('release')

// A skipped or failed dependency must block every subsequent release stage.
// No job here should override GitHub's default success() condition.
test('release gates block publication on failure or cancellation', () => {
  const stages = ['generate-image-changelog', 'build', 'prepare',
    'version-images', 'deploy-infrastructure', 'deploy-app', 'create-release', 'promote-latest']
  for (const [index, stage] of stages.entries()) {
    const job = release[stage]
    if (index) expect([].concat(job.needs)).toContain(stages[index - 1])
    expect(job.if).toBeUndefined()
    expect(job['continue-on-error']).toBeUndefined()
    for (const step of job.steps ?? []) expect(step['continue-on-error']).toBeUndefined()
  }
  expect(config('release').concurrency['cancel-in-progress']).toBe(false)
})

test('checks and builds start together and fail fast within the same release', () => {
  const builders = workflow('release-build')
  expect(release.build.needs).toBe('generate-image-changelog')
  expect(release.build.strategy['fail-fast']).toBe(true)
  const components = release.build.strategy.matrix.component
  expect([...components].sort()).toEqual(['android', 'api', 'e2e', 'plan', 'web'])
  expect(release.build.strategy['max-parallel'] ?? components.length).toBeGreaterThanOrEqual(components.length)
  for (const component of components) {
    expect(builders[component].if).toBe("inputs.component == '" + component + "'")
    expect(builders[component].needs).toBeUndefined()
    expect(builders[component]['continue-on-error']).toBeUndefined()
  }
  expect(builders.e2e.uses).toBe('./.github/workflows/e2e.yml')
  expect(builders['on-premises'].needs).toBe('web')
  expect(builders['on-premises'].if).toContain('inputs.create-executables')
  expect(workflow('build-backend-on-premises')['build-backend-on-premises'].strategy['fail-fast']).toBe(true)
})

test('the parallel Terraform job can only plan and E2E receives no deployment secrets', () => {
  const {plan, e2e} = workflow('release-build')
  expect(plan.uses).toBe(release['deploy-infrastructure'].uses)
  expect(plan.with.externall_call).toBe(false)
  expect(e2e.secrets).toBeUndefined()
  expect(e2e.permissions).toEqual({contents: 'read'})
  for (const secret of Object.keys(plan.secrets)) {
    expect(release.build.secrets[secret]).toContain("matrix.component == 'plan' && secrets." + secret + " || ''")
  }
})

function shell(script, env = {}) {
  // Intercept the Docker CLI in this shell. Never access a registry or Docker daemon.
  const result = Bun.spawnSync(['bash', '-eu', '-o', 'pipefail', '-c', script], {
    cwd: root, env: {PATH: '/usr/bin:/bin', ...env},
  })
  return {code: result.exitCode, output: result.stdout.toString().trim()}
}

test('standalone Play uploads require a manual run on main and a successful Android build', () => {
  const internal = config('app-internal')
  expect(Object.keys(internal.on)).toEqual(['workflow_dispatch'])
  expect(internal.concurrency).toEqual(config('release').concurrency)
  expect(Object.keys(internal.jobs).sort()).toEqual(['android', 'validate'])
  const {validate, android} = internal.jobs
  const check = (version, branch = 'main') => shell(validate.steps[0].run, {
    GITHUB_REF: 'refs/heads/' + branch, VERSION: version,
  }).code
  const version = internal.on.workflow_dispatch.inputs.version.default
  expect(check(version)).toBe(0)
  expect(check(version, 'feature')).not.toBe(0)
  expect(check('2.1.4/../other')).not.toBe(0)
  expect(android.needs).toBe('validate')
  expect(android.uses).toBe('./.github/workflows/app.yml')
  expect(android.with['deploy-to-play']).toBe(true)
  expect(workflow('app').deploy.needs).toBe('build')
  const upload = workflow('app-deploy').deploy.steps.find(step => step.uses?.startsWith('r0adkll/'))
  expect(upload.with.tracks).toBe('internal')
  for (const locale of ['fr-FR', 'en-US']) {
    const notes = read('.github/play/' + version + '/' + locale + '.txt').trim()
    expect(notes.length).toBeGreaterThan(0)
    expect(notes.length).toBeLessThanOrEqual(500)
  }
})

for (const [project, task, component] of [['backend', 'publish', 'api'], ['frontend', 'package', 'web']]) {
  test(project + ' stages only the run-specific candidate', () => {
    expect(workflow('release-build')[component].with.candidate).toBe(true)
    const {script} = Bun.YAML.parse(read('packages/' + project + '/moon.yml')).tasks[task]
    const result = shell('docker() { echo "$*"; }\n' + script, {
      REGISTRY: 'ghcr.io', IMAGE_NAME: project, CANDIDATE: 'candidate-123', VERSION: '2.1.3',
    })
    expect(result.code).toBe(0)
    expect(result.output).toContain('-t ghcr.io/' + project + ':candidate-123')
    expect(result.output).not.toContain(':latest')
    expect(result.output).not.toContain(':2.1.3')
  })
}

test('a missing candidate prevents promotion of both images', () => {
  const result = shell(`
    docker() {
      if [[ "$3" == create ]]; then echo published; return; fi
      if [[ "$4" == *-frontend:* ]]; then return 42; fi
      printf 'sha256:%064d\\n' 0
    }
    source .github/scripts/promote-images.sh candidate-123 2.1.3
  `, {GITHUB_REPOSITORY: 'example/hollybike'})
  expect(result.code).toBe(42)
  expect(result.output).toBe('')
})

test('missing Play configuration or a requested artifact fails preparation', () => {
  const script = release.prepare.steps.find(step => step.name?.startsWith('Verify required')).run
  const verify = (extras, artifacts, account) => shell(`
    RUNNER_TEMP=$(mktemp -d)
    trap 'rm -f "$RUNNER_TEMP/artifacts"; rmdir "$RUNNER_TEMP"' EXIT
    gh() { printf '%s\\n' "$ARTIFACTS"; }
    ${script}
  `, {
    EXECUTABLES: String(extras),
    ARTIFACTS: artifacts.map(name => 'HollyBike-2.1.3-' + name).join('\n'),
    PLAY_ACCOUNT: account,
    VERSION: '2.1.3', GITHUB_RUN_ID: '123', GITHUB_REPOSITORY: 'example/hollybike',
  }).code
  const fixture = btoa(JSON.stringify({type: 'service_account', client_email: 'fixture', private_key: 'fixture'}))
  expect(verify(false, ['Android-AAB'], '')).not.toBe(0)
  expect(verify(false, [], fixture)).not.toBe(0)
  expect(verify(false, ['Android-AAB'], fixture)).toBe(0)
  const partial = ['Android-AAB', 'Android', 'Backend-Linux']
  expect(verify(true, partial, fixture)).not.toBe(0)
  expect(verify(true, [...partial, 'Backend-Windows'], fixture)).toBe(0)
})
