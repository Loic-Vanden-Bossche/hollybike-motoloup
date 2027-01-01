const $ = (id) => document.getElementById(id);
const call = async (command, data) => {
  try {
    return await window.flutter_inappwebview.callHandler('fuel', command, data);
  } catch {
    return null;
  }
};
let tour = [],
  here,
  progress = 0,
  located = false,
  guidance = false,
  startGuidance = false,
  locationIssue,
  fixedOrigin = false,
  live = false,
  offTrack = false,
  along = false,
  lowMotion,
  order = 'Durée';
let prefs = { fuel: 'SP98', card: false, avoid: false, recent: false, liters: 15, consumption: 5 };
let map,
  positionMarker,
  mapReady = false,
  focused = false,
  active,
  markers = [],
  results = [];
let snapshot,
  offline = false,
  fetching = false,
  lastSearch,
  searchProgress = 0,
  version = 0,
  calculating = false,
  attempt = 0;
const cache = new Map();
const maxAutomaticRoutes = 12;
const empty = { type: 'FeatureCollection', features: [] };
const money = (s) => s.price.toFixed(3).replace('.', ',');
const km = (d) =>
  Math.abs(d) < 1000 ? Math.round(d) + ' m' : (d / 1000).toFixed(1).replace('.', ',') + ' km';
const minutes = (d) => (Math.abs(d) < 60 ? d + ' s' : Math.round(d / 60) + ' min');
const displayDate = new Intl.DateTimeFormat('fr-FR', {
  day: '2-digit',
  month: '2-digit',
  timeZone: 'Europe/Paris',
});
const date = (ms) => displayDate.format(ms);
const plus = (n) => (n > 0 ? '+' : '');
const element = (tag, cls, txt) => {
  const el = document.createElement(tag);
  el.className = cls;
  if (txt) el.textContent = txt;
  return el;
};
const short = (s) => (s.toUpperCase() === s ? s.charAt(0) + s.slice(1).toLowerCase() : s);
const pump =
  '<svg viewBox="0 0 24 24"><path d="M3 21h12m-10 0V5a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v16M5 10h10m0 3h1a2 2 0 0 1 2 2v2a1.5 1.5 0 0 0 3 0V9l-3-4m3 4h-2V7"/></svg>';

// Keep the price and address usable if a logo cannot be decoded by a WebView.
function brandIcon(brand, pin = false) {
  const box = element('span', pin ? 'pin-logo' : 'pump');
  box.setAttribute('aria-hidden', 'true');
  if (brand?.logo) {
    const img = element('img', '');
    img.alt = '';
    img.decoding = 'async';
    img.onerror = () => {
      if (pin) return box.remove();
      box.classList.remove('branded');
      box.innerHTML = pump;
    };
    box.classList.add('branded');
    img.src = brand.logo;
    box.append(img);
  } else box.innerHTML = pump;
  return box;
}

function locationLine(s) {
  return [s.identity && short(s.ville), short(s.adresse)].filter(Boolean).join(' · ');
}

// Reserve the top controls plus a full price marker. Recompute on resize,
// not during the map's per-frame collision pass.
let markerTop = 108;
function frame(focus) {
  if (!mapReady || !here) return;
  const box = new maplibregl.LngLatBounds();
  if (!focus || !along) box.extend(here);
  for (const s of focus ? [active] : results.slice(0, 5)) box.extend(s.point);
  if (focus && active.route) for (const p of active.route.shape) box.extend(p);
  else if (focus && along) box.extend(active.trip.via);
  const rect = $(focus && $('details').open ? 'details' : 'sheet').getBoundingClientRect(),
    large = rect.left < 20 && rect.width < innerWidth * 0.7;
  markerTop = document.querySelector('.top').getBoundingClientRect().bottom + 44;
  const padding = {
    left: large ? rect.right + 54 : 54,
    top: Math.max(markerTop + 6, Math.min(innerHeight * 0.2, 124)),
    right: 54,
    bottom: large ? 55 : innerHeight - rect.top + 30,
  };
  if (padding.bottom + padding.top >= innerHeight || padding.left + padding.right >= innerWidth) return;
  map.fitBounds(box, { padding, retainPadding: false, duration: lowMotion ? 0 : 450, maxZoom: 14 });
}

