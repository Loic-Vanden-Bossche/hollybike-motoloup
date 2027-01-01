const $ = (id) => document.getElementById(id);
const paths = {
  back: 'M20 12H4 M11 5l-7 7 7 7',
  next: 'M9 5l7 7-7 7',
  leaf: 'M5 18C-2 5 15 7 21 3C21 18 13 24 5 18ZM3 21l12-11',
  route: 'M6 17a3 3 0 1 1-3 3 3 3 0 0 1 3-3ZM18 1a3 3 0 1 1-3 3 3 3 0 0 1 3-3ZM6 17h11a3 3 0 0 0 0-6H7a3 3 0 0 1 0-6h8',
  signal: 'M4 20v-3m5 3v-8m5 8V8m5 12V4',
  radar: 'M21 7a10 10 0 1 1-4-4M17 11a5 5 0 1 1-4-4M12 12l9-10M11 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0',
  chat: 'M6 4h12a3 3 0 0 1 3 3v8a3 3 0 0 1-3 3H9l-5 3v-4a3 3 0 0 1-1-2V7a3 3 0 0 1 3-3ZM8 9h8m-8 4h5',
  group: 'M9 4a3.5 3.5 0 1 1 0 7 3.5 3.5 0 1 1 0-7ZM2 20v-1a5 5 0 0 1 5-5h4a5 5 0 0 1 5 5v1M16 4a3.5 3.5 0 0 1 0 7m2 3a5 5 0 0 1 4 5v1',
  coffee: 'M3 9h14v6a5 5 0 0 1-5 5H8a5 5 0 0 1-5-5ZM17 10h2a3 3 0 1 1 0 6h-2M6 3v2m4-2v2m4-2v2',
  pump: 'M3 21h12m-10 0V5a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v16M5 10h10m0 3h1a2 2 0 0 1 2 2v2a1.5 1.5 0 0 0 3 0V9l-3-4m3 4h-2V7',
  arrow: 'M12 1L22 22 12 17 2 22Z',
  flag: 'M5 22V3q4-2 8 0t7 0v11q-3 2-7 0t-8 0',
};
const icon = (id) => '<svg viewBox="0 0 24 24"><path d="' + paths[id] + '"/></svg>';
for (const el of document.querySelectorAll('[data-icon]')) el.innerHTML = icon(el.dataset.icon);
const time = () => performance.now();
const clamp = (x) => Math.min(1, Math.max(x, 0));
const mix = (x, y, t) => x + (y - x) * t;
const clock = new Intl.DateTimeFormat('fr-FR', { hour: '2-digit', minute: '2-digit' });
const distance = (m) => m < 1000 ? Math.round(m) + ' m' : (m / 1000).toFixed(1).replace('.', ',') + ' km';
const send = (action) => console.info('live-ride:' + action);
const ecoKey = 'hollybike.ride.eco';
let ready = false, map, loaded = false, reduced, eco, group = false, sleeping = false;
let schedule = [];
let session, stage, people = [], me, pausePin, stationPin, pauseAt, next, scannedAt;
let fuelKey, sharedRange, range, cachedOnly, fuelScan;
let stations, prefs = { fuel: 'SP98', liters: 15, consumption: 5 }, gpsIssue, timer, mapIssue, animation, oldSpeed;
let cameraStarted = false, lastProgress, lastCenter;
let radarEnabled = false;
const disabledMotion = () => reduced || eco;

