'use strict';
const $ = (id) => document.getElementById(id);
const paths = {
  route:
    'M6 9a3 3 0 1 1 0-6 3 3 0 1 1 0 6ZM6 9v7a3 3 0 1 0 6 0V8a3 3 0 1 1 6 0v7m0 0a3 3 0 1 1 0 6 3 3 0 0 1 0-6Z',
  sort: 'M3 8l4-4 4 4M7 4v16m6-4 4 4 4-4M17 20V4',
  clock: 'M12 22a10 10 0 1 0 0-20 10 10 0 1 0 0 20Zm0-16v6l4 2',
  map: 'M3 6l6-3 6 3 6-3v15l-6 3-6-3-6 3ZM9 3v15m6-12v15',
  up: 'M5 15l7-7 7 7',
  down: 'M5 9l7 7 7-7',
  handle: 'M6 6h12M6 12h12M6 18h12',
  edit: 'M4 20l5-1L21 7l-4-4L5 15ZM14 6l4 4',
  back: 'M20 12H4 M11 5l-7 7 7 7',
  close: 'M6 6l12 12M6 18 18 6',
  search: 'M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0Zm-2 6 6 6',
  undo: 'M9 5 3 11l6 6M4 11h10q7 0 7 8',
  redo: 'm15 5 6 6-6 6M20 11H10q-7 0-7 8',
  fit: 'M4 9V4h5 M15 4h5v5 M20 15v5h-5 M9 20H4v-5 M8 12h8 M12 8v8',
  expand: 'M4 10V4h6M14 4h6v6M20 14v6h-6M10 20H4v-6',
  shrink: 'M10 4v6H4M14 4v6h6M14 20v-6h6M10 20v-6H4',
  play: 'M7 4v16l13-8Z',
  check: 'm4 12 5 5L20 6',
  next: 'm9 6 6 6-6 6',
  download: 'M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4',
  settings:
    'M3 7h3m5 0h10M6 7a2.5 2.5 0 1 1 5 0 2.5 2.5 0 1 1-5 0ZM3 17h10m5 0h3m-8 0a2.5 2.5 0 1 1 5 0 2.5 2.5 0 1 1-5 0Z',
  via: 'M19 10q0 5-7 12Q5 15 5 10a7 7 0 1 1 14 0Zm-5 0a2 2 0 1 1-4 0 2 2 0 1 1 4 0Z',
  food: 'M5 3v5a3 3 0 1 0 6 0V3M8 3v18M19 21V3c-3 1-4 5-4 10h4',
  fuel: 'M3 21h12m-10 0V5a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v16M5 10h10m0 3h1a2 2 0 0 1 2 2v2a1.5 1.5 0 0 0 3 0V9l-3-4',
  pause: 'M3 9h14v6a5 5 0 0 1-5 5H8a5 5 0 0 1-5-5ZM17 10h2a3 3 0 1 1 0 6h-2M6 3v2m4-2v2m4-2v2',
  view: 'M2 19 10 5l5 8 3-4 5 10ZM7 11l3 2 3-2',
  flag: 'M4 22V3q4-2 8 0t7 0v11q-3 2-7 0t-8 0',
  loop: 'M20 8A9 9 0 1 0 21 15M20 3v6h-6',
  stars: 'M9 4l2.4 6.6L18 13l-6.6 2.4L9 22l-2.4-6.6L0 13l6.6-2.4L9 4ZM19 2v6m-3-3h6',
  plus: 'M4 12h16M12 4v16',
};
function el(tag, cls = '', text) {
  const n = document.createElement(tag);
  n.className = cls;
  if (text != null) n.textContent = text;
  return n;
}
function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const path = document.createElementNS(svg.namespaceURI, 'path');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('aria-hidden', 'true');
  path.setAttribute('d', paths[name]);
  if (name === 'play') path.setAttribute('fill', 'currentColor');
  svg.append(path);
  return svg;
}
for (const btn of document.querySelectorAll('[data-icon]')) btn.prepend(icon(btn.dataset.icon));
const action = (name, data) => window.flutter_inappwebview.callHandler('roadbook', name, data);
const routeCache = new Map();
const engine = Roadbook.routing((input) => action('route', input), routeCache);
const clone = (obj) => JSON.parse(JSON.stringify(obj));
const km = (m) =>
  m < 1000 ? Math.round(m) + ' m' : (m / 1000).toLocaleString('fr-FR', { maximumFractionDigits: 1 }) + ' km';