function showRoute() {
  if (!mapReady) return;
  const line = focused && active?.route?.shape;
  map.getSource('stop').setData(line ? { type: 'LineString', coordinates: line } : empty);
}
function select(s, zoom = true) {
  active = s;
  focused = zoom;
  for (const m of markers) {
    m.btn?.classList.toggle('on', m.s === active);
    m.row.classList.toggle('on', m.s === active);
    m.row.setAttribute('aria-pressed', m.s === active);
  }
  if (zoom) {
    markers
      .find((m) => m.s === active)
      .row.scrollIntoView({ block: 'nearest', behavior: lowMotion ? 'instant' : 'smooth' });
    details();
    $('details').showModal();
    frame(true);
    if (!s.route && !s.pending && !offline) calculate(s, version);
  }
  showRoute();
  collisions();
}
// Keep distant or colliding pins out of the DOM, especially on long rides.
// The selected station takes priority and is never hidden by a cheaper pin.
function collisions() {
  if (!mapReady || !here) return;
  const me = map.project(here),
    seen = [me];
  if (active) seen.push(map.project(active.point));
  for (const m of markers) {
    const p = map.project(m.s.point),
      chosen = m.s === active;
    const visible =
      p.x >= 48 &&
      p.x <= innerWidth - 48 &&
      p.y >= markerTop &&
      p.y < innerHeight &&
      (chosen || !seen.some((v) => Math.abs(p.x - v.x) < 104 && Math.abs(p.y - v.y) < 41));
    if (!visible) {
      if (m.host) m.host.hidden = true;
      continue;
    }
    if (!m.host) Object.assign(m, markerFor(m.s, m.row));
    m.host.hidden = false;
    const shift = chosen && p.x <= innerWidth - 66 && Math.abs(p.x - me.x) < 55 && Math.abs(p.y - me.y) < 60;
    m.btn.classList.toggle('aside', shift);
    m.btn.classList.toggle('on', chosen);
    if (!chosen) seen.push(p);
  }
}
function markerFor(s, row) {
  const host = element('div', 'host'),
    btn = element('button', 'tag', money(s) + ' €');
  if (s.identity?.logo) btn.prepend(brandIcon(s.identity, true));
  btn.setAttribute(
    'aria-label',
    [s.identity?.name, s.ville, s.adresse, money(s) + ' €/L'].filter(Boolean).join(' · '),
  );
  host.append(btn);
  btn.onclick = () => select(s);
  const marker = new maplibregl.Marker({ element: host, anchor: 'bottom', offset: [0, -4] })
    .setLngLat(s.point)
    .addTo(map);
  return { s, row, btn, host, marker };
}
function estimate(s) {
  const r = s.route;
  if (!r)
    return along
      ? 'Dans ' + km(s.ahead) + ' · ' + (s.pending ? 'Calcul…' : 'Détour inconnu')
      : km(s.air) + ' à vol d’oiseau';
  if (along)
    return (
      'Dans ' +
      km(Number.isFinite(r.toPumpMeters) ? Math.max(0, s.entry + r.toPumpMeters - progress) : s.ahead) +
      ' · ' +
      plus(r.extraSeconds) +
      minutes(r.extraSeconds) +
      ' · ' +
      plus(r.extraMeters) +
      km(r.extraMeters)
    );
  return minutes(r.seconds) + ' · ' + km(r.meters);
}
function canStop(s) {
  return (fixedOrigin || startGuidance) && along && (located || startGuidance) && !offTrack && s && s.entry >= progress &&
    s.exit > s.entry && Number.isFinite(s.route?.extraSeconds) &&
    Number.isFinite(s.route.extraMeters) && Number.isFinite(s.route.toPumpMeters);
}