function marker(cls, symbol) {
  const el = document.createElement('i');
  el.className = cls;
  el.innerHTML = icon(symbol);
  return new maplibregl.Marker({ element: el });
}
function frameBox() {
  const sheet = $('dash').getBoundingClientRect();
  const wide = sheet.right < innerWidth * .6;
  return { left: wide ? sheet.right + 8 : 0, bottom: wide ? 0 : innerHeight - sheet.top,
    top: Math.min(90, innerHeight * .2), right: 0 };
}
// Filter only the camera. The heading and the position used by the rider's
// arrow, the trip computer and the journal remain the measured ones.
function followView(free, speed, heading, duration) {
  if (eco) return { zoom: free ? 15 : 14, bearing: 0 };
  const pace = clamp(((speed ?? 0) - 13) / 14);
  const zoom = mix(free ? 16.4 : 15.1, free ? 15.2 : 14.3, pace * pace * (3 - 2 * pace));
  if (!duration || !lastCenter) return { zoom, bearing: reduced ? 0 : heading };
  // Use the rendered pose, not the previous target. A new fix can interrupt
  // an ease halfway through, and 359° to 1° is only a two-degree turn.
  const bearing = map.getBearing();
  const delta = ((heading - bearing + 540) % 360) - 180;
  const turn = Math.abs(delta) < 2 ? 0 : Math.sign(delta) * Math.min(Math.abs(delta) * .65, duration * .032);
  const current = map.getZoom();
  return { zoom: current + Math.max(-.22, Math.min(.22, (zoom - current) * .5)), bearing: bearing + turn };
}
function camera(immediate = false) {
  if (!loaded || sleeping) return;
  if (stage.free && !session.fix) return;
  const padding = frameBox();
  const duration = disabledMotion() || immediate ? 0 : 880;
  if (!session.fix || group) {
    const bounds = new maplibregl.LngLatBounds();
    if (session.read(Date.now()).valid) bounds.extend(session.fix.point);
    if (group) {
      for (const p of riders.values()) bounds.extend(p.to);
    } else for (const p of session.track) bounds.extend(p.slice(0, 2));
    if (bounds.isEmpty()) return;
    // The following camera already has asymmetric padding. fitBounds would
    // reserve the dashboard twice, leaving no room on a short screen.
    const nw = maplibregl.MercatorCoordinate.fromLngLat(bounds.getNorthWest());
    const se = maplibregl.MercatorCoordinate.fromLngLat(bounds.getSouthEast());
    const width = Math.max(1, innerWidth - padding.left - 100);
    const height = Math.max(1, innerHeight - padding.top - padding.bottom - 128);
    const scale = Math.min(width / (se.x - nw.x), height / (se.y - nw.y));
    const zoom = Math.min(15, Math.max(1, Math.log2(scale / 512)));
    const center = new maplibregl.MercatorCoordinate((nw.x + se.x) / 2, (nw.y + se.y) / 2);
    map.easeTo({ center: center.toLngLat(), pitch: 0, bearing: 0, zoom, padding, duration,
      easing: t => 1 - (1 - t) ** 2 });
    lastCenter = null;
    return;
  }
  // With asymmetric padding the camera centre stays above the instruments.
  padding.top += Math.max(0, (innerHeight - padding.top - padding.bottom) * .23);
  if (!immediate && lastCenter && !session.moving && FuelPlan.distance(lastCenter, session.fix.point) < 3) return;
  cameraStarted = true;
  const free = stage.free;
  map.easeTo({
    center: session.fix.point, padding, duration, easing: (t) => t,
    ...followView(free, session.speed, session.heading, duration),
    pitch: eco ? 0 : reduced ? 40 : free ? 43 : 59,
  });
  lastCenter = session.fix.point;
}
// A moving camera needs a bounded frame cost. Keep the terrain shading
// and 3D buildings, without re-draping every vector tile on each GPS fix.
function quality() {
  if (!loaded) return;
  map.setPixelRatio(eco ? 1 : Math.min(devicePixelRatio, 1.5));
  for (const id of ['blocks', 'block-shadows', 'altitude', 'shadows']) {
    map.setLayoutProperty(id, 'visibility', eco ? 'none' : 'visible');
  }
}
function liveStyle(day, track) {
  const style = rideBuildings(rideStyle(day, track), day);
  style.sources.route.lineMetrics = true;
  const path = style.layers.find((l) => l.id === 'path');
  path.paint['line-color'] = rideClub?.accent ?? (day ? '#007b68' : '#57f0cd');
  path.paint['line-width'] = 6;
  style.layers.find((l) => l.id === 'outline').paint['line-width'] = 10;
  return style;
}
function syncMapTheme(theme) {
  stage.day = theme.day;
  setFuelTheme(stage.day ? theme.light : theme.dark, $('ride'), stage.day);
  $('ride').classList.toggle('day', stage.day);
  if (!loaded) {
    if (!$('sketch').hidden) drawSketch();
    else if (map) map.once('style.load', () => syncMapTheme(theme));
    return;
  }
  const style = liveStyle(stage.day, []);
  for (const layer of style.layers) {
    for (const [key, value] of Object.entries(layer.paint ?? {})) {
      if (key.includes('color')) map.setPaintProperty(layer.id, key, value);
    }
  }
  map.setLight(style.light);
  map.updateImage('ripples', ripples());
  lastProgress = null;
  paintFix(false);
}
function initMap(day) {
  const style = liveStyle(day, session.track);
  map = new maplibregl.Map({
    container: 'map', style, zoom: stage.free ? 16.4 : 13,
    center: stage.free ? session.fix.point : session.track[0].slice(0, 2),
    attributionControl: false, renderWorldCopies: false, interactive: false,
    pixelRatio: eco ? 1 : Math.min(devicePixelRatio, 1.5), fadeDuration: 0,
  });
  map.on('style.load', () => {
    if (!$('sketch').hidden) return;
    map.addImage('ripples', ripples(), { pixelRatio: 2 });
    map.addImage('clearance', new ImageData(16, 16));
    me = marker('me', 'arrow');
    if (!stage.free) marker('stopPin', 'flag').setLngLat(session.track.at(-1).slice(0, 2)).addTo(map);
    loaded = true;
    window.bindDriveRadar?.(map, () => camera(true));
    if (stage.free) drawTrail();
    refreshGroup();
    paintFix(true);
    if (eco) quality();
  });
  map.on('move', () => {
    if (!session.fix || !loaded) return;
    me.setRotation(session.heading - map.getBearing());
    if (stage.free) $('compass').firstElementChild.style.transform = 'rotate(' + -map.getBearing() + 'deg)';
  });
  map.on('error', (e) => {
    if (e.sourceId === 'land') mapIssue = 'Fond de carte indisponible';
  });
  map.on('sourcedata', (e) => {
    if (e.sourceId === 'land' && e.isSourceLoaded) mapIssue = null;
  });
  map.on('webglcontextlost', useSketch);
  setTimeout(() => { if (!loaded) useSketch(); }, 12000);
}

