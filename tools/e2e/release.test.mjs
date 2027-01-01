import {expect, test} from 'bun:test'
import {existsSync, readdirSync, readFileSync} from 'node:fs'
import {resolve} from 'node:path'

const root = resolve(import.meta.dir, '../..')
const read = path => readFileSync(resolve(root, path), 'utf8')
const config = name => Bun.YAML.parse(read('.github/workflows/' + name + '.yml'))
const workflow = name => config(name).jobs
const release = workflow('release')

test('Moon jobs use the pinned Node and Bun from PATH without registry toolchains', () => {
  const {engines, devDependencies} = JSON.parse(read('package.json'))
  for (const file of ['.moon/toolchains.yml', '.moon/toolchains.yaml']) {
    if (existsSync(resolve(root, file))) {
      const tools = Bun.YAML.parse(read(file)) ?? {}
      expect(tools.node).toBeUndefined()
      expect(tools.bun).toBeUndefined()
    }
  }
  for (const name of ['build-frontend', 'build-backend', 'build-backend-on-premises', 'app-build', 'infrastructure']) {
    const {jobs, env} = config(name)
    expect(env.MOON_VERSION).toBe(devDependencies['@moonrepo/cli'])
    for (const {steps = []} of Object.values(jobs)) {
      const firstMoon = steps.findIndex(step => step.run?.includes('@moonrepo/cli'))
      if (firstMoon < 0) continue
      const setup = steps.slice(0, firstMoon)
      const node = setup.find(step => step.uses?.startsWith('actions/setup-node@'))
      const bun = setup.find(step => step.uses?.startsWith('oven-sh/setup-bun@'))
      expect(node?.with['node-version']).toBe(engines.node)
      expect(bun?.with['bun-version']).toBe(engines.bun)
    }
  }
})

// A skipped or failed dependency must block every subsequent release stage.
// No job here should override GitHub's default success() condition.
test('release gates block publication on failure or cancellation', () => {
  const stages = ['generate-image-changelog', 'build', 'prepare',
    'version-images', 'deploy-infrastructure', 'create-release', 'deploy-app', 'promote-latest']
  for (const [index, stage] of stages.entries()) {
    const job = release[stage]
    if (index) expect([].concat(job.needs)).toContain(stages[index - 1])
    expect(job.if).toBe(index ? undefined : '${{ !inputs.resume_play }}')
    expect(job['continue-on-error']).toBeUndefined()
    for (const step of job.steps ?? []) expect(step['continue-on-error']).toBeUndefined()
  }
  expect(config('release').concurrency['cancel-in-progress']).toBe(false)
})