function details() {
  const s = active;
  const logo = $('detail-logo');
  logo.hidden = !s.identity;
  if (s.identity && logo.dataset.brand !== s.identity.name) {
    logo.replaceChildren(brandIcon(s.identity));
    logo.dataset.brand = s.identity.name;
  }
  $('town').textContent = s.identity?.name || short(s.ville);
  $('address').textContent =
    locationLine(s) + (s.highway ? ' · Autoroute' : '') + (s.card ? ' · CB 24h/24' : '');
  $('rate').textContent = prefs.fuel + ' · ' + money(s) + ' €/L';
  $('estimate').textContent =
    (along ? 'Détour hors arrêt · ' : 'Accès · ') +
    estimate(s) +
    ' — Prix du ' +
    date(s.updated) +
    (s.old ? ' (ancien)' : '');
  $('method').textContent = along
    ? Number.isFinite(s.route?.toPumpMeters)
      ? 'Distance sur le tracé puis par la route jusqu’à la pompe.'
      : 'Distance sur le tracé jusqu’au point le plus proche de la station.'
    : 'Estimation routière depuis ' +
      (live ? 'votre position.' : lastFixTime || progress > 0 ? 'la dernière position.' : 'le départ.');
  if (!s.route && !along) $('method').textContent = 'Distance à vol d’oiseau. Temps de route indisponible.';
  $('personal-stop').hidden = !guidance && !startGuidance;
  if (guidance || startGuidance) {
    $('add-stop').hidden = !canStop(s);
    $('add-stop').textContent = startGuidance ? 'Démarrer le guidage avec cette pause' : 'Ajouter une pause essence';
    $('return-point').textContent = !along ? 'Choisissez « Sur le trajet » pour ajouter une pause personnelle.'
      : offTrack || (!fixedOrigin && !startGuidance) ? 'Retrouvez le tracé avec un GPS précis pour ajouter une pause.'
      : canStop(s) ? 'Retour au km ' + (s.exit / 1000).toFixed(1).replace('.', ',') +
        (startGuidance ? ' · Pause confirmée à l’arrêt avec un GPS précis.' : ' · Pour ce guidage uniquement. Le parcours du groupe reste inchangé.')
      : s.pending ? 'Calcul du retour…' : 'Pas de détour routier disponible pour cette station.';
  }
  const cost = FuelAssistant.cost(s, prefs);
  const state = planning.range();
  const access = along ? s.entry - progress + (s.route?.toPumpMeters ?? NaN) : s.route?.meters;
  const warning = stationWarning(s, state);
  const message = warning ? ' · ' + warning :
    state && Number.isFinite(access) ? ' · Avant la marge' : '';
  const liters = Math.min(prefs.liters, prefs.bike?.tank ?? Infinity);
  $('savings').textContent = liters + ' L · ' + (cost?.total ?? s.price * liters).toFixed(2).replace('.', ',') +
    (cost ? ' € avec carburant du détour' : ' € hors trajet') + message;
}
function stationWarning(s, state) {
  if (!state) return '';
  if (!FuelAssistant.compatible(s, state)) return 'Carburant manquant pour le groupe';
  const distance = along ? s.entry + s.route?.toPumpMeters - progress : s.route?.meters;
  return distance > state.usable ? 'Au-delà de la marge' : '';
}
function updateRow(s) {
  const warning = stationWarning(s, planning.range());
  s.info.textContent = estimate(s) + (s.card ? ' · CB 24h/24' : '') + (s.highway ? ' · Autoroute' : '');
  if (warning) s.info.append(element('span', 'fine old', warning));
}
function makeRow(s) {
  const row = element('button', 'row'),
    info = element('span', 'info');
  s.info = element('span', 'fine');
  updateRow(s);
  info.append(
    element('span', 'name', s.identity?.name || short(s.ville)),
    element('span', 'road', locationLine(s)),
    s.info,
  );
  const cost = element('span', 'cost', money(s));
  cost.append(
    element('small', '', '€/L'),
    element('span', s.old ? 'fine old' : 'fine', (s.old ? 'Ancien · ' : 'Prix du ') + date(s.updated)),
  );
  row.append(brandIcon(s.identity), info, cost);
  row.onclick = () => select(s);
  return row;
}
function sortMetric(s) {
  if (order === 'Prix') return s.price;
  if (order === 'Conseillé') {
    if (planning.recommended(s)) return -1;
    if (stationWarning(s, planning.range())) return Infinity;
    return FuelPlan.score(s, Math.min(prefs.liters, prefs.bike?.tank ?? Infinity), prefs.consumption);
  }
  if (order === 'Trajet') return s.ahead;
  if (!s.route) return Infinity;
  if (order === 'Distance') return s.route.meters;
  return along ? s.route.extraSeconds : s.route.seconds;
}
function compare(a, b) {
  return sortMetric(a) - sortMetric(b) || (along ? a.ahead - b.ahead : a.air - b.air);
}
function summary() {
  if (!here) {
    $('summary').textContent = 'Position indisponible';
    return;
  }
  const source = live ? '' : lastFixTime ? 'Dernier GPS · ' : progress > 0 ? 'Trajet · ' : 'Départ · ';
  const count = results.length + ' station' + (results.length > 1 ? 's' : '');
  const stale = snapshot && Date.now() - snapshot.fetchedAt > 3600000;
  let detail = along ? 'Détour hors arrêt' : 'Rayon de 10 km';
  if (offline) detail = 'Hors ligne';
  else if (stale) detail = 'Données anciennes';
  else if (offTrack) detail = 'Hors trajet';
  else if (along && !results.length && snapshot) {
    detail = 'Arrivée à ' + km(tour.at(-1)[2] - progress);
  }
  $('summary').textContent = source + count + ' · ' + detail;
  if (offline || (!live && !fixedOrigin)) {
    const retry = element('button', '', offline ? 'Actualiser' : 'GPS');
    retry.onclick = () => (offline ? refresh() : call('locate'));
    $('summary').append(retry);
  }
}
function draw(reset) {
  markers.forEach((m) => m.marker?.remove());
  results.sort(compare);
  $('items').replaceChildren();
  markers = results.map((s) => {
    const row = makeRow(s);
    $('items').append(row);
    return { s, row };
  });
  if (reset) {
    $('items').scrollTop = 0;
    $('items').classList.remove('in');
    requestAnimationFrame(() => $('items').classList.add('in'));
  }
  select(results[0], false);
  if (results.length > maxAutomaticRoutes && !offline) {
    $('items').append(
      element(
        'p',
        'fine',
        'Calcul automatique sur 12 stations au maximum. Touchez une autre station pour calculer son trajet.',
      ),
    );
  }
  if (!results.length) {
    const finished = along && FuelPlan.nearFinish(tour, progress);
    const location = {
      disabled: ['La localisation du téléphone est désactivée.', 'Activer la localisation'],
      blocked: ['Android bloque la localisation pour HollyBike.', 'Ouvrir les réglages de HollyBike'],
      denied: ['Autorisez HollyBike à utiliser votre position.', 'Autoriser la localisation'],
      searching: ['Recherche du signal GPS…', 'Relancer la recherche'],
    }[locationIssue] || ['Position indisponible. Vérifiez le signal GPS.', 'Utiliser ma position'];
    const msg = !here
      ? location[0]
      : !snapshot
        ? fetching
          ? 'Chargement des prix…'
          : 'Prix indisponibles pour le moment.'
        : along && offTrack
          ? 'Rejoignez le tracé pour calculer les détours.'
          : finished
            ? 'À moins de 100 m de l’arrivée, cherchez une station à proximité.'
            : along
              ? 'Aucune station compatible à moins de 3 km du trajet restant.'
              : 'Aucune station compatible dans cette zone.';
    if (here && fetching && !snapshot) {
      summary();
      return;
    }
    const nearby = along && snapshot && (offTrack || finished);
    const retry = element(
      'button',
      'retry',
      !here
        ? location[1]
        : nearby
          ? 'Voir les stations à proximité'
          : snapshot
            ? 'Ajuster les filtres'
            : 'Réessayer',
    );
    retry.onclick = () =>
      !here ? call('locate') : nearby ? setMode(false) : snapshot ? $('settings').click() : refresh();
    $('items').append(element('p', '', msg), retry);
    if (along && snapshot && !nearby) {
      const local = element('button', 'retry', 'Chercher à proximité');
      local.onclick = () => setMode(false);
      $('items').append(local);
    }
  }
  summary();
  if (reset) {
    moved = false;
    frame(false);
  }
}
function controls() {
  const fuels = ['SP98', 'E10', 'SP95'];
  if (!fuels.includes(prefs.fuel)) fuels[2] = prefs.fuel;
  document.querySelectorAll('[data-f]').forEach((b, i) => {
    b.dataset.f = b.textContent = fuels[i];
    b.classList.toggle('on', fuels[i] === prefs.fuel);
    b.setAttribute('aria-pressed', fuels[i] === prefs.fuel);
  });
  $('settings').classList.toggle('on', prefs.card || prefs.avoid || prefs.recent);
  $('sort').lastElementChild.textContent = order;
  $('modes').hidden = tour.length < 2;
  $('near').setAttribute('aria-pressed', !along);
  $('along').setAttribute('aria-pressed', along);
}
function render(reset = true) {
  controls();
  const id = ++version;
  results = [];
  if (snapshot && here && !(along && offTrack)) {
    results = FuelAssistant.candidates(snapshot.stations, prefs, here, tour, progress, along, Date.now());
    for (const s of results) {
      s.identity = FuelBrands(s.brand);
      s.route = cache.get(s.key);
    }
  }
  planning.resetOrigin();
  planning.update();
  draw(reset);
  if (!offline && snapshot) scheduleRoutes(id);
}