// Only the latest uninterrupted section of the recording is drawn. It is
// never a planned route, an input to a station lookup or a navigation target.
function drawTrail() {
  if (!$('sketch').hidden) return drawSketch();
  if (!loaded) return;
  const coordinates = session.trail.concat(session.tail);
  map.getSource('route').setData(coordinates.length >= 2
    ? { type: 'LineString', coordinates }
    : { type: 'FeatureCollection', features: [] });
}
function syncRideRecording(data) {
  if (!stage.free || sleeping) return;
  if (session.record(data)) drawTrail();
  update();
}

// Keep the instruments and the real track available if WebGL is unavailable.
function useSketch() {
  loaded = false;
  $('radar').hidden = true;
  if (radarEnabled) {
    radarEnabled = false;
    send('radar-off');
  }
  $('map').hidden = true;
  $('sketch').hidden = false;
  $('compass').firstElementChild.style.transform = '';
  mapIssue = 'Tracé simplifié';
  drawSketch();
}
function drawSketch() {
  const canvas = $('sketch');
  const box = frameBox(), w = innerWidth - box.left, h = innerHeight - box.top - box.bottom;
  canvas.width = innerWidth;
  canvas.height = innerHeight;
  const ctx = canvas.getContext('2d');
  const coords = stage.free ? session.trail.concat(session.tail) : session.track;
  // Follow the measured position north-up. An empty trace and the first
  // isolated sample are both normal before riding away.
  const here = stage.free ? session.fix?.point : null;
  if (stage.free && !here) return;
  const xs = coords.map((p) => p[0]), ys = coords.map((p) => p[1]);
  const x = Math.min(...xs), y = Math.min(...ys);
  const midX = here?.[0] ?? (Math.max(...xs) + x) / 2, midY = here?.[1] ?? (Math.max(...ys) + y) / 2;
  const cosine = Math.cos(midY * Math.PI / 180);
  const scale = here ? Math.min(w, h) * 111195 / 420 :
    Math.max(0, Math.min((w - 60) / Math.max(1e-6, (midX - x) * 2 * cosine),
    (h - 70) / Math.max(1e-6, (midY - y) * 2)));
  const project = (p) => [box.left + w / 2 + scale * cosine * (p[0] - midX), box.top + h / 2 - scale * (p[1] - midY)];
  ctx.strokeStyle = getComputedStyle($('ride')).getPropertyValue('--mint');
  ctx.lineWidth = 4;
  ctx.beginPath();
  for (const p of coords) ctx.lineTo(...project(p));
  ctx.stroke();
  if (!gpsIssue && session.read(Date.now()).valid) {
    ctx.fillStyle = rideClub?.action ?? '#ff9858';
    ctx.beginPath();
    ctx.arc(...project(session.fix.point), 7, 0, 2 * Math.PI);
    ctx.fill();
  }
}
function paintFix(immediate) {
  if (!$('sketch').hidden) return drawSketch();
  if (!loaded) return;
  if (session.fix) {
    me.setLngLat(session.fix.point);
    if (!me.getElement().isConnected) me.addTo(map);
    me.setRotation(session.heading - map.getBearing());
    if (stage.free) {
      me.getElement().hidden = !!gpsIssue || !session.read(Date.now()).valid;
      me.getElement().classList.toggle('noCourse', !session.hasHeading);
    }
    if (session.meters != null) {
      const percent = Math.floor(session.meters / session.total * 1000) / 1000;
      const limit = range ? clamp(range.reach / session.total) : 1;
      const key = percent + ':' + limit;
      if (key !== lastProgress) {
        lastProgress = key;
        const orange = rideClub?.action ?? (stage.day ? '#c54809' : '#ff9858');
        const paint = ['step', ['line-progress'], rideClub?.past ?? (stage.day ? '#67908d' : '#799aab'),
          percent, limit <= percent ? orange : rideClub?.accent ?? (stage.day ? '#007b68' : '#57f0cd')];
        if (limit > percent && limit < 1) paint.push(limit, orange);
        map.setPaintProperty('path', 'line-gradient', paint);
      }
    }
  }
  camera(immediate || !cameraStarted);
  if (immediate) pins();
}
function pins() {
  if (!loaded) return;
  pausePin?.remove();
  stationPin?.remove();
  if (pauseAt != null) {
    pausePin ??= marker('stopPin', 'coffee');
    pausePin.setLngLat(FuelPlan.at(session.track, pauseAt)).addTo(map);
  }
  if (next) {
    stationPin ??= marker('stopPin', 'pump');
    stationPin.setLngLat(next.station.point).addTo(map);
  }
}