const time = (t) => new Date(t).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
const duration = (s) => {
  const min = Math.round(s / 60);
  return min < 60
    ? Math.max(1, min) + ' min'
    : Math.floor(min / 60) + ' h ' + String(min % 60).padStart(2, '0');
};
const accent = (s, i) =>
  i === 0
    ? 'var(--mint)'
    : s.kind === 'fuel' || i === doc.stops.length - 1
      ? 'var(--orange)'
      : s.kind === 'via'
        ? 'var(--mint)'
        : 'var(--blue)';
let doc,
  plan,
  viewer,
  reduced,
  day,
  map,
  loaded = false,
  pins = [],
  delay,
  draw,
  version = 0,
  toastTimer,
  working = false;
let club = null,
  draftState = 'idle',
  exiting = false;
let flight = null,
  saveQueue = Promise.resolve(),
  previousFit = true;
const undoStack = [],
  redoStack = [];
const animate = (ms) => (reduced ? 0 : ms);
function toast(message) {
  clearTimeout(toastTimer);
  $('toast').hidden = false;
  $('toast').textContent = message;
  toastTimer = setTimeout(() => ($('toast').hidden = true), 3300);
}
function message(text, error = false) {
  $('message').hidden = !text;
  $('message').textContent = text || '';
  $('message').disabled = !error;
  $('message').classList.toggle('error', error);
  $('book').classList.toggle('unroutable', error);
}
function draftStatus(state) {
  draftState = state;
  $('title').dataset.draft = state;
  const label = {
    saving: 'Enregistrement…',
    saved: 'Brouillon enregistré',
    failed: 'Brouillon non enregistré',
  }[state];
  if (label) $('title').title = label;
}
function persist() {
  const snapshot = clone(doc);
  draftStatus('saving');
  const write = saveQueue
    .then(() => action('draft', snapshot))
    .catch(() => false)
    .then((ok) => {
      if (saveQueue !== write) return;
      draftStatus(ok ? 'saved' : 'failed');
      if (!ok) toast('Brouillon non enregistré sur cet appareil.');
    });
  saveQueue = write;
}
function apply(next, remember = true, fitRoute = true, selected = null) {
  if (viewer || working || flight || exiting || !Roadbook.valid(next)) return;
  if (remember) {
    undoStack.push(doc);
    if (undoStack.length > 40) undoStack.shift();
    redoStack.length = 0;
  }
  doc = next;
  persist();
  calculate(fitRoute, selected);
}
function calculate(fitRoute = true, selected = null) {
  const id = ++version;
  previewCycle = null;
  if (plan?.cycle) lastCyclePlan = plan;
  clearTimeout(delay);
  engine.invalidate();
  const timed = !selected && Roadbook.retime(plan, doc);
  if (timed) {
    plan = timed;
    message(null);
    render();
    if (loaded) markers();
    return;
  }
  if (selected && selected.doc === doc) {
    // Use the exact route that was compared, even if the router is now offline.
    plan = selected;
    message(null);
    render();
    $('steps').scrollTop = 0;
    paint(true);
    fit();
    return;
  }
  plan = null;
  previousFit = fitRoute;
  const needsConsent = isCycle() && !consentForRoute;
  message(doc.stops.length < 2 || needsConsent ? null : 'Calcul de la route…');
  render();
  paint(false);
  if (fitRoute) fit();
  if (doc.stops.length < 2 || needsConsent) return;
  delay = setTimeout(async () => {
    try {
      const result = await engine.calculate(doc, (done, total) =>
        message('Calcul des tronçons · ' + done + ' / ' + total),
      );
      if (!result || id !== version) return;
      plan = result;
      message(null);
      render();
      paint(true);
      if (previousFit) fit();
    } catch (error) {
      if (id !== version) return;
      message(error.message + ' · Réessayer', true);
      if (isCycle()) $('steps').prepend(el('p', 'note', 'Déplacez un point ou conservez votre brouillon. Aucun calcul moto ne sera utilisé.'));
      if (Number.isInteger(error.leg)) {
        const row = $('steps').querySelectorAll('.step')[error.leg + 1];
        row?.classList.add('invalid');
        row?.scrollIntoView({ block: 'nearest' });
      }
    }
  }, 220);
}
function buttons() {
  $('undo').disabled = working || !undoStack.length;
  $('redo').disabled = working || !redoStack.length;
  $('order').disabled = working;
  $('add').disabled = working || doc.stops.length >= Roadbook.limits.stops;
  $('options').disabled = working;
  $('search').disabled = $('add').disabled;
  $('actions').setAttribute('aria-busy', String(working));
  $('fly').disabled = !plan || !loaded || working || !!previewCycle;
  $('export').disabled = !plan || working || !!previewCycle;
  $('save').disabled = !plan || working || !!previewCycle;
  $('fit').disabled = !doc.stops.length || !loaded;
}
function arrival(t, startTime = doc.start) {
  t = Math.round(t / 60000) * 60000;
  const date = new Date(t),
    start = new Date(startTime);
  const mid = (d) => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
  const days = (mid(date) - mid(start)) / 86400000;
  return time(t) + (days ? ' +' + days + 'j' : '');
}
function render() {
  buttons();
  const first = doc.stops.length < 2;
  $('book').classList.toggle('starting', first);
  if (first) setListMode(false);
  $('title').firstElementChild.textContent = [
    new Date(doc.start).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short' }),
    time(doc.start),
    isCycle() ? Roadbook.activities[doc.activity] : Roadbook.profiles[doc.profile],
  ].join(' · ');
  $('title').lastElementChild.textContent = doc.name;
  $('kms').textContent = plan ? km(plan.meters) : '—';
  $('duration').textContent = plan ? duration(plan.driving + plan.pauses) : '—';
  $('arrival').textContent = plan ? arrival(plan.finish) : '—';
  $('count').textContent = doc.stops.length + ' point' + (doc.stops.length === 1 ? '' : 's');
  const list = $('steps');
  const top = list.scrollTop;
  list.replaceChildren();
  if (first) {
    welcome(list);
    return;
  }
  if (isCycle()) cycleRoutePanel(list);
  doc.stops.forEach((s, i) => {
    const row = stepRow(s, i);
    row.onclick = () => select(i);
    list.append(row);
  });
  if (!viewer && !isLoop() && doc.stops.length < Roadbook.limits.stops) {
    const loop = button('Retour au départ', closeLoop, 'link');
    loop.prepend(icon('loop'));
    list.append(loop);
  }
  if (plan) {
    const note = el(
      'p',
      'note',
      duration(plan.driving) +
        ' de route' +
        (plan.pauses ? ' · ' + duration(plan.pauses) + ' de pause' : ' · Sans pause'),
    );
    note.style.marginTop = '10px';
    list.append(note);
    if (!isCycle() && doc.profile !== 'fast')
      list.append(
        el(
          'p',
          'note',
          !plan.alternatives
            ? 'Une seule route compatible.'
            : doc.profile === 'winding'
              ? 'Sélection selon les virages et les portions hors ville.'
              : plan.relief
                ? 'Sélection selon le relief et les portions hors ville.'
                : 'Relief indisponible · Sélection selon les portions hors ville.',
        ),
      );
  }
  list.scrollTop = top;
}
function stepRow(s, i) {
  const row = el('button', 'step');
  row.style.setProperty('--accent', accent(s, i));
  const badge = el('span', 'badge'),
    last = i && i === doc.stops.length - 1;
  badge.append(icon(s.kind === 'via' && (last || !i) ? 'flag' : s.kind));
  const label = el('span', 'name');
  const info = [!i ? 'Départ' : last ? 'Arrivée' : Roadbook.kinds[s.kind]];
  if ((!i || last) && s.kind !== 'via') info.push(Roadbook.kinds[s.kind]);
  if (i && plan) info.push(km(plan.schedule[i].meters));
  if (s.pause) info.push(duration(s.pause * 60).replaceAll(' ', ' '));
  label.append(el('b', '', s.name), el('small', '', info.join(' · ')));
  const clock = el('time', '', !i ? time(doc.start) : plan ? arrival(plan.schedule[i].arrival) : '—');
  if (s.pause && plan)
    clock.append(el('small', '', (last ? 'Fin ' : 'Reprise ') + arrival(plan.schedule[i].departure)));
  row.append(badge, label, clock, icon('next'));
  return row;
}
function markerButton(s, i) {
  const pin = el('button', 'pin');
  pin.style.setProperty('--accent', accent(s, i));
  pin.setAttribute('aria-label', 'Point ' + (i + 1) + ' · ' + s.name);
  const disc = el('span');
  if (s.kind !== 'via') disc.append(icon(s.kind));
  else if (i && i === doc.stops.length - 1) disc.append(icon('flag'));
  else disc.textContent = i + 1;
  pin.append(disc);
  pin.type = 'button';
  return pin;
}
function markers() {
  pins.forEach((pin) => pin.remove());
  pins = doc.stops.map((s, i) => {
    const element = markerButton(s, i);
    let dragged = 0;
    const pin = new maplibregl.Marker({ element, draggable: !viewer, clickTolerance: 5 })
      .setLngLat(s.point)
      .addTo(map);
    pin.on('dragstart', () => {
      dragged = Infinity;
    });
    pin.on('dragend', () => {
      dragged = performance.now();
      if (working || flight || $('sheet').open) {
        pin.setLngLat(s.point);
        return;
      }
      const next = clone(doc);
      next.stops[i].point = pin
        .getLngLat()
        .wrap()
        .toArray()
        .map((n) => +n.toFixed(6));
      apply(next, true, false);
    });
    element.onclick = (e) => {
      e.stopPropagation();
      if (performance.now() - dragged > 300) openPin(i);
    };
    return pin;
  });
  groupPins();
}
// Group by distance on the screen, including the two ends of a loop.
// Do this only when the camera settles, never on every animation frame.
let pinGroups = [];
function groupPins() {
  if (!loaded || flight || !pins.length || pins.length !== doc.stops.length) return;
  pinGroups = [];
  const centers = [];
  pins.forEach((pin, i) => {
    const pixel = map.project(pin.getLngLat());
    const near = centers.find((c) => pixel.dist(c.pixel) < 44);
    if (near) {
      pinGroups[near.index].push(i);
      return;
    }
    centers.push({ pixel, index: i });
    pinGroups[i] = [i];
  });
  pins.forEach((pin, i) => {
    const group = pinGroups[i];
    const node = pin.getElement();
    node.hidden = !group;
    if (!group) return;
    const many = group.length > 1;
    if (node.classList.contains('grouped') === many && (!many || node.dataset.size === String(group.length)))
      return;
    node.classList.toggle('grouped', many);
    pin.setDraggable(!many && !viewer);
    if (many) {
      node.dataset.size = group.length;
      node.setAttribute('aria-label', group.length + ' points proches');
      const badge = el('span');
      badge.append(icon('via'), String(group.length));
      node.replaceChildren(badge);
    } else {
      const single = markerButton(doc.stops[i], i);
      node.setAttribute('aria-label', single.getAttribute('aria-label'));
      node.replaceChildren(single.firstElementChild);
    }
  });
}
function openPin(i) {
  if (working || flight) return;
  const group = pinGroups[i];
  if (!group || group.length === 1) return select(i);
  const form = sheet('Points proches');
  form.className = 'near-points';
  for (const index of group) {
    const row = stepRow(doc.stops[index], index);
    row.type = 'button';
    row.onclick = () => {
      if (viewer) $('sheet').close();
      select(index);
    };
    form.append(row);
  }
  if (group.some((index) => FuelPlan.distance(doc.stops[i].point, doc.stops[index].point) >= 20)) {
    form.append(
      routeButton('Voir de plus près', 'expand', () => {
        $('sheet').close();
        const bounds = group.reduce((b, j) => b.extend(doc.stops[j].point), new maplibregl.LngLatBounds());
        map.fitBounds(bounds, {
          padding: Math.min(90, $('scene').clientHeight / 3),
          maxZoom: 17,
          duration: animate(520),
        });
      }),
    );
  }
}
function fit(route = plan) {
  if (!loaded || !doc.stops.length || flight) return;
  if (doc.stops.length === 1) {
    map.easeTo({ center: doc.stops[0].point, zoom: Math.max(12, map.getZoom()), duration: animate(520) });
    return;
  }
  const points = route?.line || doc.stops.map((s) => s.point);
  const bounds = points.reduce((b, p) => b.extend(p), new maplibregl.LngLatBounds());
  const h = $('scene').clientHeight;
  if (h < 100) return;
  const compact = matchMedia('(max-height: 700px)').matches;
  map.fitBounds(bounds, {
    padding: {
      top: compact ? Math.min(134, h * 0.44) : Math.min(100, h * 0.3),
      bottom: Math.min(100, h * 0.36),
      left: 36,
      right: compact ? 36 : 72,
    },
    maxZoom: 15,
    bearing: 0,
    pitch: 0,
    duration: animate(560),
  });
}
function paint(reveal) {
  club?.render();
  if (!loaded) return;
  cancelAnimationFrame(draw);
  markers();
  map
    .getSource('route')
    .setData(
      plan ? { type: 'LineString', coordinates: plan.line } : { type: 'FeatureCollection', features: [] },
    );
  if (!plan) return;
  const color = rideClub?.accent ?? (day ? '#008168' : '#5cf5cd');
  if (!reveal || reduced) {
    map.setPaintProperty('path', 'line-gradient', null);
    return;
  }
  const start = performance.now();
  function frame(t) {
    const f = Math.min(1, Math.max(0, (t - start) / 750));
    const k = 1 - Math.pow(1 - f, 3);
    map.setPaintProperty(
      'path',
      'line-gradient',
      f === 1 ? null : ['step', ['line-progress'], color, k, 'rgba(0,0,0,0)'],
    );
    if (f < 1) draw = requestAnimationFrame(frame);
  }
  draw = requestAnimationFrame(frame);
}
function createMap() {
  const fallback = () => {
    loaded = false;
    $('noMap').hidden = false;
    buttons();
  };
  try {
    const style = rideStyle(day, []);
    // Keep landmarks visible at the initial country-wide zoom.
    style.layers.find((layer) => layer.id === 'cities').minzoom = 3;
    style.sources.route.lineMetrics = true;
    style.layers.find((l) => l.id === 'path').paint['line-color'] = rideClub?.accent ?? (day ? '#008168' : '#5cf5cd');
    map = new maplibregl.Map({
      container: 'map',
      style,
      center: doc.stops[0]?.point || [2.45, 46.6],
      zoom: doc.stops.length ? 10 : 4.48,
      dragRotate: false,
      attributionControl: false,
      pixelRatio: Math.min(devicePixelRatio, 2),
    });
    map.doubleClickZoom.disable();
    map.on('style.load', () => {
      map.addImage('ripples', ripples(), { pixelRatio: 2 });
      map.addImage('clearance', new ImageData(16, 16));
      loaded = true;
      $('noMap').hidden = true;
      buttons();
      paint(true);
      fit();
      club?.ready();
    });
    map.on('movestart', (event) => {
      // Programmatic jumpTo events have no original gesture. A real pan or
      // pinch takes over the viewport, while the bike continues on its route.
      if (flight && event.originalEvent) flight.manual = true;
    });
    map.on('moveend', () => {
      groupPins();
      club?.render();
    });
    map.on('click', (e) => {
      if (!loaded || viewer || working || flight || $('sheet').open) return;
      if (e.originalEvent.target.closest('.pin, .club-marker')) return;
      const point = e.lngLat
        .wrap()
        .toArray()
        .map((v) => +v.toFixed(6));
      if (pickForEditor(point)) return;
      if (!club?.pick(point)) pointEditor({ point });
    });
    map.on('webglcontextlost', () => {
      stopFlight();
      fallback();
    });
    map.on('webglcontextrestored', () => {
      loaded = true;
      $('noMap').hidden = true;
      buttons();
      paint(false);
    });
    new ResizeObserver(() => {
      map.resize();
      if (flight || pickingStop || isListMode()) return;
      if (club?.standalone) club.ready();
      else fit();
    }).observe($('scene'));
    setTimeout(() => {
      if (!loaded) fallback();
    }, 10000);
  } catch {
    fallback();
  }
}

