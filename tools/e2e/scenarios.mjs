import assert from 'node:assert/strict'

export async function runScenarios(origin, { prepareRide = false, mailbox, web } = {}) {
  assert.match(origin, /^http:\/\/127\.0\.0\.1:1808[78]$/)
  const suffix = Date.now().toString(36)
  const memberEmail = 'rider-' + suffix + '@example.invalid'
  const now = new Date()
  const date = minutes => new Date(+now + 60000 * minutes).toISOString()
  let passed = 0

  async function request(method, path, token, body, expected) {
    const headers = {}
    if (token) headers.Authorization = 'Bearer ' + token
    if (body && !(body instanceof FormData)) {
      headers['Content-Type'] = 'application/json'
      body = JSON.stringify(body)
    }
    const response = await fetch(origin + '/api' + path, {
      method, headers, body, redirect: 'error', signal: AbortSignal.timeout(30000),
    })
    const text = await response.text()
    assert.ok(expected ? expected.includes(response.status) : response.ok,
      method + ' ' + path + ' returned ' + response.status)
    console.log(++passed, method, path, response.status)
    if (text && response.headers.get('content-type')?.includes('json')) return JSON.parse(text)
    return text
  }

  function photo(key) {
    const data = new FormData()
    data.set(key, Bun.file(import.meta.dir + '/../../packages/backend/src/test/resources/profile.jpg'), 'fixture.jpg')
    return data
  }

  const login = async (email, password) => {
    const credentials = await request('POST', '/auth/login', null, {email, password})
    assert.ok(credentials.token && credentials.refresh_token)
    return credentials.token
  }
  async function subscribe(eventId, token, allowed) {
    const channel = '/event/' + eventId
    const socket = new WebSocket(origin.replace('http:', 'ws:') + '/api/connect')
    try {
      await new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(Error('Subscription timed out')), 10000)
        socket.onopen = () => socket.send(JSON.stringify({channel, data: {type: 'subscribe', token}}))
        socket.onerror = () => reject(Error('WebSocket connection failed'))
        socket.onmessage = ({data}) => {
          clearTimeout(timer)
          try {
            const message = JSON.parse(data)
            assert.equal(message.channel, channel)
            assert.equal(message.data.type, 'subscribed')
            assert.equal(message.data.subscribed, allowed)
            socket.onmessage = null
            resolve()
          } catch (error) { reject(error) }
        }
      })
      return socket
    } catch (error) {
      socket.close()
      throw error
    }
  }

  const admin = await login('admin1@hollybike.chbrx.com', 'test')
  if (prepareRide) {
    const ride = await request('POST', '/events', admin, {
      name: 'Test GPS Android', start_date: date(0.5), end_date: date(60),
    })
    await request('PATCH', '/events/' + ride.id + '/schedule', admin)
    const observer = await subscribe(ride.id, admin, true)
    let points = 0, stopped = false
    observer.onmessage = ({data}) => {
      const position = JSON.parse(data).data
      if (position.type === 'stop-receive-user-position') stopped = true
      if (position.type === 'receive-user-position' && Math.abs(position.latitude - 45.192) < 0.01) points++
    }
    return {rideId: ride.id, observer, count: () => points, stopped: () => stopped}
  }
  const invitation = await request('POST', '/invitation', admin, {role: 'User', maxUses: 1, label: suffix, expiration: date(60)})
  async function emailLink(subject) {
    for (let attempt = 0; attempt < 30; attempt++) {
      const {messages} = await (await fetch(mailbox + '/api/v1/messages')).json()
      const row = messages.find(m => m.To[0].Address === memberEmail && m.Subject.includes(subject))
      if (row) {
        const {HTML} = await (await fetch(mailbox + '/api/v1/message/' + row.ID)).json()
        return new URL(HTML.match(/href="([^"]+)"/)[1].replaceAll('&amp;', '&'))
      }
      await Bun.sleep(300)
    }
    throw Error('Missing local email: ' + subject)
  }
  await request('POST', '/invitation/' + invitation.id + '/send-mail', admin, {dest: memberEmail})
  const link = await emailLink('inscription')
  assert.equal(link.href, new URL(invitation.link).href)
  const {association, role, verify, host} = Object.fromEntries(link.searchParams)
  assert.equal(host, origin)
  const account = {username: 'rider' + suffix, email: memberEmail, password: 'Test1234',
    association: Number(association), role, invitation: invitation.id, verify}
  await request('POST', '/auth/signin', null, account)
  const member = await login(memberEmail, account.password)
  const profile = await request('GET', '/users/me', member)
  assert.equal(profile.email, memberEmail)
  const columns = await request('GET', '/user-journeys/user/' + profile.id + '/meta-data', admin)
  assert.ok(columns.avg_speed && columns.total_distance)
  const session = await request('POST', '/auth/login', null, {email: memberEmail, password: account.password})
  const refreshed = await request('PATCH', '/auth/refresh', null, {
    device: session.deviceId, token: session.refresh_token,
  })
  assert.ok(refreshed.token && refreshed.refresh_token !== session.refresh_token)
  assert.equal((await request('GET', '/users/me', refreshed.token)).id, profile.id)
  await request('POST', '/users/me/profile-picture', member, photo('image'))
  const create = async name => request('POST', '/events', admin, {
    name: name + ' ' + suffix, start_date: date(1440), end_date: date(1620),
  })
  const event = await create('Sortie')
  const base = '/events/' + event.id
  assert.equal(event.status, 'Pending')
  await request('PATCH', base + '/image', admin, photo('image'))
  const journey = await request('POST', '/journeys', admin, {name: 'Alpes ' + suffix})
  const gpx = new FormData()
  gpx.set('file', new Blob(['<?xml version="1.0"?><gpx version="1.1" creator="HollyBike" xmlns="http://www.topografix.com/GPX/1/1"><trk><trkseg><trkpt lat="45.19" lon="5.72"/><trkpt lat="45.20" lon="5.73"/><trkpt lat="45.21" lon="5.74"/></trkseg></trk></gpx>'], {type: 'application/gpx+xml'}), 'ride.gpx')
  const uploaded = await request('POST', '/journeys/' + journey.id + '/file', admin, gpx)
  assert.ok(uploaded.file)
  const steps = await request('POST', base + '/journey-steps', admin, {journey_id: journey.id, name: 'Départ'})
  assert.equal(steps.journey_steps.length, 1)
  await request('PATCH', base + '/schedule', admin)
  assert.equal((await request('GET', base, member)).status, 'Scheduled')
  await request('POST', base + '/participations', member)
  const live = await subscribe(event.id, member, true)
  live.close()
  await request('DELETE', base + '/participations', member)
  const left = await subscribe(event.id, member, false)
  left.close()
  console.log('PASS WebSocket participant access and denial after withdrawal')
  await request('POST', base + '/participations', member)
  await request('PATCH', base + '/participations/' + profile.id + '/promote', admin)
  await request('PATCH', base + '/participations/' + profile.id + '/demote', admin)
  const gallery = await request('POST', base + '/images', member, photo('images'))
  assert.equal(gallery.length, 1)
  await request('GET', '/events/images/' + gallery[0].id, member)
  const otherClub = await login('admin2@hollybike.chbrx.com', 'test')
  const outsider = await subscribe(event.id, otherClub, false)
  outsider.close()
  const report = {kind: 'photo', target: gallery[0].id, reason: 'privacy'}
  await request('POST', '/reports', otherClub, report, [404])
  await request('POST', '/reports', admin, report, [202])
  await request('POST', '/reports', admin, report, [202])
  await request('GET', '/reports', member, undefined, [403])
  const entries = (await request('GET', '/reports', admin)).filter(r => r.kind === 'photo' && r.target === report.target)
  assert.equal(entries.length, 1)
  assert.ok(entries[0].preview && !('reporter' in entries[0]))
  const item = '/reports/' + entries[0].id
  assert.ok(!(await request('GET', '/reports', otherClub)).some(r => r.id === entries[0].id))
  await request('DELETE', item + '/photo', otherClub, undefined, [404])
  await request('DELETE', item + '/photo', admin, undefined, [204])
  await request('GET', '/events/images/' + gallery[0].id, member, undefined, [404])
  for (const [kind, target] of [['user', event.owner.id], ['event', event.id]]) {
    await request('POST', '/reports', member, {kind, target, reason: 'spam'}, [202])
    const record = (await request('GET', '/reports', admin)).find(r => r.target === target && r.kind === kind)
    assert.ok(record)
    await request('DELETE', '/reports/' + record.id, admin, undefined, [204])
  }
  const expense = await request('POST', '/expenses', admin, {
    name: 'Carburant', amount: 1250, date: date(0), event: event.id,
  })
  await request('PUT', '/expenses/' + expense.id + '/proof', admin, photo('proof'))
  const csv = await request('GET', base + '/expenses/report', admin)
  assert.match(csv, /Carburant/)
  await request('DELETE', '/expenses/' + expense.id, admin)
  await request('PATCH', base + '/cancel', admin)
  assert.equal((await request('GET', base, admin)).status, 'Cancelled')
  const draft = await create('Brouillon')
  await request('DELETE', '/events/' + draft.id, admin)
  const change = '/users/password/' + memberEmail
  await request('POST', change + '/send')
  const reset = await emailLink('mot de passe')
  assert.equal(reset.origin + reset.pathname, origin + '/change-password')
  assert.equal(reset.searchParams.get('user'), memberEmail)
  const updated = 'TestNext1234'
  await request('PUT', change, null, {new_password: updated, new_password_confirmation: updated,
    token: reset.searchParams.get('token'), expire: Number(reset.searchParams.get('expire'))})
  await request('POST', '/auth/login', null, {email: memberEmail, password: account.password}, [401, 403, 404])
  const current = await login(memberEmail, updated)
  await request('DELETE', '/users/me', current, undefined, [204])
  await request('POST', '/auth/login', null, {email: memberEmail, password: updated}, [404])
  if (web) {
    const invite = await request('POST', '/invitation', admin, {
      role: 'User', maxUses: 2, label: 'web-' + suffix, expiration: date(90),
    })
    const extra = {...account, invitation: invite.id, verify: new URL(invite.link).searchParams.get('verify'),
      email: 'web-' + memberEmail, username: 'web' + suffix}
    await request('POST', '/auth/signin', null, extra)
    const reader = await login(extra.email, extra.password)
    await request('POST', '/reports', reader, {kind: 'event', target: event.id, reason: 'privacy'}, [202])
    await web(extra)
    await request('POST', '/auth/login', null, {email: extra.email, password: extra.password}, [404])
  }
  console.log('PASS', passed, 'HTTP exchanges')
}