function syncLivePeople(data) {
  const previous = new Map(people.map(p => [p.id, p]));
  people = data.positions;
  for (const p of people) {
    if (!p.image && p.hasImage && previous.get(p.id)?.image) p.image = previous.get(p.id).image;
  }
  refreshGroup();
}
function refreshGroup() {
  const active = LiveMetrics.crew(people, stage.self, Date.now());
  $('count').textContent = active.length;
  $('crew').disabled = session.moving || !active.length || !loaded;
  if (loaded && !sleeping && (active.length !== riders.size || active.some(p => {
    const current = riders.get(p.id);
    return !current || current.time < p.time || p.image || !current.label.textContent.startsWith(p.name + '\n');
  }))) {
    syncEvent({ positions: active });
    for (const p of active) delete p.image;
    if (group) {
      if (active.length) camera();
      else overview(false);
    }
  }
}
function overview(value) {
  group = value;
  $('crew').setAttribute('aria-pressed', group);
  $('crew').setAttribute('aria-label', group ? 'Revenir à ma position' : 'Vue du groupe');
  $('ride').classList.toggle('group', group);
  camera();
}
function syncLiveFuel(data) {
  if ('stations' in data) {
    prefs = { fuel: 'SP98', liters: 15, consumption: 5, ...data.preferences };
    stations = data.stations;
    cachedOnly = data.offline;
    scannedAt = null;
    fuelScan = null;
  }
  if (JSON.stringify(data.group) !== JSON.stringify(sharedRange)) {
    sharedRange = data.group;
    fuelScan = null;
  }
  update();
}

