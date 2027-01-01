import {expect, test} from 'bun:test'
import {createHash} from 'node:crypto'
import {recover} from '../../.github/scripts/play-recovery.mjs'

const bundle = Buffer.from('signed bundle fixture')
const candidate = {
  bundle,
  notes: [{language: 'fr-FR', text: 'Une note de version.'}],
  code: 2011000,
  sha256: createHash('sha256').update(bundle).digest('hex'),
  version: '2.11.0',
}
const matching = {versionCode: candidate.code, sha256: candidate.sha256}
const published = 'RELEASE_LIFECYCLE_STATE_PUBLISHED'
const pending = 'RELEASE_LIFECYCLE_STATE_NOT_SENT_FOR_REVIEW'
const reviewing = 'RELEASE_LIFECYCLE_STATE_IN_REVIEW'
const upload = 'POST /edits/E/bundles?uploadType=media'
const update = 'PUT /edits/E/tracks/internal'
const commit = 'POST /edits/E:commit?changesNotSentForReview=true&changesInReviewBehavior=ERROR_IF_IN_REVIEW'
const discard = 'DELETE /edits/E'

function release(state, code = candidate.code) {
  return {track: 'internal', activeArtifacts: [{versionCode: code}], releaseLifecycleState: state}
}

// Keep the published track separate from the open edit. Only a successful
// commit may change what subsequent reads report.
function play({
  current = [], bundles = [], uploaded = matching, commitError, result = pending,
  active = {status: 'completed', versionCodes: ['2010000']},
} = {}) {
  const calls = []
  let committed = false
  const api = async (method, path, body) => {
    const request = method + ' ' + path
    calls.push({request, body})
    switch (request) {
      case 'GET /tracks/internal/releases':
        return {releases: committed && result ? [release(result)] : current}
      case 'POST /edits':
        return {id: 'E'}
      case 'GET /edits/E/tracks/internal':
        return {track: 'internal', releases: [active]}
      case 'GET /edits/E/bundles':
        return {bundles}
      case upload:
        return uploaded
      case update:
        return body
      case commit:
        if (commitError) throw commitError
        committed = true
        return {id: 'E'}
      case discard:
        return {}
      default:
        throw new Error('Unexpected Play request: ' + request)
    }
  }
  return {
    run: () => recover(api, candidate, async () => {}),
    writes: () => calls.map(c => c.request).filter(r => !r.startsWith('GET ')),
    body: request => calls.find(c => c.request === request)?.body,
  }
}

test('a missing bundle is uploaded once to the internal track and left pending review', async () => {
  const service = play({current: [release(published, 2010000)]})
  expect(await service.run()).toBe(pending)
  expect(service.writes()).toEqual(['POST /edits', upload, update, commit])
  expect(service.body(upload)).toEqual(bundle)
  expect(service.body(update)).toEqual({
    track: 'internal',
    releases: [{
      name: candidate.version, versionCodes: [String(candidate.code)],
      releaseNotes: candidate.notes, status: 'completed',
    }],
  })
})

test('a matching signed bundle is reused and the actual final track state is reported', async () => {
  const service = play({bundles: [matching], result: published})
  expect(await service.run()).toBe(published)
  expect(service.writes()).toEqual(['POST /edits', update, commit])
})

for (const state of [published, pending]) {
  test('an existing internal release is left untouched in ' + state, async () => {
    const service = play({current: [release(state)]})
    expect(await service.run()).toBe(state)
    expect(service.writes()).toEqual([])
  })
}

test('a newer internal release cannot be overwritten', async () => {
  const service = play({current: [release(published, candidate.code + 1)]})
  await expect(service.run()).rejects.toThrow('Newer version')
  expect(service.writes()).toEqual([])
})

test('changes already in review are never replaced', async () => {
  const service = play({current: [release(reviewing, candidate.code - 1)]})
  await expect(service.run()).rejects.toThrow('Another internal release')
  expect(service.writes()).toEqual([])
})

test('a concurrent update between the preflight and the edit blocks the upload', async () => {
  const service = play({active: {status: 'completed', versionCodes: [String(candidate.code)]}})
  await expect(service.run()).rejects.toThrow('Internal track changed')
  expect(service.writes()).toEqual(['POST /edits', discard])
})

test('the same version code with a different digest cannot be reused or reuploaded', async () => {
  const service = play({bundles: [{...matching, sha256: '0'.repeat(64)}]})
  await expect(service.run()).rejects.toThrow('digest mismatch')
  expect(service.writes()).toEqual(['POST /edits', discard])
})

test('a mismatched upload is discarded before changing the internal track', async () => {
  const service = play({uploaded: {...matching, versionCode: candidate.code - 1}})
  await expect(service.run()).rejects.toThrow('version or digest mismatch')
  expect(service.writes()).toEqual(['POST /edits', upload, discard])
})

test('a rejected commit discards the edit and never falls back to automatic submission', async () => {
  const service = play({bundles: [matching], commitError: new Error('review conflict')})
  await expect(service.run()).rejects.toThrow('review conflict')
  expect(service.writes()).toEqual(['POST /edits', update, commit, discard])
})

test('an accepted commit without visible status is neither deleted nor resubmitted', async () => {
  const service = play({bundles: [matching], result: null})
  await expect(service.run()).rejects.toThrow('status not visible')
  expect(service.writes()).toEqual(['POST /edits', update, commit])
})
