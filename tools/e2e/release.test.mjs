import {expect, test} from 'bun:test'
import {readdirSync, readFileSync} from 'node:fs'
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
    'version-images', 'deploy-infrastructure', 'create-release', 'deploy-app', 'promote-latest']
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

test('only the full release may publish to the Play internal track', () => {
  const callers = []
  const uploads = []
  for (const file of readdirSync(resolve(root, '.github/workflows'))) {
    if (!/\.ya?ml$/.test(file)) continue
    for (const [name, job] of Object.entries(Bun.YAML.parse(read('.github/workflows/' + file)).jobs)) {
      if (job.uses?.endsWith('/app-deploy.yml')) callers.push([file, name])
      for (const step of job.steps ?? []) {
        if (step.uses?.startsWith('r0adkll/upload-google-play@')) uploads.push([file, step.with.tracks])
      }
    }
  }
  expect(callers).toEqual([['release.yml', 'deploy-app']])
  expect(uploads).toEqual([['app-deploy.yml', 'internal']])
  expect(Object.keys(config('app-deploy').on)).toEqual(['workflow_call'])
  for (const name of ['build', 'deploy-infrastructure', 'deploy-app']) {
    expect(release[name].with.version).toBe('${{ inputs.version }}')
  }
  expect(release['create-release'].env.VERSION).toBe('${{ inputs.version }}')
})

test('release versions must exceed both the Play history and the latest stable tag', () => {
  const script = release['generate-image-changelog'].steps.find(step => step.name === 'Check release version').run
  const verify = (version, latest = '2.1.2', branch = 'main') => shell(
    'git() { echo "$LATEST"; }\n' + script,
    {GITHUB_REF: 'refs/heads/' + branch, VERSION: version, LATEST: latest},
  ).code
  for (const version of ['2.1.2', '2.1.3', '2.1.4', '2.01.005', '2.1.5/../other']) {
    expect(verify(version)).not.toBe(0)
  }
  expect(verify('2.1.5')).toBe(0)
  expect(verify('2.1.5', '2.1.2', 'feature')).not.toBe(0)
  expect(verify('2.1.8', '2.1.10')).not.toBe(0)
  expect(verify('2.1.10', '2.1.10')).not.toBe(0)
  expect(verify('2.1.10', '2.1.9')).toBe(0)
})

test('workflow changes during a build block deployment before image publication', () => {
  const steps = release['version-images'].steps
  const index = steps.findIndex(step => step.run?.includes('git diff --quiet'))
  expect(index).toBeGreaterThan(0)
  expect(index).toBeLessThan(steps.findIndex(step => step.run?.includes('promote-images.sh')))
  const check = (changed) => shell(`
    git() {
      if [[ "$1" == fetch ]]; then return 0; fi
      [[ "$*" == "diff --quiet tested FETCH_HEAD -- .github/workflows" && "$CHANGED" == no ]]
    }
    ${steps[index].run}
  `, {GITHUB_SHA: 'tested', CHANGED: changed}).code
  expect(check('no')).toBe(0)
  expect(check('yes')).not.toBe(0)
})

test('Play rejects standalone calls, missing releases and tags for other commits', () => {
  const steps = workflow('app-deploy').deploy.steps
  const index = steps.findIndex(step => step.run?.includes('gh release view'))
  expect(index).toBeGreaterThan(0)
  expect(index).toBeLessThan(steps.findIndex(step => step.name === 'Decode service account file'))
  const check = (overrides = {}) => shell(`
    gh() { [[ "$3" == "$VERSION" ]] || return 1; echo "$PUBLISHED"; }
    git() { [[ "$3" == "refs/tags/$VERSION^{commit}" ]] || return 1; echo "$TARGET"; }
    ${steps[index].run}
  `, {
    VERSION: '2.1.5', GITHUB_SHA: 'tested', GITHUB_REPOSITORY: 'example/app',
    CALLER_REF: 'example/app/.github/workflows/release.yml@refs/heads/main',
    PUBLISHED: '2.1.5', TARGET: 'tested', ...overrides,
  }).code
  expect(check()).toBe(0)
  expect(check({CALLER_REF: 'example/app/.github/workflows/app.yml@refs/heads/main'})).not.toBe(0)
  expect(check({PUBLISHED: ''})).not.toBe(0)
  expect(check({PUBLISHED: '2.1.4'})).not.toBe(0)
  expect(check({TARGET: 'other'})).not.toBe(0)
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