test('only the pinned Android bundle can be recovered independently of a full release', () => {
  const input = config('release').on.workflow_dispatch.inputs.resume_play
  expect(input.type).toBe('boolean')
  expect(input.default).toBe(false)
  const recovery = release['resume-android']
  expect(recovery.if).toBe('inputs.resume_play')
  expect(recovery.permissions).toEqual({actions: 'read', contents: 'read'})
  expect(recovery.steps).toHaveLength(3)
  const [checkout, verify, publish] = recovery.steps
  expect(checkout.with['persist-credentials']).toBe(false)
  expect(JSON.stringify([checkout, verify])).not.toContain('secrets.')
  expect(verify.run).toContain('"$EXPECTED_SHA" == "$GITHUB_SHA"')
  expect(verify.run).toContain('source_sha=ab65e7b23fb7a89243b5d01836f1ecf6fe178c19')
  expect(verify.run).toContain('git diff --exit-code --quiet "$source_sha" HEAD -- packages .github/play/2.11.0')
  expect(verify.run).toContain('62bf013019727999d930001a6950c7780fba988c1c2c909a4dc016e98fbc9939  verified.aab')
  expect(publish.run).toBe('node .github/scripts/play-recovery.mjs')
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

test('release notes keep product changes after a large marketing gallery', () => {
  const files = mode => shell(`
    mktemp() { echo /dev/null; }
    git() {
      case "$1" in
        tag) echo 2.7.2 ;;
        rev-list) echo 1 ;;
        log) printf 'abc1234\\tSmooth the camera\\n' ;;
        show) echo packages/app/film.dart ;;
        diff)
          printf 'marketing/photo-%s.jpg\\n' {1..350}
          echo packages/app/film.dart
          echo packages/backend/src/main/kotlin/club/routing/Rides.kt
          echo packages/frontend/site.ts ;;
      esac
    }
    source .github/scripts/generate-release-notes.sh 2.7.3 /dev/null "$SCOPE"
    printf '%s\\n' "$changed_files"
  `, {SCOPE: mode})
  const mobile = ['- packages/app/film.dart', '- packages/backend/src/main/kotlin/club/routing/Rides.kt']
  expect(files('app')).toEqual({code: 0, output: mobile.join('\n')})
  for (const mode of ['full', 'image']) {
    const result = files(mode)
    expect(result.code).toBe(0)
    const lines = result.output.split('\n')
    expect(lines).toHaveLength(300)
    expect(lines.slice(0, 3)).toEqual([...mobile, '- packages/frontend/site.ts'])
  }
})

test('plugin download retries switch hosts once and never hide a build failure', () => {
  const retry = (error, succeedOnMirror = false) => shell(`
    sleep() { :; }
    build() {
      echo "mirror=$HOLLYBIKE_MIRROR_PLUGINS"
      if [[ "$SUCCEED" == true && "$HOLLYBIKE_MIRROR_PLUGINS" == true ]]; then return 0; fi
      echo "$ERROR" >&2
      return 23
    }
    source .github/scripts/retry-download.sh build
  `, {ERROR: error, SUCCEED: String(succeedOnMirror)})
  const marker = 'could not resolve plugin artifact org.graalvm.buildtools.native:org.graalvm.buildtools.native.gradle.plugin:1.1.21'
  const recovered = retry(marker, true)
  expect(recovered.code).toBe(0)
  expect(recovered.output.match(/mirror=\w+/g)).toEqual(['mirror=false', 'mirror=true'])
  const limited = retry('Received status code 429 from server: Too Many Requests', true)
  expect(limited.code).toBe(0)
  expect(limited.output.match(/mirror=\w+/g)).toEqual(['mirror=false', 'mirror=true'])
  const failed = retry(marker)
  expect(failed.code).toBe(23)
  expect(failed.output.match(/mirror=\w+/g)).toEqual(['mirror=false', 'mirror=true', 'mirror=false'])
  expect(retry('Compilation failed')).toEqual({code: 23, output: 'mirror=false\nCompilation failed'})
})

test('both Android packages have the Gradle retry hook before invoking Flutter', () => {
  const steps = workflow('app-build').build.steps
  const hook = steps.find(step => step.run?.includes('android-central-mirror.init.gradle'))
  expect(hook.if).toBe("github.event_name != 'pull_request'")
  for (const task of ['app:package-aab', 'app:package-apk']) {
    const build = steps.find(step => step.run?.endsWith(task))
    expect(steps.indexOf(hook)).toBeLessThan(steps.indexOf(build))
    expect(build.run).toContain('retry-download.sh')
  }
  const installed = shell(`
    GRADLE_USER_HOME=$(mktemp -d)
    export GRADLE_USER_HOME
    dest="$GRADLE_USER_HOME/init.d/hollybike-android.gradle"
    trap 'rm -f "$dest"; rmdir "$GRADLE_USER_HOME/init.d" "$GRADLE_USER_HOME"' EXIT
    cd packages/app
    ${hook.run}
    cmp "$dest" ../../.github/scripts/android-central-mirror.init.gradle
  `)
  expect(installed.code).toBe(0)
})

test('only an explicit single-file request at the tip of main passes validation', () => {
  const relay = config('release-request')
  expect(relay.on.push).toEqual({branches: ['main'], paths: ['.github/release-request']})
  const job = relay.jobs.request
  expect(job.if).toBe("github.event_name == 'push' && github.ref == 'refs/heads/main'")
  expect(relay.permissions).toEqual({contents: 'read'})
  const validate = (overrides = {}) => shell(`
    dir=$(mktemp -d)
    cd "$dir"
    trap 'rm -f .github/release-request output; rmdir .github "$dir"' EXIT
    mkdir .github
    printf '%s\\n' "$VALUE" > .github/release-request
    GITHUB_OUTPUT=output
    gh() { echo "$LATEST"; }
    git() {
      case "$1 $2" in
        'show -s') if [[ "$3" == '--format=%P' ]]; then echo parent; else echo "$SUBJECT"; fi ;;
        'diff --name-only') echo "$FILES" ;;
        *) return 1 ;;
      esac
    }
    ${job.steps.find(step => step.id === 'request').run}
    cat output
  `, {
    BEFORE: 'parent', GITHUB_SHA: 'tested', LATEST: 'tested', GITHUB_REPOSITORY: 'example/app',
    FILES: '.github/release-request', VALUE: '2.1.5', SUBJECT: 'chore(release): request 2.1.5',
    ...overrides,
  })
  expect(validate()).toEqual({code: 0, output: 'value=2.1.5'})
  expect(validate({VALUE: 'check', SUBJECT: 'chore(release): request check'}).output).toBe('value=check')
  expect(validate({VALUE: 'resume-play-2.11.0', SUBJECT: 'chore(release): request resume-play-2.11.0'}))
    .toEqual({code: 0, output: 'value=resume-play-2.11.0'})
  for (const invalid of [{BEFORE: 'other'}, {LATEST: 'newer'}, {SUBJECT: 'fix: update'},
    {VALUE: 'resume-play-2.11.1', SUBJECT: 'chore(release): request resume-play-2.11.1'},
    {FILES: '.github/release-request\nREADME.md'}, {VALUE: '2.1.5\nother=1'}]) {
    expect(validate(invalid).code).not.toBe(0)
  }
})

test('the isolated dispatch job uses a temporary token and check cannot deploy', () => {
  const {check, dispatch} = workflow('release-request')
  expect(check.if).toBe("github.event_name == 'workflow_dispatch'")
  expect(check.permissions).toEqual({})
  expect(dispatch.needs).toBe('request')
  expect(dispatch.permissions).toEqual({actions: 'write'})
  expect(dispatch.steps).toHaveLength(1)
  expect(dispatch.steps[0].env.GH_TOKEN).toBe('${{ github.token }}')
  const run = (request, token = 'fixture') => shell('gh() { echo "$*"; }\n' + dispatch.steps[0].run, {
    GITHUB_REPOSITORY: 'example/app', GITHUB_SHA: 'tested', REQUEST: request, GH_TOKEN: token,
  })
  const base = 'api --method POST repos/example/app/actions/workflows/'
  expect(run('check')).toEqual({code: 0, output: base + 'release-request.yml/dispatches -f ref=main'})
  expect(run('resume-play-2.11.0')).toEqual({code: 0, output: base +
    'release.yml/dispatches -f ref=main -f inputs[version]=2.11.0 -f inputs[expected_sha]=tested -f inputs[resume_play]=true'})
  expect(run('resume-play-2.11.1').code).not.toBe(0)
  expect(run('2.1.5')).toEqual({code: 0, output: base +
    'release.yml/dispatches -f ref=main -f inputs[version]=2.1.5 -f inputs[expected_sha]=tested'})
  expect(run('2.1.5', '').code).not.toBe(0)
  expect(run('').code).not.toBe(0)
  const validate = release['generate-image-changelog'].steps.find(step => step.name === 'Check release version')
  expect(validate.env.EXPECTED_SHA).toBe('${{ inputs.expected_sha }}')
  const verify = sha => shell('git() { echo ""; }\n' + validate.run, {
    GITHUB_REF: 'refs/heads/main', VERSION: '2.1.5', EXPECTED_SHA: 'tested', GITHUB_SHA: sha,
  }).code
  expect(verify('tested')).toBe(0)
  expect(verify('other')).not.toBe(0)
})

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

test('Play defers review by default and passes through an explicit choice', () => {
  const dispatch = config('release').on.workflow_dispatch.inputs
  const call = config('app-deploy').on.workflow_call.inputs
  for (const inputs of [dispatch, call]) {
    expect(inputs.play_changes_not_sent_for_review).toMatchObject({
      type: 'boolean', default: true,
    })
  }
  const choice = '${{ inputs.play_changes_not_sent_for_review }}'
  expect(release['deploy-app'].with.play_changes_not_sent_for_review).toBe(choice)
  const steps = workflow('app-deploy').deploy.steps
  const upload = steps.findIndex(step => step.uses?.startsWith('r0adkll/upload-google-play@'))
  expect(upload).toBeGreaterThan(0)
  expect(steps[upload].with.changesNotSentForReview).toBe(choice)
  const notice = steps.findIndex(step => step.run?.includes('GITHUB_STEP_SUMMARY'))
  expect(notice).toBeGreaterThan(upload)
  expect(steps[notice].if).toBe('inputs.play_changes_not_sent_for_review')
  const summary = shell(`
    GITHUB_STEP_SUMMARY=$(mktemp)
    trap 'unlink "$GITHUB_STEP_SUMMARY"' EXIT
    ${steps[notice].run}
    cat "$GITHUB_STEP_SUMMARY"
  `, {VERSION: '2.11.0'})
  expect(summary.code).toBe(0)
  expect(summary.output).toContain('Android 2.11.0 · test interne')
  expect(summary.output).toContain('Vue d’ensemble de la publication')
})

test('release versions must exceed both the Play history and the latest stable tag', () => {
  const script = release['generate-image-changelog'].steps.find(step => step.name === 'Check release version').run
  const verify = (version, latest = '2.1.2', branch = 'main') => shell(
    'git() { if [[ "$1" == tag ]]; then echo "$LATEST"; else echo "$3"; fi; }\n' + script,
    {GITHUB_REF: 'refs/heads/' + branch, GITHUB_SHA: 'tested', VERSION: version, LATEST: latest},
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

test('a higher version cannot republish an unchanged packages tree, even after a release request', () => {
  const script = release['generate-image-changelog'].steps.find(step => step.name === 'Check release version').run
  const verify = (sha, tree) => shell(`
    git() {
      case "$*" in
        'tag --list') printf '%s\\n' 2.1.8 2.1.9 2.2.0-beta ;;
        'rev-parse --verify refs/tags/2.1.9:packages'|'rev-parse --verify original:packages') echo old ;;
        'rev-parse --verify candidate:packages') echo "$TREE" ;;
        *) return 1 ;;
      esac
    }
    ${script}
  `, {GITHUB_REF: 'refs/heads/main', VERSION: '2.2.0', GITHUB_SHA: sha, TREE: tree})
  expect(verify('original', 'old').code).not.toBe(0)
  expect(verify('candidate', 'old').output).toContain('identiques à la version 2.1.9')
  expect(verify('candidate', 'old').code).not.toBe(0)
  expect(verify('unknown', 'old').code).not.toBe(0)
  expect(verify('candidate', 'new').code).toBe(0)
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