function sheet(title) {
  cancelLookup();
  $('form').className = '';
  $('heading').textContent = title;
  $('form').replaceChildren();
  $('form').onsubmit = (e) => e.preventDefault();
  if (!$('sheet').open) $('sheet').showModal();
  $('sheet').scrollTop = 0;
  return $('form');
}
function button(label, fn, cls = 'soft') {
  const b = el('button', cls, label);
  b.type = 'button';
  b.onclick = fn;
  return b;
}
function submit(label, onSave) {
  const b = el('button', 'copper', label);
  b.type = 'submit';
  $('form').onsubmit = (e) => {
    e.preventDefault();
    onSave();
  };
  $('form').append(b);
}
function input(parent, label, value, type = 'text') {
  const wrap = el('label', '', label),
    field = el('input');
  field.type = type;
  if (type === 'checkbox') {
    wrap.className = 'switch';
    field.checked = value;
  } else {
    field.value = value;
    field.required = true;
    field.maxLength = 80;
  }
  wrap.append(field);
  parent.append(wrap);
  return field;
}
function choices(parent, options, initial, choose) {
  const box = el('div', 'choices');
  for (const [key, label] of Object.entries(options)) {
    const b = button(
      label,
      () => {
        for (const other of box.children) other.setAttribute('aria-pressed', String(other === b));
        choose(key);
      },
      'chip',
    );
    if (paths[key]) b.prepend(icon(key));
    b.setAttribute('aria-pressed', String(key === initial));
    box.append(b);
  }
  parent.append(box);
}
function accept(next, fitRoute = true) {
  if (!Roadbook.valid(next)) {
    $('form').querySelector('.validation')?.remove();
    const issue = el('p', 'issue validation', 'Vérifiez les noms, la date et la durée des pauses.');
    issue.setAttribute('role', 'alert');
    $('form').append(issue);
    issue.scrollIntoView({ block: 'nearest' });
    return;
  }
  $('sheet').close();
  apply(next, true, fitRoute);
}
function select(i) {
  if (working || flight) return;
  const s = doc.stops[i];
  if (viewer && loaded && !isListMode())
    map.easeTo({ center: s.point, zoom: Math.max(map.getZoom(), 12), duration: animate(520) });
  if (viewer) {
    if (!plan.schedule) return;
    toast(
      s.name +
        ' · ' +
        arrival(plan.schedule[i].arrival) +
        (s.pause ? ' → ' + arrival(plan.schedule[i].departure) : ''),
    );
  } else pointEditor(s, i);
}
function settings() {
  if (working || viewer) return;
  const next = clone(doc);
  const form = sheet('Mon roadbook');
  form.append(practiceButton());
  const name = input(form, 'Nom du parcours', doc.name);
  const dt = new Date(doc.start);
  const start = input(
    form,
    'Date et heure de départ',
    new Date(dt.getTime() - dt.getTimezoneOffset() * 60000).toISOString().slice(0, 16),
    'datetime-local',
  );
  start.min = '1970-01-02T00:00';
  start.max = '2099-12-30T23:59';
  if (isCycle()) {
    form.append(el('p', 'note', cycleNotice));
    submit('Appliquer', () => accept({ ...next, name: name.value.trim(), start: new Date(start.value).getTime() }));
  } else {
  form.append(el('b', 'caption', 'Type de route'));
  const note = el('p', 'note');
  const explain = (p) => {
    next.profile = p;
    note.textContent = {
      fast: 'Temps de route le plus court parmi les variantes disponibles.',
      winding: 'Privilégie les virages hors agglomération, avec un détour limité.',
      scenic: 'Compare le relief et les routes hors ville. Les points de vue ne sont pas garantis.',
    }[p];
  };
  choices(form, Roadbook.profiles, doc.profile, explain);
  explain(doc.profile);
  form.append(note);
  const highways = input(form, 'Éviter les autoroutes', doc.avoidHighways, 'checkbox');
  const tolls = input(form, 'Éviter les péages', doc.avoidTolls, 'checkbox');
  form.append(
    el(
      'p',
      'note',
      'Réseau routier français · Calcul IGN. Les horaires incluent les pauses, hors trafic en temps réel.',
    ),
  );
  submit('Appliquer', () => {
    if (!name.value.trim()) {
      name.focus();
      return;
    }
    accept({
      ...next,
      name: name.value.trim(),
      start: new Date(start.value).getTime(),
      avoidHighways: highways.checked,
      avoidTolls: tolls.checked,
    });
  });
  }
  if (doc.stops.length) {
    form.append(loopButton());
    form.append(
      button(
        'Nouveau parcours',
        () => {
          const blank = sheet('Repartir de zéro ?');
          blank.append(
            el(
              'p',
              'note',
              'Les points du brouillon seront effacés. Les parcours déjà ajoutés à la sortie resteront disponibles.',
            ),
          );
          submit('Effacer les points', () => accept({ ...doc, stops: [] }));
        },
        'danger',
      ),
    );
  }
}
function economy() {
  if (reduced) return true;
  const saved = readMapEconomy();
  if (saved != null) return saved;
  if (navigator.deviceMemory < 4 || navigator.hardwareConcurrency <= 4) return true;
  try {
    const gl = map.getCanvas().getContext('webgl2');
    if (!gl) return true;
    const info = gl.getExtension('WEBGL_debug_renderer_info');
    return !!info && /swiftshader|llvmpipe|software/i.test(gl.getParameter(info.UNMASKED_RENDERER_WEBGL));
  } catch {
    return true;
  }
}
function clearFlightTerrain() {
  if (map.getTerrain()) map.setTerrain(null);
  if (map.getSource('flight-dem')) map.removeSource('flight-dem');
}
function stopFlight() {
  if (!flight) return;
  cancelAnimationFrame(flight.frame);
  flight.marker.remove();
  flight = null;
  $('book').classList.remove('flying');
  $('cinema').hidden = true;
  $('flightEco').onclick = null;
  map.stop();
  clearFlightTerrain();
  map.setPixelRatio(Math.min(devicePixelRatio, 2));
  map.jumpTo({ pitch: 0, bearing: 0 });
  map.resize();
  fit();
}
function fly() {
  if (!loaded || !plan || flight || working) return;
  $('book').classList.add('flying');
  $('cinema').hidden = false;
  map.stop();
  map.resize();
  let light;
  const ride = (flight = {
    marker: new maplibregl.Marker({ element: el('div', 'bike') }).setLngLat(plan.line[0]).addTo(map),
  });
  const total = plan.length,
    span = Math.min(45000, Math.max(12000, total * 0.45));
  let angle,
    rendered = 0,
    last = 0,
    previous = 0,
    elapsed = 0,
    slow = 0;
  function quality(eco) {
    light = eco;
    slow = 0;
    last = 0;
    angle = undefined;
    $('flightEco').setAttribute('aria-pressed', light);
    map.setPixelRatio(light ? 1 : Math.min(devicePixelRatio, 2));
    if (!light) {
      try {
        // Keep the hillshade tiles independent from the elevated camera mesh.
        map.addSource('flight-dem', { ...map.getStyle().sources.shading });
        map.setTerrain({ source: 'flight-dem', exaggeration: 1.35 });
      } catch {
        /* The pitched camera also works without a terrain mesh. */
      }
      return;
    }
    clearFlightTerrain();
    if (ride.manual) return;
    const bounds = plan.line.reduce((b, p) => b.extend(p), new maplibregl.LngLatBounds());
    map.fitBounds(bounds, {
      padding: { left: 44, right: 44, top: 65, bottom: 132 },
      pitch: reduced ? 0 : 30,
      bearing: 0,
      maxZoom: 15,
      duration: 0,
    });
  }
  function tick(now) {
    if (flight !== ride) return;
    const dt = previous ? now - previous : 0;
    previous = now;
    // Do not jump past the start or skip a stretch after a slow DEM tile.
    if (!light && dt > 105 && ++slow >= 3) quality(true);
    elapsed += Math.min(100, dt);
    const t = Math.min(1, elapsed / span);
    if (!last || now - last >= (light ? 66 : 32) || t === 1) {
      const distance = t * total;
      const i = plan.sections.findIndex((section) => plan.track[section.end][2] >= distance);
      $('flyingTo').textContent = doc.stops[i + 1].name + ' · ' + km(distance);
      $('flight').value = t;
      if (!light && !ride.manual) {
        const pose = Roadbook.flightPose(plan.track, distance, angle, (elapsed - rendered) / 1000);
        angle = pose.camera.bearing;
        rendered = elapsed;
        ride.marker.setLngLat(pose.point);
        map.jumpTo(pose.camera);
      } else ride.marker.setLngLat(FuelPlan.at(plan.track, distance));
      last = now;
    }
    if (t < 1) ride.frame = requestAnimationFrame(tick);
    else
      setTimeout(() => {
        if (flight === ride) stopFlight();
      }, 900);
  }
  quality(economy());
  const ecoButton = $('flightEco');
  ecoButton.disabled = reduced;
  ecoButton.onclick = () => {
    quality(!light);
    saveMapEconomy(light);
  };
  ride.frame = requestAnimationFrame(tick);
}
function backInRoadbook() {
  if ($('sheet').open) {
    $('sheet').close();
    return true;
  }
  if (flight) {
    stopFlight();
    return true;
  }
  if (pickForEditor(null) || club?.cancel()) return true;
  if (isListMode()) {
    setListMode(false);
    return true;
  }
  if (club?.standalone) return false;
  if ($('book').classList.contains('large')) {
    $('expand').click();
    return true;
  }
  if (working || exiting) return true;
  if (draftState === 'saving' || draftState === 'failed') {
    exitEditor();
    return true;
  }
  return false;
}
async function exitEditor() {
  if (exiting) return;
  exiting = true;
  await saveQueue;
  exiting = false;
  if (draftState === 'failed') {
    const warning = sheet('Brouillon non enregistré');
    warning.append(
      el('p', 'note', 'Les dernières modifications risquent d’être perdues si vous quittez maintenant.'),
      button(
        'Réessayer',
        () => {
          $('sheet').close();
          persist();
        },
        'copper',
      ),
      button('Continuer à modifier', () => $('sheet').close()),
      button('Quitter sans enregistrer', () => action('back'), 'danger'),
    );
    return;
  }
  action('back');
}
async function publish(type) {
  if (!plan || working || flight) return;
  working = true;
  buttons();
  try {
    await saveQueue;
    const data = type === 'export' ? Roadbook.gpx(plan) : Roadbook.feature(plan);
    const ok = await action(type, data);
    if (!ok)
      toast(
        type === 'save'
          ? 'Ajout impossible. Votre parcours reste modifiable.'
          : 'Export annulé ou indisponible.',
      );
  } catch {
    toast('Action impossible. Réessayez.');
  } finally {
    working = false;
    buttons();
  }
}
function openRoadbook(options) {
  if (doc) return false;
  if (options.placesOnly) options = { ...options, name: 'Lieux du club', start: Date.now(), draft: null };
  day = options.day;
  if (options.palette) setRideClub(options.palette, document.documentElement, day);
  reduced = options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  const suppliesOnly = options.supplyTrack && Roadbook.cycling(options);
  viewer = !!options.file || !!suppliesOnly;
  if (suppliesOnly) {
    const track = options.supplyTrack;
    doc = { name: options.name.trim().slice(0, 80), activity: options.activity, start: options.start,
      profile: 'fast', avoidHighways: true, avoidTolls: true,
      stops: [track[0], track.at(-1)].map((p, i) => ({
        name: i ? 'Arrivée' : 'Départ', point: p.slice(0, 2), kind: 'via', pause: 0,
      })),
    };
    plan = { doc, track, line: track.map(p => p.slice(0, 2)) };
  } else if (viewer) {
    plan = Roadbook.read(options.file);
    doc = plan.doc;
  } else
    doc = Roadbook.valid(options.draft)
      ? options.draft
      : {
          activity: options.activity ?? 'moto',
          name: options.name.trim().slice(0, 80) || 'Ma balade',
          start: options.start,
          profile: 'winding',
          avoidHighways: true,
          avoidTolls: true,
          stops: [],
        };
  if (!viewer && !options.draft?.activity && options.activity) doc = { ...doc, activity: options.activity };
  if (!Roadbook.valid(doc)) return false;
  document.documentElement.classList.toggle('day', day);
  document.documentElement.classList.toggle('reduced', reduced);
  $('book').classList.toggle('viewer', viewer);
  $('dismiss').onclick = () => $('sheet').close();
  $('back').onclick = () => {
    if (!backInRoadbook()) exitEditor();
  };
  initEditor(options);
  $('fit').onclick = fit;
  $('fly').onclick = fly;
  $('stopFly').onclick = stopFlight;
  $('expand').onclick = () => {
    const big = $('book').classList.toggle('large');
    $('expand').replaceChildren(icon(big ? 'shrink' : 'expand'));
    $('expand').setAttribute('aria-label', big ? 'Réduire la carte' : 'Agrandir la carte');
  };
  $('undo').onclick = () => {
    redoStack.push(doc);
    apply(undoStack.pop(), false);
  };
  $('redo').onclick = () => {
    undoStack.push(doc);
    apply(redoStack.pop(), false);
  };
  $('options').onclick = settings;
  $('title').onclick = viewer ? fit : settings;
  $('search').onclick = () => search();
  $('export').onclick = () => publish('export');
  if (options.library) $('save').replaceChildren(icon('check'), 'Enregistrer');
  $('save').onclick = () => review(options.library);
  $('message').onclick = () => calculate();
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) stopFlight();
  });
  if (options.club && !viewer) club = createClubPlaces(options.placesOnly);
  if (suppliesOnly) {
    $('title').firstElementChild.textContent = 'RAVITAILLEMENT';
    $('title').lastElementChild.textContent = doc.name;
    for (const id of ['bar', 'summary', 'actions', 'fly']) $(id).hidden = true;
    showSupplies(options.supplies, options.supplyError);
  } else if (viewer) render();
  else if (!club?.standalone) calculate();
  createMap();
  if (!viewer) {
    loopConsumption = options.consumption;
    if (options.generate) openGenerator();
  }
  return true;
}