// Keep the list usable while individual driving routes arrive. Limit automatic
// requests in cities. Remaining entries can be calculated on selection.
async function calculate(s, id) {
  s.pending = true;
  if (focused && s === active) details();
  updateRow(s);
  const route = await call('route', s.trip);
  if (route) {
    if (cache.size >= 100) cache.delete(cache.keys().next().value);
    cache.set(s.key, route);
  }
  if (id !== version) return;
  s.route = route;
  s.pending = false;
  updateRow(s);
  planning.update();
  if (focused && s === active) {
    details();
    showRoute();
    frame(true);
  }
}
async function scheduleRoutes(id) {
  if (calculating) return;
  calculating = true;
  for (const s of planning.queue()) {
    if (id !== version || document.hidden) break;
    if (!s.route && !s.pending) await calculate(s, id);
  }
  calculating = false;
  planning.update();
  if (id !== version) {
    if (!offline) scheduleRoutes(version);
    return;
  }
  if (!focused && $('items').scrollTop === 0 && results.length && results.some((s) => s.route)) {
    const old = markers.map((m) => m.s);
    results.sort(compare);
    if (results.some((s, i) => s !== old[i])) {
      const rects = new Map(markers.map((m) => [m.row, m.row.getBoundingClientRect().top]));
      markers.sort((a, b) => compare(a.s, b.s));
      for (const m of markers) $('items').append(m.row);
      const note = $('items').querySelector('p');
      if (note) $('items').append(note);
      if (!lowMotion)
        for (const { row } of markers) {
          const diff = rects.get(row) - row.getBoundingClientRect().top;
          if (diff)
            row.animate([{ transform: 'translateY(' + diff + 'px)' }, { transform: 'none' }], {
              duration: 280,
              easing: 'ease-out',
            });
        }
      select(results[0], false);
      if (!moved) frame(false);
    }
  }
}

