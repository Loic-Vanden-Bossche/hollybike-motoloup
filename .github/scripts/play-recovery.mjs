// Resume a verified release on the internal track. Do not retry a rejected
// commit with different review settings or replace a release already in review.
import {createHash, sign} from 'node:crypto'
import {readFileSync} from 'node:fs'
import {setTimeout as wait} from 'node:timers/promises'
import {pathToFileURL} from 'node:url'

const published = 'RELEASE_LIFECYCLE_STATE_PUBLISHED'
const app = 'com.hollybike.hollybike'

class PlayError extends Error {}

async function status(api, code) {
  const {releases = []} = await api('GET', '/tracks/internal/releases')
  for (const r of releases) {
    if (/^RELEASE_LIFECYCLE_STATE_[A-Z_]+$/.test(r.releaseLifecycleState)) {
      const codes = (r.activeArtifacts || []).map(a => Number(a.versionCode)).filter(Number.isInteger)
      console.log('Google Play track snapshot', codes.join(','), r.releaseLifecycleState)
    }
  }
  const matches = r => r.activeArtifacts?.some(a => Number(a.versionCode) === code)
  const target = releases.find(matches)
  if (target) return target.releaseLifecycleState
  for (const r of releases) {
    if (r.activeArtifacts?.some(a => Number(a.versionCode) > code)) {
      throw new PlayError('Newer version on internal track')
    }
    if (r.releaseLifecycleState !== published) {
      throw new PlayError('Another internal release needs attention')
    }
  }
}

function verifyBundle(result, code, sha256) {
  if (Number(result.versionCode) !== code || result.sha256 !== sha256) {
    throw new PlayError('Play bundle version or digest mismatch')
  }
}

export async function recover(api, {bundle, notes, code, sha256, version}, delay = wait) {
  const current = await status(api, code)
  if (current) return current
  const {id} = await api('POST', '/edits', {})
  if (!id || !/^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$/.test(id)) throw new PlayError('Invalid edit ID')
  const edit = '/edits/' + id
  let committed = false
  try {
    const track = await api('GET', edit + '/tracks/internal')
    if (track.track !== 'internal' || (track.releases || []).some(r =>
      r.status !== 'completed' || r.versionCodes?.some(n => Number(n) >= code))) {
      throw new PlayError('Internal track changed or already contains this version')
    }
    const {bundles = []} = await api('GET', edit + '/bundles')
    const existing = bundles.find(b => Number(b.versionCode) === code)
    const uploaded = existing ?? await api('POST', edit + '/bundles?uploadType=media', bundle)
    verifyBundle(uploaded, code, sha256)
    const release = {name: version, versionCodes: [String(code)], status: 'completed', releaseNotes: notes}
    await api('PUT', edit + '/tracks/internal', {track: 'internal', releases: [release]})
    await api('POST', edit + ':commit?changesNotSentForReview=true&changesInReviewBehavior=ERROR_IF_IN_REVIEW')
    committed = true
    console.log('Google Play accepted the internal edit.')
  } finally {
    if (!committed) await api('DELETE', edit).catch(() => {})
  }
  for (const ms of [0, 5000, 15000, 30000]) {
    await delay(ms)
    const state = await status(api, code)
    if (state) return state
  }
  throw new PlayError('Commit accepted, release status not visible yet. Verify before retrying.')
}

// Keep the service account and its short-lived bearer token in this process.
async function publisher() {
  const credentials = JSON.parse(Buffer.from(process.env.PLAY_ACCOUNT, 'base64').toString('utf8'))
  delete process.env.PLAY_ACCOUNT
  const tokenUrl = 'https://oauth2.googleapis.com/token'
  const now = Math.floor(Date.now() / 1000)
  const encode = obj => Buffer.from(JSON.stringify(obj)).toString('base64url')
  const claims = {
    iss: credentials.client_email, aud: tokenUrl, iat: now, exp: now + 900,
    scope: 'https://www.googleapis.com/auth/androidpublisher',
  }
  const unsigned = encode({alg: 'RS256', typ: 'JWT'}) + '.' + encode(claims)
  const signature = sign('RSA-SHA256', Buffer.from(unsigned), credentials.private_key)
  const token = await fetch(tokenUrl, {
    method: 'POST', redirect: 'error', signal: AbortSignal.timeout(30000),
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: unsigned + '.' + signature.toString('base64url'),
    }),
  })
  if (!token.ok) throw new PlayError('Google authorization failed: HTTP ' + token.status)
  const {access_token: accessToken} = await token.json()
  if (!accessToken) throw new PlayError('Missing Google access token')
  return async (method, path, body) => {
    const upload = Buffer.isBuffer(body)
    const host = 'https://androidpublisher.googleapis.com' + (upload ? '/upload' : '')
    const response = await fetch(host + '/androidpublisher/v3/applications/' + app + path, {
      method, redirect: 'error', signal: AbortSignal.timeout(240000),
      headers: {
        authorization: 'Bearer ' + accessToken,
        'content-type': upload ? 'application/octet-stream' : 'application/json',
      },
      body: upload ? body : JSON.stringify(body),
    })
    if (!response.ok) {
      const {error} = await response.json().catch(() => ({}))
      const reason = error?.errors?.[0]?.reason || error?.status || ''
      const safe = /^[a-zA-Z0-9_-]{1,80}$/.test(reason) ? reason : ''
      const hint = ['changesNotSentForReview', 'already been used', 'currently in review',
        'cannot be sent for review automatically', 'may not be set', 'permission denied',
        'not found', 'invalid value', 'already exists', 'not allowed']
        .filter(term => error?.message?.toLowerCase().includes(term.toLowerCase()))
      throw new PlayError(method + ' ' + path.replace(/edits\/[^/:?]+/, 'edits/*') +
        ' HTTP ' + response.status + ' ' + safe + ' ' + hint.join(', '))
    }
    return response.status === 204 ? {} : response.json()
  }
}

async function main() {
  const version = '2.11.0'
  const code = 2011000
  const sha256 = '62bf013019727999d930001a6950c7780fba988c1c2c909a4dc016e98fbc9939'
  const bundle = readFileSync(process.env.AAB_PATH)
  if (createHash('sha256').update(bundle).digest('hex') !== sha256) {
    throw new PlayError('Unexpected signed bundle')
  }
  const notes = ['fr-FR', 'en-US'].map(language => ({
    language, text: readFileSync('.github/play/' + version + '/' + language + '.txt', 'utf8').trim(),
  }))
  const state = await recover(await publisher(), {bundle, code, version, notes, sha256})
  if (!/^RELEASE_LIFECYCLE_STATE_[A-Z_]+$/.test(state)) throw new PlayError('Unknown Play status')
  console.log('Google Play internal ' + code + ' ' + state)
  if (state !== published) console.log('::warning::Availability to testers not confirmed.')
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch(error => {
    console.error('::error::' + (error instanceof PlayError ? error.message : 'Play recovery failed'))
    process.exitCode = 1
  })
}
