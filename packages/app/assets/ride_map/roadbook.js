'use strict';
const $ = (id) => document.getElementById(id);
const paths = {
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
let club = null;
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
}
function persist() {
  const data = clone(doc);
  saveQueue = saveQueue
    .then(() => action('draft', data))
    .then((ok) => {
      if (!ok) toast('Brouillon non enregistré sur cet appareil.');
    })
    .catch(() => toast('Brouillon non enregistré sur cet appareil.'));
}
function apply(next, remember = true, fitRoute = true, selected = null) {
  if (viewer || working || flight || !Roadbook.valid(next)) return;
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
  clearTimeout(delay);
  engine.invalidate();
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
  message(doc.stops.length < 2 ? null : 'Calcul de la route…');
  render();
  paint(false);
  if (fitRoute) fit();
  if (doc.stops.length < 2) return;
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
      if (id === version) message(error.message + ' · Réessayer', true);
    }
  }, 220);
}
function buttons() {
  $('undo').disabled = working || !undoStack.length;
  $('redo').disabled = working || !redoStack.length;
  $('loop').hidden =
    doc.stops.length < 2 || FuelPlan.distance(doc.stops[0].point, doc.stops.at(-1).point) < 20;
  $('fly').disabled = !plan || !loaded || working;
  $('export').disabled = !plan || working;
  $('save').disabled = !plan || working;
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
  $('title').firstElementChild.textContent =
    'ROADBOOK · ' +
    new Date(doc.start).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short' }).toUpperCase();
  $('title').lastElementChild.textContent = doc.name;
  $('kms').textContent = plan ? km(plan.meters) : '—';
  $('duration').textContent = plan ? duration(plan.driving + plan.pauses) : '—';
  $('arrival').textContent = plan ? arrival(plan.finish) : '—';
  $('count').textContent = doc.stops.length + ' point' + (doc.stops.length === 1 ? '' : 's');
  $('options').lastElementChild.textContent = Roadbook.profiles[doc.profile];
  const list = $('steps');
  list.replaceChildren();
  if (doc.stops.length === 1 && !viewer)
    list.append(el('p', 'note', 'Touchez la carte ou recherchez votre arrivée.'));
  if (!doc.stops.length) {
    const add = el('button', 'empty', 'Choisir le départ');
    add.prepend(icon('via'));
    add.append(el('small', '', 'Touchez la carte ou recherchez une adresse'));
    add.onclick = search;
    if (!viewer) list.append(loopButton());
    list.append(add);
  }
  doc.stops.forEach((s, i) => {
    const row = el('button', 'step');
    row.style.setProperty('--accent', accent(s, i));
    const badge = el('span', 'badge'),
      last = i && i === doc.stops.length - 1;
    badge.append(icon(s.kind === 'via' && (last || !i) ? 'flag' : s.kind));
    const label = el('span', 'name');
    const info = [!i ? 'Départ' : last ? 'Arrivée' : Roadbook.kinds[s.kind]];
    if ((!i || last) && s.kind !== 'via') info.push(Roadbook.kinds[s.kind]);
    if (i && plan) info.push(km(plan.schedule[i].meters));
    if (s.pause) info.push('+' + s.pause + ' min');
    label.append(el('b', '', s.name), el('small', '', info.join(' · ')));
    row.append(
      badge,
      label,
      el('time', '', !i ? time(doc.start) : plan ? arrival(plan.schedule[i].arrival) : '—'),
      icon('next'),
    );
    row.onclick = () => select(i);
    list.append(row);
  });
  if (doc.stops.length && !viewer) {
    const add = el('button', 'soft', 'Ajouter un point');
    add.prepend(icon('plus'));
    add.style.width = '100%';
    add.style.marginTop = '16px';
    add.onclick = search;
    list.append(add);
  }
  if (plan) {
    const note = el(
      'p',
      'note',
      duration(plan.driving) + ' de route · ' + Math.round(plan.pauses / 60) + ' min de pause',
    );
    note.style.marginTop = '10px';
    list.append(note);
    if (doc.profile !== 'fast')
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
      if (working) {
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
      if (performance.now() - dragged > 300) select(i);
    };
    return pin;
  });
}
function fit() {
  if (!loaded || !doc.stops.length || flight) return;
  if (doc.stops.length === 1) {
    map.easeTo({ center: doc.stops[0].point, zoom: Math.max(12, map.getZoom()), duration: animate(520) });
    return;
  }
  const points = plan ? plan.line : doc.stops.map((s) => s.point);
  const bounds = points.reduce((b, p) => b.extend(p), new maplibregl.LngLatBounds());
  const h = $('scene').clientHeight;
  const compact = club && matchMedia('(max-height: 700px)').matches;
  map.fitBounds(bounds, {
    padding: {
      top: compact ? Math.min(134, h * 0.45) : Math.min(96, h * 0.28),
      bottom: club ? Math.min(94, h * 0.32) : Math.min(69, h * 0.2),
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
  const color = day ? '#008168' : '#5cf5cd';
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
    style.sources.route.lineMetrics = true;
    style.layers.find((l) => l.id === 'path').paint['line-color'] = day ? '#008168' : '#5cf5cd';
    map = new maplibregl.Map({
      container: 'map',
      style,
      center: doc.stops[0]?.point || [2.45, 46.6],
      zoom: doc.stops.length ? 10 : 4.7,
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
    map.on('moveend', () => club?.render());
    map.on('click', (e) => {
      if (!loaded || viewer || working || flight || $('sheet').open) return;
      if (e.originalEvent.target.closest('.pin, .club-marker')) return;
      const point = e.lngLat.wrap().toArray().map((v) => +v.toFixed(6));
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
      if (!flight) fit();
    }).observe($('scene'));
    setTimeout(() => {
      if (!loaded) fallback();
    }, 10000);
  } catch {
    fallback();
  }
}

function sheet(title) {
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
  if (!Roadbook.valid(next)) return;
  $('sheet').close();
  apply(next, true, fitRoute);
}
function select(i) {
  if (working || flight) return;
  const s = doc.stops[i];
  if (loaded) map.easeTo({ center: s.point, zoom: Math.max(map.getZoom(), 12), duration: animate(520) });
  if (viewer) {
    toast(
      s.name +
        ' · ' +
        arrival(plan.schedule[i].arrival) +
        (s.pause ? ' → ' + arrival(plan.schedule[i].departure) : ''),
    );
  } else pointEditor(s, i);
}
function pointEditor(stop, index = -1, insertAt = null) {
  const adding = index < 0;
  if (adding && doc.stops.length >= Roadbook.limits.stops) {
    toast('24 points maximum par étape');
    return;
  }
  const next = clone(doc);
  const form = sheet(adding ? 'Nouveau point' : 'Point ' + (index + 1));
  const suggested = !doc.stops.length ? 'Départ' : 'Passage ' + (doc.stops.length + 1);
  const label = input(form, 'Nom du lieu', stop.name || suggested);
  let kind = stop.kind || 'via';
  const minutes = { via: 0, pause: 15, food: 60, view: 10, fuel: 10 };
  let point = stop.point;
  const station = button('Choisir une station sur la carte', async () => {
    station.disabled = true;
    try {
      // Only a confirmed selection changes this draft. The route and detour
      // are recalculated by the normal editor when the point is accepted.
      const path = plan?.track || [[...point, 0]];
      const result = await action('station', path);
      if (!result || !station.isConnected || !$('sheet').open) return;
      point = result.point;
      label.value = result.name;
      station.textContent = 'Changer de station';
    } finally {
      station.disabled = false;
    }
  });
  station.hidden = kind !== 'fuel';
  choices(form, Roadbook.kinds, kind, (k) => {
    station.hidden = k !== 'fuel';
    if (label.value === suggested || label.value === Roadbook.kinds[kind]) label.value = Roadbook.kinds[k];
    if (+pause.value === minutes[kind]) pause.value = minutes[k];
    kind = k;
  });
  form.append(station);
  const row = el('div', 'row');
  form.append(row);
  const pause = input(row, 'Pause en minutes', stop.pause ?? 0, 'number');
  pause.min = 0;
  pause.max = 360;
  pause.step = 1;
  const wrap = el('label', '', 'Position');
  const place = el('select');
  const count = next.stops.length + Number(adding);
  for (let i = 0; i < count; i++)
    place.add(new Option(i === 0 ? '1 · Départ' : i === count - 1 ? i + 1 + ' · Arrivée' : String(i + 1), i));
  place.value = adding ? (insertAt ?? count - 1) : index;
  wrap.append(place);
  row.append(wrap);
  form.append(el('p', 'note', 'Pour déplacer le repère, faites-le glisser sur la carte.'));
  submit(adding ? 'Ajouter le point' : 'Enregistrer', () => {
    if (!label.value.trim()) {
      label.focus();
      return;
    }
    if (!adding) next.stops.splice(index, 1);
    next.stops.splice(+place.value, 0, {
      name: label.value.trim(),
      point,
      kind,
      pause: +pause.value,
    });
    accept(next);
    if (adding && +place.value === count - 1) $('steps').scrollTop = $('steps').scrollHeight;
  });
  if (!adding)
    form.append(
      button(
        'Supprimer ce point',
        () => {
          next.stops.splice(index, 1);
          accept(next);
        },
        'danger',
      ),
    );
}
function settings() {
  if (working || viewer) return;
  const next = clone(doc);
  const form = sheet('Mon roadbook');
  form.append(loopButton());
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
  if (doc.stops.length)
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
function search(onPick) {
  if (viewer || working) return;
  const form = sheet('Trouver un lieu');
  const query = input(form, 'Ville, adresse ou lieu-dit', '', 'search');
  query.placeholder = 'Ex. Col du Granier';
  query.minLength = 3;
  const results = el('div');
  results.id = 'results';
  let request = 0;
  submit('Rechercher', async () => {
    const id = ++request;
    results.textContent = 'Recherche en cours…';
    try {
      const url = new URL('https://data.geopf.fr/geocodage/search');
      url.search = new URLSearchParams({ q: query.value.trim(), index: 'address,poi', limit: 6 });
      const response = await fetch(url, { credentials: 'omit', signal: AbortSignal.timeout(9000) });
      if (!response.ok) throw new Error();
      const data = await response.json();
      if (id !== request) return;
      results.replaceChildren();
      for (const f of data.features) {
        const p = f.properties;
        const name = String(p.label || p.toponym || p.name || '')
          .trim()
          .slice(0, 80);
        if (!name || f.geometry?.type !== 'Point') continue;
        const point = f.geometry.coordinates.slice(0, 2);
        const info = [name, p.label ? null : p.postcode].filter(Boolean).join(' · ');
        const pick = button(
          info,
          () => {
            if (loaded) map.easeTo({ center: point, zoom: 13, duration: animate(500) });
            if (typeof onPick === 'function') onPick({ name, point });
            else pointEditor({ name, point });
          },
          '',
        );
        pick.prepend(icon('via'));
        results.append(pick);
      }
      if (!results.children.length) results.textContent = 'Aucun résultat. Précisez la commune.';
    } catch {
      if (id === request)
        results.textContent = 'Recherche indisponible. Touchez la carte pour placer le point.';
    }
  });
  form.append(
    results,
    el('p', 'note', 'Recherche Géoplateforme IGN · Vous pouvez aussi toucher directement la carte.'),
  );
  query.focus();
}
function economy() {
  if (reduced || navigator.deviceMemory < 4 || navigator.hardwareConcurrency <= 4) return true;
  try {
    if (localStorage.getItem('hollybike.ride.eco') === '1') return true;
    const gl = map.getCanvas().getContext('webgl2');
    if (!gl) return true;
    const info = gl.getExtension('WEBGL_debug_renderer_info');
    return info && /swiftshader|llvmpipe|software/i.test(gl.getParameter(info.UNMASKED_RENDERER_WEBGL));
  } catch {
    return true;
  }
}
function stopFlight() {
  if (!flight) return;
  cancelAnimationFrame(flight.frame);
  flight.marker.remove();
  flight = null;
  $('book').classList.remove('flying');
  $('cinema').hidden = true;
  map.stop();
  if (map.getTerrain()) map.setTerrain(null);
  if (map.getSource('flight-dem')) map.removeSource('flight-dem');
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
  let light = economy();
  if (!light) {
    try {
      // Keep the hillshade tiles independent from the elevated camera mesh.
      if (!map.getSource('flight-dem')) map.addSource('flight-dem', { ...map.getStyle().sources.shading });
      map.setTerrain({ source: 'flight-dem', exaggeration: 1.35 });
    } catch {
      /* The pitched camera also works without a terrain mesh. */
    }
  }
  const ride = (flight = {
    marker: new maplibregl.Marker({ element: el('div', 'bike') }).setLngLat(plan.line[0]).addTo(map),
  });
  const total = plan.length,
    span = Math.min(45000, Math.max(12000, total * 0.45));
  let angle = 0,
    last = 0,
    previous = 0,
    elapsed = 0,
    slow = 0;
  function overview() {
    light = true;
    if (map.getTerrain()) map.setTerrain(null);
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
    if (!light && dt > 105 && ++slow >= 3) overview();
    elapsed += Math.min(100, dt);
    const t = Math.min(1, elapsed / span);
    const distance = t * total;
    const i = plan.sections.findIndex((section) => plan.track[section.end][2] >= distance);
    $('flyingTo').textContent = doc.stops[i + 1].name + ' · ' + km(distance);
    $('flight').value = t;
    const point = FuelPlan.at(plan.track, distance);
    ride.marker.setLngLat(point);
    if (!light && now - last > 32) {
      const look = FuelPlan.at(plan.track, Math.min(distance + Math.max(500, total * 0.045), total));
      const bearing =
        distance >= total - 1
          ? angle
          : (Math.atan2((look[0] - point[0]) * Math.cos((point[1] * Math.PI) / 180), look[1] - point[1]) *
              180) /
            Math.PI;
      angle += (((bearing - angle + 540) % 360) - 180) * (last ? 0.06 : 1);
      map.jumpTo({
        center: point,
        bearing: angle,
        zoom: Math.min(15, Math.max(10, 17.6 - Math.log2(total / 1000 + 1))) + 0.32 * Math.sin(Math.PI * t),
        pitch: 48 + 9 * Math.sin(Math.PI * t),
      });
      last = now;
    }
    if (t < 1) ride.frame = requestAnimationFrame(tick);
    else
      setTimeout(() => {
        if (flight === ride) stopFlight();
      }, 900);
  }
  if (light) overview();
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
  if (club?.cancel()) return true;
  if (club?.standalone) return false;
  if ($('book').classList.contains('large')) {
    $('expand').click();
    return true;
  }
  return working;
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
  if (options.placesOnly) options = { ...options, name: 'Bonnes adresses', start: Date.now() };
  day = options.day;
  reduced = options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  viewer = !!options.file;
  if (viewer) {
    plan = Roadbook.read(options.file);
    doc = plan.doc;
  } else
    doc = Roadbook.valid(options.draft)
      ? options.draft
      : {
          name: options.name.trim().slice(0, 80) || 'Ma balade',
          start: options.start,
          profile: 'winding',
          avoidHighways: true,
          avoidTolls: true,
          stops: [],
        };
  if (!Roadbook.valid(doc)) return false;
  document.documentElement.classList.toggle('day', day);
  document.documentElement.classList.toggle('reduced', reduced);
  $('book').classList.toggle('viewer', viewer);
  $('dismiss').onclick = () => $('sheet').close();
  $('back').onclick = async () => {
    if (!backInRoadbook()) {
      await saveQueue;
      action('back');
    }
  };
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
  $('loop').onclick = () => {
    if (doc.stops.length >= Roadbook.limits.stops) {
      toast('24 points maximum par étape');
      return;
    }
    const next = clone(doc);
    next.stops.push({
      name: 'Retour · ' + doc.stops[0].name.slice(0, 68),
      kind: 'via',
      pause: 0,
      point: doc.stops[0].point,
    });
    accept(next);
  };
  $('options').onclick = settings;
  $('title').onclick = viewer ? fit : settings;
  $('search').onclick = search;
  $('export').onclick = () => publish('export');
  if (options.library) $('save').textContent = 'Enregistrer';
  $('save').onclick = () => {
    const confirm = sheet(options.library ? 'Enregistrer dans la bibliothèque ?' : 'Ajouter à la sortie ?');
    confirm.append(
      el('p', 'note', doc.name + ' · ' + km(plan.meters) + ' · ' + doc.stops.length + ' points'),
      el(
        'p',
        'note',
        options.library
          ? 'Les membres de votre club pourront réutiliser ce parcours.'
          : options.library === false
            ? 'Le tracé et les horaires seront visibles dans une nouvelle étape.'
            : 'Le tracé et les horaires seront visibles dans une nouvelle étape. Le brouillon restera disponible sur ce téléphone.',
      ),
    );
    submit(options.library ? 'Enregistrer' : 'Ajouter cette étape', () => {
      $('sheet').close();
      publish('save');
    });
  };
  $('message').onclick = () => calculate();
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) stopFlight();
  });
  if (options.club && !viewer) club = createClubPlaces(options.placesOnly);
  if (viewer) render();
  else if (!club?.standalone) calculate();
  createMap();
  if (!viewer) {
    loopConsumption = options.consumption;
    if (options.generate) openGenerator();
  }
  return true;
}