// A correction can restore most of a loop while the GPS moves only a few
// metres. Refresh the missing route corridor in that case as well.
function needsCatalog() {
  return !lastSearch || FuelPlan.distance(here, lastSearch) > 5000 || searchProgress - progress > 5000;
}
async function refresh() {
  if (fetching || !here || document.hidden || focused) return;
  attempt = Date.now();
  fetching = true;
  if (!snapshot) {
    snapshot = await call('cached');
    offline = !!snapshot;
    if (snapshot && !focused) {
      $('feed').textContent = 'DGCCRF · ' + date(snapshot.fetchedAt);
      render();
    }
  }
  const start = here, from = progress;
  const next = await call('stations', FuelPlan.area(tour, start, from));
  fetching = false;
  offline = !next;
  if (next) {
    snapshot = next;
    lastSearch = start;
    searchProgress = from;
  }
  if (snapshot) $('feed').textContent = 'DGCCRF · ' + date(snapshot.fetchedAt);
  if (!focused) render(!moved);
  else delayedRefresh = true;
  if (next && needsCatalog()) refresh();
}
let lastFixTime = 0,
  lastCalculation,
  moved = false,
  previousAnimation,
  delayedRefresh = false;
function fuelPosition(point, issue) {
  locationIssue = issue;
  if (!point) {
    live = false;
    if (!here) draw(false);
    summary();
    return;
  }
  const lastProgress = progress;
  const first = !live;
  const wasOffTrack = offTrack;
  lastFixTime = Date.now();
  live = true;
  here = point;
  if (tour.length > 1) {
    // Signal recovery does not erase the last known pass through a crossing.
    const hit = FuelPlan.locate(tour, here, located ? progress : null);
    offTrack = hit.d > 800;
    if (!offTrack) {
      progress = hit.meters;
      located = true;
    }
  }
  movePosition();
  // Keep distance-to-stop live without querying the provider on every fix.
  const passed = along && results.some((s) => s.at < progress ||
    (s.entry < progress && s.entry > lastProgress && planning.recommended(s)));
  const finishChanged = along &&
    FuelPlan.nearFinish(tour, progress) !== FuelPlan.nearFinish(tour, lastProgress);
  if (
    first ||
    !lastCalculation ||
    wasOffTrack !== offTrack ||
    (along && Math.abs(progress - lastProgress) > 500) ||
    finishChanged ||
    passed ||
    FuelPlan.distance(here, lastCalculation) > 500
  ) {
    if (focused) delayedRefresh = true;
    else {
      lastCalculation = here;
      render(first);
    }
  } else if (along && !focused) {
    for (const s of results) {
      s.ahead = s.at - progress;
      updateRow(s);
    }
    planning.update();
    if (!results.length) summary();
  }
  if (needsCatalog() && (!offline || Date.now() - attempt > 60000)) refresh();
}

