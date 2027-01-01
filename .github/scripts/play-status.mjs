import {sign} from 'node:crypto'
import {appendFileSync, readFileSync} from 'node:fs'
import {setTimeout as wait} from 'node:timers/promises'
import {pathToFileURL} from 'node:url'

const endpoint = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.hollybike.hollybike/tracks/internal/releases'
const messages = {
  PUBLISHED: 'Google Play confirme la publication sur la piste interne.',
  IN_REVIEW: 'Google examine cette version.',
  QUEUED: 'Google a placé cette version en file d’attente.',
  APPROVED_NOT_PUBLISHED: 'Version approuvée. La publication manuelle reste à faire.',
  NOT_APPROVED: 'Version refusée. Consulter le motif dans Play Console.',
  NOT_SENT_FOR_REVIEW: 'Vérifier les changements dans [Vue d’ensemble de la publication](https://play.google.com/console/) avant de les envoyer pour examen.',
  DRAFT: 'Cette version est encore un brouillon.',
}

// An accepted upload or a completed rollout alone does not establish availability.
export async function report(version, getReleases, delay = wait) {
  if (!/^\d{1,4}\.\d{1,3}\.\d{1,3}$/.test(version)) throw new Error('Invalid version')
  const [major, minor, patch] = version.split('.').map(Number)
  const code = major * 1000000 + minor * 1000 + patch
  const heading = '### Android ' + version + ' · test interne · ' + code + '\n\n'
  for (const ms of [0, 5000, 15000]) {
    if (ms) await delay(ms)
    const {releases = []} = await getReleases()
    const target = releases.find(r => r.track === 'internal' &&
      r.activeArtifacts?.some(a => Number(a.versionCode) === code))
    const state = target?.releaseLifecycleState
    const key = /^RELEASE_LIFECYCLE_STATE_([A-Z_]+)$/.exec(state)?.[1]
    if (Object.hasOwn(messages, key)) {
      return heading + messages[key] + ' `' + state + '`'
    }
  }
  return heading + 'Dépôt accepté. Statut de publication non confirmé par Google Play.'
}

// Use the temporary account file already provisioned by app-deploy. No Play edit is opened.
async function reader(file) {
  const {client_email, private_key} = JSON.parse(readFileSync(file, 'utf8'))
  const aud = 'https://oauth2.googleapis.com/token'
  const iat = Math.floor(Date.now() / 1000)
  const encode = obj => Buffer.from(JSON.stringify(obj)).toString('base64url')
  const claims = {
    iss: client_email, aud, iat, exp: iat + 300,
    scope: 'https://www.googleapis.com/auth/androidpublisher',
  }
  const unsigned = encode({alg: 'RS256', typ: 'JWT'}) + '.' + encode(claims)
  const signature = sign('RSA-SHA256', Buffer.from(unsigned), private_key)
  const response = await fetch(aud, {
    method: 'POST', redirect: 'error', signal: AbortSignal.timeout(15000),
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: unsigned + '.' + signature.toString('base64url'),
    }),
  })
  if (!response.ok) throw new Error('Authorization failed')
  const {access_token} = await response.json()
  if (!access_token) throw new Error('Missing access token')
  return async () => {
    const result = await fetch(endpoint, {
      method: 'GET', redirect: 'error', signal: AbortSignal.timeout(15000),
      headers: {authorization: 'Bearer ' + access_token},
    })
    if (!result.ok) throw new Error('Status unavailable')
    return result.json()
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  // A read failure after an accepted edit must never trigger another upload.
  let summary
  try {
    const getReleases = await reader(process.env.RUNNER_TEMP + '/hollybike-play.json')
    summary = await report(process.env.VERSION, getReleases)
  } catch {
    summary = '### Test interne Android\n\nDépôt accepté. Statut de publication non confirmé, lecture Google Play indisponible.'
  }
  if (!summary.includes('`RELEASE_LIFECYCLE_STATE_PUBLISHED`')) {
    console.log('::warning::Publication sur la piste interne non confirmée. Voir le résumé de la livraison.')
  }
  console.log(summary)
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, summary + '\n')
}
