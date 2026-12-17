import {expect, test} from 'bun:test'
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'

const root = resolve(import.meta.dir, '../..')
const read = path => readFileSync(resolve(root, path), 'utf8')
const workflow = name => Bun.YAML.parse(read('.github/workflows/' + name + '.yml')).jobs
const release = workflow('release')

// A skipped or failed dependency must block every subsequent release stage.
// No job here should override GitHub's default success() condition.
test('release gates block publication on failure or cancellation', () => {
  const stages = ['generate-image-changelog', 'e2e', 'check-deployment', 'build', 'prepare',
    'version-images', 'deploy-infrastructure', 'deploy-app', 'create-release', 'promote-latest']
  for (const [index, stage] of stages.entries()) {
    const job = release[stage]
    if (index) expect([].concat(job.needs)).toContain(stages[index - 1])
    expect(job.if).toBeUndefined()
    expect(job['continue-on-error']).toBeUndefined()
    for (const step of job.steps ?? []) expect(step['continue-on-error']).toBeUndefined()
  }
  expect(release['check-deployment'].with.externall_call).toBe(false)
})

test('all requested builders participate in fail-fast, including optional binaries', () => {
  const builders = workflow('release-build')
  expect(release.build.strategy['fail-fast']).toBe(true)
  expect(release.build.strategy.matrix.component.sort()).toEqual(['android', 'api', 'web'])
  for (const component of release.build.strategy.matrix.component) {
    expect(builders[component].if).toBe("inputs.component == '" + component + "'")
  }
  expect(builders['on-premises'].needs).toBe('web')
  expect(builders['on-premises'].if).toContain('inputs.create-executables')
  expect(workflow('build-backend-on-premises')['build-backend-on-premises'].strategy['fail-fast']).toBe(true)
})

function shell(script, env = {}) {
  // Intercept the Docker CLI in this shell. Never access a registry or Docker daemon.
  const result = Bun.spawnSync(['bash', '-eu', '-o', 'pipefail', '-c', script], {
    cwd: root, env: {PATH: '/usr/bin:/bin', ...env},
  })
  return {code: result.exitCode, output: result.stdout.toString().trim()}
}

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
