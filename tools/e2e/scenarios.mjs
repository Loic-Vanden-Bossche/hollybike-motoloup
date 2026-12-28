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
  const link = await emailLink('Invitation')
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
  // In test mode a GPX upload must never queue a remote lookup or leave a pending poll.
  await request('GET', '/journeys/' + journey.id + '/positions', admin, undefined, [410])
  const steps = await request('POST', base + '/journey-steps', admin, {journey_id: journey.id, name: 'Départ'})
  assert.equal(steps.journey_steps.length, 1)
  await request('POST', base + '/journey-steps', admin, {journey_id: journey.id}, [409])
  const routes = [journey.id]
  for (const name of ['Col', 'Retour']) {
    const next = await request('POST', '/journeys', admin, {name: name + ' ' + suffix})
    await request('POST', '/journeys/' + next.id + '/file', admin, gpx)
    await request('POST', base + '/journey-steps', admin, {journey_id: next.id, name})
    routes.push(next.id)
  }
  const itinerary = await request('GET', base + '/journey-steps', admin)
  assert.deepEqual(itinerary.journey_steps.map(s => s.journey_id), routes)
  const second = itinerary.journey_steps[1].id
  await request('PATCH', base + '/journey-steps/' + second, admin, {name: 'Sommet'})
  await request('PATCH', base + '/journey-steps/' + second + '/current', admin)
  const details = await request('GET', base + '/details', admin)
  assert.equal(details.current_step_id, second)
  assert.equal(details.journey_steps[1].name, 'Sommet')
  const edit = {name: 'Sortie, Alpes ' + suffix, start_date: date(1440), end_date: date(1620), budget: 4550}
  await request('PUT', base, admin, {...edit, budget: -1}, [400])
  await request('PUT', base, admin, {...edit, pauses: {[second]: [0, 361, 0]}}, [400])
  await request('PUT', base, admin, {...edit, revision: 1}, [400])
  await request('PUT', base, admin, {...edit, pauses: {[second]: [0, 20, 0]}})
  const saved = await request('GET', base, admin)
  assert.equal(saved.budget, 4550)
  assert.equal(Date.parse(saved.start_date_time), Date.parse(edit.start_date))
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
  const memberStats = await request('GET', base + '/summary', member)
  assert.equal(memberStats.photos, 1)
  assert.equal(memberStats.steps, 3)
  assert.equal(memberStats.participants, 2)
  assert.ok(memberStats.plannedMeters > 0)
  assert.ok(memberStats.finances == null)
  assert.ok((await request('GET', base, member)).budget == null)
  await request('GET', '/events/images/' + gallery[0].id, member)
  const otherClub = await login('admin2@hollybike.chbrx.com', 'test')
  await request('GET', base + '/summary', otherClub, undefined, [404])
  const outsider = await subscribe(event.id, otherClub, false)
  outsider.close()
  const report = {kind: 'photo', target: gallery[0].id, reason: 'privacy'}
  const outsiderProfile = await request('GET', '/users/me', otherClub)
  await request('POST', base + '/participations/add-users', admin, {userIds: [outsiderProfile.id]}, [403])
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
    name: 'Carburant, "Été"', description: 'Ligne 1\nLigne 2', amount: 1250, date: date(0), event: event.id,
  })
  await request('PATCH', '/expenses/' + expense.id, admin, {amount: -5}, [400])
  await request('PUT', '/expenses/' + expense.id + '/proof', admin, photo('proof'))
  const csv = await request('GET', base + '/expenses/report', admin)
  const clubCsv = await request('GET', '/associations/' + saved.association.id + '/expenses', admin)
  for (const report of [csv, clubCsv]) {
    assert.ok(report.includes('"Carburant, ""Été"""'))
    assert.ok(report.includes('"Ligne 1\nLigne 2",1250,'))
  }
  assert.ok(clubCsv.includes('"' + edit.name + '"'))
  const yearCsv = await request('GET', '/associations/' + saved.association.id + '/expenses/year/' + now.getUTCFullYear(), admin)
  assert.ok(yearCsv.includes('"' + edit.name + '"'))
  const summary = await request('GET', base + '/summary', admin)
  assert.equal(summary.finances.budget, 4550)
  assert.equal(summary.finances.spent, 1250)
  await request('DELETE', '/expenses/' + expense.id, admin)
  await request('PATCH', base + '/cancel', admin)
  assert.equal((await request('GET', base, admin)).status, 'Cancelled')
  await request('PATCH', base + '/schedule', admin)
  const restored = await request('GET', base + '/details', member)
  assert.equal(restored.event.status, 'Scheduled')
  assert.equal(restored.callerParticipation.userId, profile.id)
  await request('GET', base + '/participations/candidates/meta-data', admin)
  await request('DELETE', '/journeys/' + routes[0], admin, undefined, [403])
  const memberList = await request('GET', '/events/participating', member)
  const preview = memberList.data.find(e => e.id === event.id)
  assert.ok(preview && preview.budget == null)
  await request('PUT', base, admin, {...edit, start_date: date(-10), end_date: date(60)})
  assert.equal((await request('GET', base, member)).status, 'Now')
  const rider = await subscribe(event.id, member, true)
  const viewer = await subscribe(event.id, admin, true)
  const joinedAt = Date.parse(restored.callerParticipation.joinedDateTime)
  assert.ok(Number.isFinite(joinedAt) && joinedAt <= Date.now())
  const received = []
  viewer.onmessage = ({data}) => {
    const position = JSON.parse(data).data
    if (position.type === 'receive-user-position') received.push(Date.parse(position.time))
  }
  try {
    let seconds = 0
    for (const [index, step] of itinerary.journey_steps.slice(0, 2).entries()) {
      const stepPath = base + '/journey-steps/' + step.id
      await request('PATCH', stepPath + '/current', admin)
      const points = []
      for (let i = 0; i < 5; i++) {
        // The API and this scenario run on the same host. Keep the five-second
        // cadence inside the current membership and never send a future fix.
        const time = joinedAt + 1 + (index * 30 + i * 5) * 1000
        await Bun.sleep(Math.max(0, time - Date.now()))
        const sample = {
          type: 'send-user-position', latitude: 45.19 + i * 0.0002, longitude: 5.72 + index * 0.01,
          altitude: 220 + i, speed: 5, heading: 0, acceleration_x: 0, acceleration_y: 0,
          acceleration_z: 9.81, accuracy: 3, speed_accuracy: 1,
          time: new Date(time).toISOString(),
        }
        if (index === 0 && i === 0) {
          // A fix from before rejoining must not reach the other participant.
          const stale = {...sample, time: new Date(joinedAt - 1).toISOString()}
          rider.send(JSON.stringify({channel: '/event/' + event.id, data: stale}))
        }
        if (index === 1) {
          sample.recordedStep = step.id
          points.push([Date.parse(sample.time), Math.round(sample.longitude * 1e5),
            Math.round(sample.latitude * 1e5), sample.altitude * 10, 30, 500])
        }
        rider.send(JSON.stringify({channel: '/event/' + event.id, data: sample}))
        for (let wait = 0; received.length <= index * 5 + i && wait < 100; wait++) await Bun.sleep(50)
        assert.equal(received.length, index * 5 + i + 1, 'Unexpected number of live positions')
        assert.equal(received.at(-1), time, 'Unexpected live position timestamp')
      }
      assert.equal((await request('GET', base + '/summary', admin)).openRecordings, 1)
      const participants = await request('GET', base + '/participations', admin)
      assert.ok(participants.data.find(p => p.user.id === profile.id).stepJourneys.some(
        s => s.stepId === step.id && s.hasRecordedPositions))
      await request('DELETE', stepPath, admin, undefined, [403])
      let savedRide
      if (index === 0) {
        savedRide = await request('POST', stepPath + '/participations/me/journey/terminate', member)
      } else {
        // The last fix was recorded without a connection. Recover the whole journal
        // twice and check it does not broadcast any old positions or count it twice.
        const [time, lon, lat] = points.at(-1)
        points.push([time + 5000, lon, lat + 20, 2250, 30, 500])
        await Bun.sleep(Math.max(0, time + 5000 - Date.now()))
        const log = {owner: profile.id, event: event.id, step: step.id, points, bike: 0, shared: true}
        const receipt = await request('POST', '/rider/recordings', member, log)
        assert.deepEqual(await request('POST', '/rider/recordings', member, log), receipt)
        const rides = await request('GET', '/user-journeys/user/' + profile.id, member)
        savedRide = rides.data.find(j => j.id === receipt.journey)
        assert.equal(savedRide.total_time, 25)
        assert.equal(received.length, 10)
      }
      assert.ok(savedRide.total_distance > 0 && savedRide.total_time > 0)
      // The replay player must resolve the same recording from either entry point.
      const history = await request('GET', '/user-journeys/user/' + profile.id, member)
      const group = await request('GET', base + '/participations', admin)
      const companion = group.data.find(p => p.user.id === profile.id).stepJourneys.find(s => s.stepId === step.id)
      for (const recording of [
        savedRide,
        history.data.find(j => j.id === savedRide.id),
        companion?.journey,
      ]) {
        assert.equal(recording?.id, savedRide.id)
        assert.equal(recording.event_id, event.id)
        assert.equal(recording.step_id, step.id)
        assert.ok(recording.file)
      }
      seconds += savedRide.total_time
      await request('DELETE', stepPath, admin, undefined, [403])
      const stats = await request('GET', base + '/summary', admin)
      assert.equal(stats.completedRiders, 1)
      assert.equal(stats.openRecordings, 0)
      assert.equal(stats.recordedSeconds, seconds)
      assert.ok(stats.recordedMeters > 0)
    }
  } finally {
    rider.close()
    viewer.close()
  }
  await request('GET', base + '/film', member, undefined, [403])
  const [memory] = await request('POST', base + '/images', member, photo('images'))
  await request('PATCH', base + '/participations/images-visibility', member, {is_images_public: false})
  await request('PATCH', base + '/finish', admin)
  await request('GET', base + '/film', otherClub, undefined, [403])
  const film = await request('GET', base + '/film', admin)
  assert.ok(!('consent' in film) && film.cover && film.revision)
  assert.equal(film.participants, 2)
  assert.equal(film.credits.length, 2)
  assert.equal(film.avatars.length, 2)
  assert.equal(film.stages.length, itinerary.journey_steps.length)
  assert.equal(film.photos.length, 1)
  assert.ok(film.avatars[film.photos[0].owner])
  assert.equal(film.tracks.length, 2)
  assert.deepEqual(film.trackOwners, [film.photos[0].owner, film.photos[0].owner])
  assert.equal((await request('GET', base + '/film', member)).revision, film.revision)
  await request('DELETE', '/events/images/' + memory.id, member, undefined, [204])
  const refreshedFilm = await request('GET', base + '/film', admin)
  assert.equal(refreshedFilm.photos.length, 0)
  assert.notEqual(refreshedFilm.revision, film.revision)
  console.log('PASS participant film, complete credits, linked recordings and photo removal')
  assert.equal((await request('GET', base, member)).status, 'Finished')
  assert.equal((await request('GET', base + '/summary', member)).completedRiders, 1)
  const reused = await request('POST', '/events', admin, {
    name: 'Même route ' + suffix, start_date: date(1440), reuseRoute: event.id,
  })
  const copy = '/events/' + reused.id
  const routeCopy = await request('GET', copy + '/details', admin)
  assert.deepEqual(routeCopy.journey_steps.map(s => s.journey_id), routes)
  assert.deepEqual(routeCopy.journey_steps[1].pauses, [0, 20, 0])
  assert.equal(routeCopy.current_step_id, routeCopy.journey_steps[0].id)
  const copyStats = await request('GET', copy + '/summary', admin)
  assert.deepEqual([copyStats.participants, copyStats.photos, copyStats.completedRiders], [1, 0, 0])
  await request('PUT', copy, admin, {...edit, publish: true, revision: Date.parse(reused.update_date_time)})
  assert.equal((await request('GET', copy, admin)).status, 'Scheduled')
  await request('DELETE', copy, admin)
  const draft = await create('Brouillon')
  const draftBase = '/events/' + draft.id
  await request('POST', draftBase + '/participations/add-users', admin, {userIds: [profile.id]})
  assert.ok(!(await request('GET', '/events/participating', member)).data.some(e => e.id === draft.id))
  await request('GET', draftBase + '/summary', member, undefined, [404])
  await request('PATCH', draftBase + '/schedule', admin)
  await request('PATCH', draftBase + '/cancel', admin)
  await request('DELETE', draftBase + '/participations', member)
  await request('POST', draftBase + '/participations', member, undefined, [403])
  await request('DELETE', '/events/' + draft.id, admin)

  // Only an explicit copy of a personal ride reaches the API. A regular rider
  // can create the draft with just the coordinates and no club recording.
  const title = 'Balade du Vercors ' + suffix
  const solo = await request('POST', '/events', member, {
    name: title, start_date: date(10080), end_date: null, description: null, budget: null,
  })
  const personal = '/events/' + solo.id
  assert.equal(solo.status, 'Pending')
  const track = await request('POST', '/journeys', member, {name: title})
  const coordinates = [[5.72, 45.19], [5.73, 45.20], [5.74, 45.21]]
  const file = new FormData()
  file.set('file', new Blob([JSON.stringify({
    type: 'Feature', properties: {}, geometry: {type: 'LineString', coordinates},
  })]), 'parcours.geojson')
  assert.ok((await request('POST', '/journeys/' + track.id + '/file', member, file)).file)
  const personalSteps = personal + '/journey-steps'
  assert.equal((await request('GET', personalSteps, member)).journey_steps.length, 0)
  await request('POST', personalSteps, member, {journey_id: track.id, name: title})
  assert.deepEqual((await request('GET', personalSteps, member)).journey_steps.map(s => s.journey_id), [track.id])
  assert.equal((await request('GET', personal, member)).status, 'Pending')
  await request('DELETE', personal, member)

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
