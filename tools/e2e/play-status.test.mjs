import {expect, test} from 'bun:test'
import {report} from '../../.github/scripts/play-status.mjs'

const version = '2.11.0'
const published = 'RELEASE_LIFECYCLE_STATE_PUBLISHED'
const pending = 'RELEASE_LIFECYCLE_STATE_NOT_SENT_FOR_REVIEW'
const reviewing = 'RELEASE_LIFECYCLE_STATE_IN_REVIEW'
const overview = 'Vue d’ensemble de la publication'
const noWait = async () => {}

function release(state, code = 2011000, track = 'internal') {
  return {track, activeArtifacts: [{versionCode: code}], releaseLifecycleState: state}
}

for (const [state, message] of [
  [published, 'Google Play confirme la publication'],
  [pending, overview],
  [reviewing, 'Google examine cette version'],
]) {
  test('internal track report preserves ' + state, async () => {
    const text = await report(version, async () => ({releases: [release(state)]}), noWait)
    expect(text).toContain('Android 2.11.0 · test interne · 2011000')
    expect(text).toContain(message)
    expect(text).toContain('`' + state + '`')
    expect(text.includes(overview)).toBe(state === pending)
    expect(text.includes(published)).toBe(state === published)
  })
}

test('a previous internal release and the same code on another track cannot confirm publication', async () => {
  let attempts = 0
  const text = await report(version, async () => {
    attempts++
    return {releases: [release(published, 2010000), release(published, 2011000, 'production')]}
  }, noWait)
  expect(attempts).toBe(3)
  expect(text).toContain('non confirmé')
  expect(text).not.toContain(published)
  expect(text).not.toContain(overview)
})

test('a delayed internal publication is detected on the next read', async () => {
  let attempts = 0, waited = false
  const text = await report(version, async () => {
    attempts++
    return {releases: [release(published, waited ? 2011000 : 2010000)]}
  }, async () => { if (attempts === 1) waited = true })
  expect(attempts).toBe(2)
  expect(text).toContain(published)
  expect(text).not.toContain(overview)
})