// Ask for the same bounded shortlist as the search sheet. The bridge only
// receives GPX waypoints, never the rider's live GPS fix. Discard old results
// after a pause, a change to the group, or passing the chosen road.
async function verifyStops(scan) {
  for (const row of scan.rows) {
    if (sleeping || scan !== fuelScan) return;
    if (row.at < session.meters || row.route) continue;
    try {
      row.route = await window.flutter_inappwebview.callHandler('rideFuelRoute', row.trip);
    } catch { row.route = null; }
    if (!sleeping && scan === fuelScan && row.route) update();
  }
  scan.pending = false;
  if (!sleeping && scan === fuelScan) update();
}
function recommendedStop() {
  const m = session.meters;
  if (range.reach >= session.total || !range.usable || cachedOnly) return null;
  if (!fuelScan || m < fuelScan.from - 150 || m >= fuelScan.refreshAt) {
    const rows = FuelAssistant.candidates(stations, prefs, session.fix.point, session.track, m, true, Date.now());
    const shortlist = FuelAssistant.shortlist(rows, range, m, session.total);
    const previous = new Map(fuelScan?.rows.map(s => [s.key, s.route]));
    for (const row of shortlist) row.route = previous.get(row.key);
    fuelScan = { rows: shortlist, from: m, refreshAt: m + 5000, pending: true };
    // Empty and cached-only shortlists must not re-enter update synchronously.
    const scan = fuelScan;
    queueMicrotask(() => verifyStops(scan));
  }
  const plan = FuelAssistant.plan(fuelScan.rows, range, fuelScan.from, session.total, prefs);
  const first = plan.stops[0];
  if (!first) return null;
  const station = first.s;
  fuelScan.refreshAt = Math.min(fuelScan.refreshAt, Math.max(fuelScan.from + 300, station.entry + 1), station.at + 1);
  if (station.at < m || first.access < m) return null;
  return { station, rate: station, at: first.access, offset: 0, planned: true };
}
function speedometer(speed) {
  if (speed === oldSpeed) return;
  oldSpeed = speed;
  const start = time(), from = Number($('speed').textContent);
  cancelAnimationFrame(animation);
  $('fill').style.strokeDasharray = Math.min(180, speed ?? 0) + ' 180';
  function paint() {
    const t = speed === null || !Number.isFinite(from) || disabledMotion() ? 1 : clamp((time() - start) / 340);
    const value = t === 1 ? speed : Math.round(mix(from, speed, 1 - (1 - t) ** 3));
    $('speed').textContent = value ?? '–';
    $('speed').classList.toggle('triple', value >= 100);
    if (t < 1) animation = requestAnimationFrame(paint);
  }
  paint();
}
function stopRow(id, label, title, ahead) {
  const row = $(id);
  row.querySelector('small').textContent = label;
  row.querySelector('b').textContent = title;
  row.querySelector('strong').textContent = ahead == null ? '' : distance(Math.max(0, ahead));
}
function stops(state) {
  const m = session.meters;
  const canPlan = state.onTrack && state.remaining > 1100;
  if (pauseAt != null && m > pauseAt + 100) {
    pauseAt = null;
    pins();
  }
  $('rest').disabled = session.moving || (!canPlan && pauseAt == null);
  $('fuel').disabled = session.moving;
  const planned = schedule.find(s => s.pause && s.meters > m - 30);
  const fuelStop = schedule.find(s => s.kind === 'fuel' && s.meters > m - 30);
  if (planned && (pauseAt == null || planned.meters < pauseAt))
    stopRow('rest', 'Pause · ' + planned.pause + ' min', planned.name, state.onTrack ? Math.max(0, planned.meters - m) : null);
  else if (pauseAt != null) stopRow('rest', 'Prochaine pause', 'Mon repère', state.onTrack ? pauseAt - m : null);
  else stopRow('rest', stage.more ? 'Prochaine pause' : 'Fin de l’étape', stage.end || 'Arrivée', state.remaining);
  if (session.cycling) return;
  range = state.onTrack ? FuelAssistant.range(prefs, fuelKey, m, sharedRange, Date.now()) : null;
  $('tank').hidden = !range;
  if (range) {
    $('tank').querySelector('span').textContent = Math.floor(range.remaining / 1000) + ' km';
    $('tank').classList.toggle('low', range.usable < 10000);
    $('tank').setAttribute('aria-label', 'Autonomie estimée ' + distance(range.remaining));
  }
  if (!state.onTrack || !stations) {
    if (next) stationPin?.remove();
    next = null;
    scannedAt = null;
  } else if (range) {
    const prior = next?.station.id;
    next = recommendedStop();
    if (prior !== next?.station.id) pins();
    scannedAt = null;
  } else if (scannedAt == null || m < scannedAt - 150 || (next && m > next.at + 40)) {
    next = LiveMetrics.nextFuel(stations, prefs, session, Date.now());
    scannedAt = m;
    pins();
  }
  const who = FuelBrands(next?.station.brand);
  const img = $('fuel').querySelector('img');
  const logo = who?.logo;
  if (img && img.getAttribute('src') !== logo) img.remove();
  const pump = $('fuel').querySelector('i');
  pump.hidden = !!logo && !img?.hidden;
  if (logo && !$('fuel').querySelector('img')) {
    const badge = document.createElement('img');
    badge.alt = '';
    badge.onerror = () => { badge.hidden = true; pump.hidden = false; };
    badge.src = logo;
    pump.after(badge);
  }
  const fuel = prefs.fuel;
  if (!next) {
    const message = !state.onTrack ? 'Rechercher une station' :
      range?.reach >= session.total ? 'Étape couverte' :
      range?.usable === 0 ? 'Marge atteinte' :
      stations == null ? 'Prix indisponibles' :
      !range ? 'Aucune station sur le tracé' :
      cachedOnly ? 'Accès non vérifiés' :
      fuelScan?.pending ? 'Calcul des arrêts…' : 'Aucun arrêt vérifié';
    if (fuelStop && state.onTrack) stopRow('fuel', 'Station prévue', fuelStop.name, Math.max(0, fuelStop.meters - m));
    else stopRow('fuel', 'Ravitaillement · ' + fuel, message, null);
  } else {
    const recent = Date.now() - next.rate.updated <= 604800000;
    const price = recent ? next.rate.price.toFixed(3).replace('.', ',') + ' €/L' : 'Prix ancien';
    const label = (next.planned ? range.others ? 'Groupe · ' : 'Conseil · ' : '') +
      fuel + ' · ' + (next.offset > 150 ? 'à ' + distance(next.offset) + ' du tracé' : price);
    stopRow('fuel', label, who?.name || next.station.ville, next.at - m);
  }
}
function tripReadings(state) {
  $('distanceLabel').textContent = state.arrived ? 'Étape terminée' : 'Distance restante';
  const [number, unit] = state.onTrack ? distance(state.remaining).split(' ') : ['–', 'km'];
  $('remaining').textContent = number;
  $('unit').textContent = ' ' + unit;
  $('eta').textContent = state.arrived ? 'Arrivé' : state.eta == null ? '–:–' : clock.format(state.eta + schedule.reduce((ms, s) => ms + (s.meters > session.meters + 30 ? s.pause * 60000 : 0), 0));
  const percent = 100 * (session.meters ?? 0) / session.total;
  $('percent').textContent = state.onTrack ? Math.floor(percent) + ' %' : '– %';
  $('rail').firstElementChild.style.width = percent + '%';
  $('rail').lastElementChild.style.left = percent + '%';
  stops(state);
}
function canChoose() {
  return !sleeping && !gpsIssue && !session.moving && session.speed != null && session.speed < 1 &&
    session.read(Date.now()).valid && session.fix.accuracy <= 50;
}
function freeReadings(state) {
  const { meters, seconds, ascent } = session.recorded;
  const [number, unit] = distance(meters).split(' ');
  $('remaining').textContent = number;
  $('unit').textContent = ' ' + unit;
  const pad = n => String(n).padStart(2, '0');
  $('eta').textContent = [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, seconds % 60].map(pad).join(':');
  $('climb').querySelector('strong').textContent = '+' + ascent + ' m';
  $('climb').hidden = !session.moving;
  $('freeActions').hidden = session.moving;
  $('fuel').disabled = $('guide').disabled = !canChoose();
  if (state.valid && session.fix.accuracy > 0) {
    $('gps').querySelector('span').textContent = 'GPS ± ' + Math.ceil(session.fix.accuracy) + ' m';
    $('gps').classList.toggle('weak', session.fix.accuracy > 25);
  }
}
function update() {
  if (sleeping) return;
  const state = session.read(Date.now());
  if (gpsIssue && stage.free) state.valid = false;
  speedometer(state.valid ? state.speed : null);
  $('gps').classList.toggle('weak', !state.valid);
  $('gps').querySelector('span').textContent = state.valid ? 'GPS' : 'GPS…';
  $('eco').disabled = session.moving;
  $('guide').disabled = session.moving;
  $('board').hidden = !!stage.personal || session.moving;
  $('radar').hidden = !loaded || session.moving;
  $('radar').disabled = stage.free && !canChoose();
  if (session.moving && $('planner').open) $('planner').close();
  if (session.moving && group) overview(false);
  if (me) me.getElement().hidden = !state.valid;
  if (!state.valid && !$('sketch').hidden) drawSketch();
  const message = gpsIssue || (!state.valid ? session.fix ? 'Signal GPS perdu' : 'Recherche du GPS…' :
    session.off ? 'Hors du tracé' : group ? 'Positions partagées du groupe' : mapIssue);
  $('notice').hidden = !message;
  $('notice').firstElementChild.textContent = message || '';
  $('retry').hidden = session.moving || (!gpsIssue && !(session.fix && !state.valid));
  refreshGroup();
  if (stage.free) freeReadings(state);
  else tripReadings(state);
}
function liveFix(fix) {
  if (sleeping) return;
  const previous = session.fix;
  const priorTail = session.tail.length;
  const reset = stage.free && (gpsIssue || !session.read(Date.now()).valid);
  if (!session.accept(fix, Date.now())) {
    if (fix.accuracy > 65 && !session.read(Date.now()).valid) liveIssue('GPS trop imprécis');
    return;
  }
  gpsIssue = null;
  // With no starting coordinate the first good fix creates the street view.
  // Never request a default location or use a previous recording as a start.
  if (stage.free && !map && $('sketch').hidden) {
    try { initMap(stage.day); } catch { useSketch(); }
  }
  if (stage.free && loaded && session.tail.length !== priorTail) drawTrail();
  update();
  paintFix(reset || (stage.free && previous && FuelPlan.distance(previous.point, fix.point) > 60));
}
function liveIssue(message) {
  gpsIssue = message;
  update();
}
function suspendRide() {
  sleeping = true;
  if (stage.free) {
    cameraStarted = false;
    lastCenter = null;
    session.fix = null;
    session.tail = [];
    session.hasHeading = false;
    session.heading = 0;
    session.stoppedAt = null;
  }
  fuelScan = null;
  map?.stop();
  clearInterval(timer);
}
function resumeRide() {
  sleeping = false;
  clearInterval(timer);
  timer = setInterval(update, 2000);
  update();
}
function setEco(value) {
  eco = value;
  $('eco').setAttribute('aria-pressed', eco);
  $('ride').classList.toggle('eco', eco);
  quality();
  camera(true);
}
function planner() {
  const remaining = session.total - session.meters;
  $('distances').replaceChildren();
  for (const km of [1, 5, 10, 25, 50]) {
    if (remaining <= km * 1000 + 100) continue;
    const button = document.createElement('button');
    button.textContent = 'Dans ' + km + ' km';
    button.onclick = () => {
      pauseAt = session.meters + km * 1000;
      $('planner').close();
      pins();
      update();
    };
    $('distances').append(button);
  }
  $('clear').hidden = pauseAt == null;
  $('planner').showModal();
}
function openRide(track, options) {
  if (ready) return false;
  stage = options.live;
  if (stage.free ? !stage.personal || track.points.length !== 0 : track.points.length < 2) return false;
  stage.day = options.day;
  setFuelTheme(stage.day ? options.light : options.dark, $('ride'), stage.day);
  $('crew').hidden = !!stage.personal;
  session = new LiveMetrics.Session(track.points, stage.free, !!stage.activity && stage.activity !== 'moto');
  $('fuel').hidden = session.cycling;
  if (session.cycling) $('tank').hidden = true;
  schedule = track.schedule || [];
  if (stage.pauses?.length === schedule.length) {
    schedule = schedule.map((stop, i) => ({...stop, pause: stage.pauses[i]}));
  }
  if (stage.free) {
    $('ride').classList.add('free');
    $('compass').hidden = false;
    $('distanceLabel').textContent = 'Distance parcourue';
    $('timeLabel').textContent = 'Durée';
    document.querySelector('.progress').hidden = true;
    $('rest').hidden = true;
    $('guide').querySelector('span').textContent = 'Destination';
    $('guide').setAttribute('aria-label', 'Choisir une destination');
    $('fuel').innerHTML = '<i>' + icon('pump') + '</i>Stations';
    $('freeActions').append($('guide'), $('fuel'));
  } else fuelKey = FuelAssistant.scope(track.points, stage.stepId);
  reduced = options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  $('ride').classList.toggle('day', options.day);
  $('ride').classList.toggle('reduced', reduced);
  document.querySelector('h1').textContent = options.title;
  $('stage').textContent = stage.index ? stage.index + ' / ' + stage.count : '';
  let saved = false;
  try { saved = localStorage.getItem(ecoKey) === '1'; } catch {}
  setEco(saved);
  $('leave').onclick = () => send('leave');
  $('guide').onclick = () => { if (stage.free ? canChoose() : !session.moving) send('guide'); };
  $('retry').onclick = () => send('retry');
  $('fuel').onclick = () => { if (stage.free ? canChoose() : !session.moving) send('fuel'); };
  $('eco').onclick = () => {
    setEco(!eco);
    try { localStorage.setItem(ecoKey, eco ? '1' : '0'); } catch {}
  };
  $('board').onclick = () => { if (!session.moving) send('group'); };
  $('radar').onclick = () => {
    if (!loaded || sleeping || session.moving || (stage.free && !canChoose())) return;
    radarEnabled = !radarEnabled;
    $('radar').setAttribute('aria-pressed', radarEnabled);
    send(radarEnabled ? 'radar-on' : 'radar-off');
  };
  $('crew').onclick = () => { overview(!group); update(); };
  $('rest').onclick = planner;
  $('cancel').onclick = () => $('planner').close();
  $('clear').onclick = () => {
    pauseAt = null;
    $('planner').close();
    pins();
    update();
  };
  if (!stage.free) {
    try { initMap(options.day); } catch { useSketch(); }
  }
  window.addEventListener('resize', () => paintFix(true));
  syncLivePeople(options.event);
  ready = true;
  resumeRide();
  return true;
}