function movePosition() {
  if (!mapReady || !here) return;
  if (!positionMarker) {
    const me = element('div', 'me');
    me.innerHTML = '<svg viewBox="0 0 24 24"><path d="m12 2 9 19-9-5-9 5z"/></svg>';
    positionMarker = new maplibregl.Marker({ element: me }).setLngLat(here).addTo(map);
    return;
  }
  const from = positionMarker.getLngLat().toArray(),
    to = here;
  const start = performance.now();
  cancelAnimationFrame(previousAnimation);
  const duration = lowMotion || FuelPlan.distance(from, to) > 500 ? 0 : 680;
  function step(now) {
    const t = duration ? Math.min(1, (now - start) / duration) : 1;
    const ease = t * t * (3 - 2 * t);
    positionMarker.setLngLat([from[0] + (to[0] - from[0]) * ease, from[1] + (to[1] - from[1]) * ease]);
    if (t < 1) previousAnimation = requestAnimationFrame(step);
    else collisions();
  }
  step(start);
}
function mount(day) {
  const style = rideStyle(day, tour);
  style.layers.find((l) => l.id === 'path').paint['line-color'] = rideClub?.accent ?? (day ? '#00756a' : '#51dabe');
  style.sources.reserve = { type: 'geojson', data: empty };
  style.layers.push({
    id: 'reserve', source: 'reserve', type: 'line', layout: smooth,
    paint: { 'line-width': 5, 'line-color': rideClub?.action ?? (day ? '#c54810' : '#ff9858') },
  });
  style.sources.stop = { type: 'geojson', data: empty };
  for (const [width, color] of [
    [8, rideClub?.base ?? '#162b36'],
    [4.5, rideClub?.action ?? '#ff994f'],
  ]) {
    style.layers.push({
      id: 'stop' + width,
      source: 'stop',
      type: 'line',
      layout: { 'line-join': 'round', 'line-cap': 'round' },
      paint: { 'line-color': color, 'line-width': width },
    });
  }
  try {
    map = new maplibregl.Map({
      container: 'map',
      style,
      center: here || [2.4, 46.6],
      zoom: here ? 12 : 5,
      attributionControl: false,
      pixelRatio: Math.min(devicePixelRatio, 2),
    });
  } catch {
    // Station list and external navigation still work without WebGL.
    $('map').textContent = 'Fond de carte indisponible';
    return;
  }
  map.on('style.load', () => {
    map.addImage('ripples', ripples(), { pixelRatio: 2 });
    map.addImage('clearance', new ImageData(16, 16));
    mapReady = true;
    planning.update();
    movePosition();
    collisions();
    showRoute();
    frame(focused);
    map.on('movestart', (e) => {
      if (e.originalEvent) moved = true;
    });
    map.on('move', collisions);
    map.on('moveend', () => {
      for (const m of markers)
        if (m.host?.hidden) {
          m.marker.remove();
          m.host = m.btn = m.marker = null;
        }
    });
    map.on('resize', () => frame(focused));
  });
}
function setMode(onRoute) {
  along = onRoute;
  order = along ? planning.range() ? 'Conseillé' : 'Détour' : 'Durée';
  render();
}
function bind() {
  $('near').onclick = () => setMode(false);
  $('along').onclick = () => setMode(true);
  $('back').onclick = () => call('back');
  $('center').onclick = () => {
    if (!live && !fixedOrigin) call('locate');
    if (offline) refresh();
    render();
  };
  $('sources').onclick = () => {
    const imported = snapshot?.brandsImportedAt;
    $('brand-date').textContent = imported
      ? 'Référentiel importé le ' + new Date(imported).toLocaleDateString('fr-FR') + '.'
      : '';
    $('attribution').showModal();
  };
  $('settings').onclick = () => {
    for (const [key, val] of Object.entries(prefs)) {
      const input = $('options').elements.namedItem(key);
      if (!input) continue;
      if (input.type === 'checkbox') input.checked = val;
      else input.value = val;
    }
    $('filters').showModal();
  };
  const save = () => {
    call('preferences', prefs);
    planning.syncBike();
    if (along && planning.range()) order = 'Conseillé';
    render();
  };
  $('options').onsubmit = (e) => {
    e.preventDefault();
    for (const key of Object.keys(prefs)) {
      const input = $('options').elements.namedItem(key);
      if (!input) continue;
      prefs[key] =
        input.type === 'checkbox'
          ? input.checked
          : input.type === 'number'
            ? input.valueAsNumber
            : input.value;
    }
    $('filters').close();
    save();
  };
  for (const b of document.querySelectorAll('[data-f]'))
    b.onclick = () => {
      prefs.fuel = b.dataset.f;
      save();
    };
  for (const b of document.querySelectorAll('.dismiss')) b.onclick = () => b.closest('dialog').close();
  $('sort').onclick = () => {
    $('sorts').replaceChildren();
    for (const mode of along ? ['Détour', 'Trajet', 'Prix', 'Conseillé'] : ['Durée', 'Distance', 'Prix']) {
      const b = element('button', mode === order ? 'on' : '', mode);
      b.onclick = () => {
        order = mode;
        $('order').close();
        render();
      };
      $('sorts').append(b);
    }
    $('order').showModal();
  };
  for (const app of ['maps', 'waze'])
    $(app).onclick = async () => {
      if (!(await call('navigate', { app, id: active.id })))
        $('savings').textContent = 'Impossible de lancer la navigation.';
    };
  $('add-stop').onclick = async () => {
    if (!canStop(active) || !focused || document.hidden) return;
    const {id, entry, exit} = active;
    const name = [active.identity?.name || 'Station', active.ville].filter(Boolean).join(' · ');
    if (!(await call('stop', {id, name: name.slice(0, 80), entry, exit, token: active.route.token})))
      $('return-point').textContent = 'Détour indisponible. Actualisez les stations.';
  };
  $('details').onclose = () => {
    focused = false;
    showRoute();
    if (delayedRefresh || (lastCalculation && FuelPlan.distance(here, lastCalculation) > 500)) render(false);
    delayedRefresh = false;
    frame(false);
  };
  setInterval(() => {
    if (!document.hidden) refresh();
  }, 900000);
  setInterval(() => {
    if (live && Date.now() - lastFixTime > 90000) {
      live = false;
      summary();
    }
  }, 30000);
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && (!snapshot || Date.now() - snapshot.fetchedAt > 900000)) refresh();
    else if (!document.hidden && !offline) scheduleRoutes(version);
  });
  window.addEventListener('online', refresh);
}
function openFuel(track, options) {
  if (options.palette) {
    setFuelTheme(options.palette, $('app'), options.day);
    $('reserve-hint').textContent = 'Les hachures de la jauge indiquent la réserve.';
  }
  tour = track.points;
  guidance = !!options.guidance;
  startGuidance = !!options.startGuidance;
  along = !!options.along && tour.length > 1;
  located = tour.length > 1 && Number.isFinite(options.progress) &&
    options.progress >= 0 && options.progress <= tour.at(-1)[2];
  fixedOrigin = guidance && located;
  if (fixedOrigin) {
    live = true;
    lastFixTime = Date.now();
  }
  progress = located ? options.progress : 0;
  here = located ? FuelPlan.at(tour, progress) : tour[0]?.slice(0, 2);
  Object.assign(prefs, options.preferences);
  lowMotion = options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  $('app').classList.toggle('day', options.day);
  $('app').classList.toggle('reduced', lowMotion);
  document.querySelector('.kicker').textContent = options.title || 'HollyBike';
  bind();
  if (options.picker) {
    $('waze').hidden = $('maps').hidden = true;
    $('pick').hidden = false;
    $('pick').onclick = () => {
      if (!active) return;
      const name = [active.identity?.name || 'Station', active.ville].filter(Boolean).join(' · ');
      call('pick', {id: active.id, name: name.slice(0, 80)});
    };
  }
  planning.init(options);
  if (along) order = planning.range() ? 'Conseillé' : 'Détour';
  mount(options.day);
  refresh();
  render();
  return true;
}
