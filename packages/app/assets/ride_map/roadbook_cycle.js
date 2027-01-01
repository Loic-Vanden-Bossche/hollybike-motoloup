'use strict';
// Classic script shared by the Android WebView and the club workspace.
const cycleNotice = 'Les points choisis sont transmis à BRouter via le serveur HollyBike pour le calcul à vélo.';
const cyclePercent = (n) => Number.isFinite(n) ? n + ' %' : 'Inconnu';
const surfaces = {
  asphalt: 'Bitume', paved: 'Revêtement dur', paving_stones: 'Pavés', cobblestone: 'Pavés',
  gravel: 'Gravier', fine_gravel: 'Gravier fin', unpaved: 'Non revêtu', dirt: 'Terre', ground: 'Terre',
  compacted: 'Sol compacté', sand: 'Sable', grass: 'Herbe', mud: 'Boue', concrete: 'Béton',
};
const cycleKinds = {
  cycleway: 'Voie cyclable', road: 'Route', trail: 'Piste', walk: 'À pied', steps: 'Escaliers', unknown: 'Accès à vérifier',
};
const levels = { easy: 'Facile', moderate: 'Intermédiaire', hard: 'Difficile' };
let consentForRoute = false;
let lastCyclePlan;
let previewCycle;
let selectedDistance;
const isCycle = () => Roadbook.cycling(doc);

function practiceButton() {
  const b = button(Roadbook.activities[doc.activity || 'moto'] + ' · Changer de pratique', practiceSheet, 'soft');
  b.prepend(icon('settings'));
  return b;
}

function practiceSheet() {
  if (viewer || working || flight) return;
  const form = sheet('Pratique du parcours');
  let next = clone(doc);
  const fields = el('div', 'cycle-controls');
  const cycling = Object.fromEntries(Object.entries(Roadbook.activities).slice(1));
  const options = (activity) => {
    fields.replaceChildren();
    if (activity === 'moto') {
      next.activity = activity;
      fields.append(el('p', 'note', 'Le calcul utilisera les préférences moto du roadbook.'));
      return;
    }
    if (activity !== next.activity) {
      next.kph = Roadbook.speeds[activity];
      delete next.technical;
      delete next.trailPercent;
    }
    next.activity = activity;
    choices(fields, cycling, activity, options);
    const speed = input(fields, 'Allure estimée (km/h)', next.kph ?? Roadbook.speeds[activity], 'number');
    Object.assign(speed, { min: 3, max: 60, step: 0.1 });
    speed.oninput = () => (next.kph = +speed.value);
    if (['gravel', 'mtb'].includes(activity)) {
      fields.append(el('b', 'caption', 'Terrain'));
      const trails = input(fields, 'Part de pistes souhaitée (%)', Roadbook.cycleOptions(next).trailPercent, 'number');
      Object.assign(trails, { min: 0, max: 100, step: 1 });
      trails.oninput = () => (next.trailPercent = +trails.value);
      fields.append(el('b', 'caption', 'Difficulté technique souhaitée'));
      choices(fields, levels, next.technical ?? 'moderate', (v) => (next.technical = v));
      fields.append(el('p', 'note', 'Ces préférences dépendent des chemins renseignés. Vérifiez les passages inconnus.'));
    }
    fields.append(el('p', 'note', cycleNotice));
  };
  choices(form, { moto: 'Moto', cycle: 'Vélo' }, isCycle() ? 'cycle' : 'moto', (v) =>
    options(v === 'cycle' ? (isCycle() ? doc.activity : 'leisure') : 'moto'));
  form.append(fields);
  options(doc.activity || 'moto');
  submit('Appliquer', () => {
    const confirm = () => {
      consentForRoute = Roadbook.cycling(next);
      if (Roadbook.cycling(next))
        next.stops = next.stops.map(s => s.kind === 'fuel' ? { ...s, kind: 'pause' } : s);
      accept(next);
    };
    if (plan && !Roadbook.retime(plan, next)) {
      const review = sheet('Recalculer le parcours ?');
      review.append(el('p', 'note', 'Les points et les pauses seront conservés. Le tracé et les horaires peuvent changer.'));
      if (Roadbook.cycling(next)) review.append(el('p', 'note', cycleNotice));
      submit(Roadbook.cycling(next) ? 'Calculer à vélo' : 'Calculer à moto', confirm);
    } else confirm();
  });
}

function cycleRoutePanel(list) {
  const box = el('div', 'cycle-controls');
  box.append(el('b', '', Roadbook.activities[doc.activity] + ' · ' + Roadbook.cycleOptions(doc).kph + ' km/h'));
  if (!viewer) box.append(practiceButton());
  if (!plan && !viewer) {
    box.append(el('p', 'note', cycleNotice));
    if (!consentForRoute) box.append(button('Calculer à vélo', () => {
      consentForRoute = true;
      calculate();
    }, 'copper'));
    if (lastCyclePlan && lastCyclePlan.doc.activity === doc.activity) {
      const previous = lastCyclePlan;
      box.append(el('p', 'note', 'Dernier calcul · ' + cycleDate(previous) + ' · ' + km(previous.meters)));
      box.append(button('Restaurer le dernier tracé', () => apply(previous.doc, true, true, previous)));
    }
  }
  if (plan?.cycle) {
    box.append(el('p', 'note', 'Calcul vélo · ' + cycleDate(plan) + ' · Vérifiez les accès avant de partir.'));
    if (!viewer) {
      box.append(el('p', 'note', cycleNotice));
      box.append(button('Comparer les parcours', () => compareCycles(box)));
    }
    terrainPanel(box, plan);
    if (club && !viewer) box.append(button('Ravitaillement', () => club.supplies()));
  }
  list.append(box);
}

function cycleDate(p) {
  return p.cycle?.checked ? new Date(p.cycle.checked).toLocaleString('fr-FR') : 'date inconnue';
}

async function compareCycles(box) {
  const original = plan;
  const current = Roadbook.cycleOptions(doc).variant;
  const searchVersion = version;
  const rows = new Map();
  box.replaceChildren();
  const status = el('p', 'note');
  status.setAttribute('role', 'status');
  box.append(status);
  const info = el('div', 'cycle-controls');
  const retain = button('Retenir ce parcours', () => {
    if (previewCycle && version === searchVersion) {
      const selection = previewCycle;
      apply(selection.doc, true, true, selection);
    }
  }, 'copper');
  const show = (choice) => {
    previewCycle = choice;
    for (const [k, button] of rows) button.setAttribute('aria-pressed', String(k === choice.doc.variant || (!choice.doc.variant && k === 'direct')));
    $('kms').textContent = km(choice.meters);
    $('duration').textContent = duration(choice.driving + choice.pauses);
    $('arrival').textContent = arrival(choice.finish);
    if (loaded) {
      cancelAnimationFrame(draw);
      map.setPaintProperty('path', 'line-gradient', null);
      map.getSource('route').setData({ type: 'LineString', coordinates: choice.line });
      if (selectedDistance != null) focusCycle(choice, Math.min(selectedDistance, choice.length));
      else fit(choice);
    }
    info.replaceChildren();
    terrainPanel(info, choice);
    $('save').disabled = $('export').disabled = $('fly').disabled = true;
  };
  for (const [variant, label] of Object.entries(Roadbook.variants)) {
    const row = button(label, () => {}, 'cycle-option');
    row.disabled = true;
    box.append(row);
    rows.set(variant, row);
  }
  box.append(retain, button('Garder le tracé initial', () => {
    previewCycle = null;
    render();
    paint(false);
    fit();
  }), info);
  const display = (variant, choice) => {
    const b = rows.get(variant);
    const c = choice.cycle;
    b.disabled = false;
    b.onclick = () => show(choice);
    b.append(el('small', '', [
      duration(choice.driving + choice.pauses), km(choice.meters),
      c.ascent == null ? 'Dénivelé inconnu' : 'D+ ' + c.ascent + ' m',
      'Voies cyclables · ' + cyclePercent(c.cyclePercent),
    ].join(' · ')));
  };
  display(current, original);
  show(original);
  for (const [variant, label] of Object.entries(Roadbook.variants)) {
    if (variant === current) continue;
    if (searchVersion !== version || !box.isConnected) return;
    status.textContent = 'Calcul · ' + label;
    const engine = Roadbook.routing((req) => action('route', req), routeCache);
    try {
      const choice = await engine.calculate({ ...original.doc, variant });
      if (searchVersion !== version || !box.isConnected) return;
      display(variant, choice);
    } catch (error) {
      rows.get(variant).append(el('small', '', 'Indisponible · ' + error.message));
    }
  }
  status.textContent = 'Sélectionnez un tracé pour le voir sur la carte.';
}

function focusCycle(choice, meters) {
  selectedDistance = meters;
  if (!loaded) return;
  setListMode(false);
  map.easeTo({ center: FuelPlan.at(choice.track, meters), zoom: 15, duration: animate(420) });
}

function terrainPanel(host, choice) {
  const c = choice.cycle;
  const panel = el('div', 'cycle-controls');
  panel.append(el('b', '', Roadbook.variants[Roadbook.cycleOptions(choice.doc).variant]));
  panel.append(el('p', 'note', 'Voies cyclables · ' + cyclePercent(c.cyclePercent) +
    ' · Terrain renseigné · ' + cyclePercent(c.knownPercent) +
    (c.ascent == null ? ' · Dénivelé inconnu' : ' · D+ ' + c.ascent + ' m')));
  const strip = el('div', 'cycle-strip');
  strip.setAttribute('aria-hidden', 'true');
  const details = el('details');
  details.append(el('summary', '', 'Examiner les passages'));
  const kmAt = (idx) => choice.track[idx][2];
  const legend = new Map();
  for (const row of c.terrain) {
    const kind = row.surface === 'unknown' && !['walk', 'steps'].includes(row.kind) ? 'unknown' : row.kind;
    const segment = el('span', kind);
    segment.style.width = (kmAt(row.to) - kmAt(row.from)) / choice.length * 100 + '%';
    strip.append(segment);
    legend.set(kind, cycleKinds[kind]);
  }
  const key = el('div', 'cycle-key');
  for (const [kind,label] of legend) {
    const badge = el('small', '', label);
    badge.prepend(el('span',kind));
    key.append(badge);
  }
  let index = 0;
  const more = button('Afficher la suite', appendPassages);
  function appendPassages() {
    more.remove();
    for (const row of c.terrain.slice(index, index + 40)) {
      const label = ['km ' + (kmAt(row.from) / 1000).toLocaleString('fr-FR', {maximumFractionDigits: 2}),
        cycleKinds[row.kind], surfaces[row.surface] || 'Sol inconnu',
        row.technical ? 'Technique · ' + levels[row.technical] : 'Technique inconnue'];
      const entry = button(label.join(' · '), () => focusCycle(choice, (kmAt(row.from) + kmAt(row.to)) / 2), 'cycle-option');
      details.append(entry);
    }
    index += 40;
    if (index < c.terrain.length) details.append(more);
  }
  details.ontoggle = () => { if (!index && details.open) appendPassages(); };
  panel.append(reliefGraph(choice), strip, key, details);
  host.append(panel);
}

function reliefGraph(choice) {
  const values = choice.cycle.elevations;
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 300 68');
  svg.setAttribute('role', 'img');
  const valid = values.filter(Number.isFinite);
  if (!valid.length) return el('small', '', 'Profil d’altitude indisponible');
  const min = Math.min(...valid);
  const max = Math.max(...valid);
  svg.setAttribute('aria-label', 'Altitude · de ' + Math.round(min) + ' à ' + Math.round(max) + ' m');
  const profile = document.createElementNS(svg.namespaceURI, 'path');
  const path = [];
  let interrupted = true;
  for (const [i, z] of values.entries()) {
    if (!Number.isFinite(z)) {
      interrupted = true;
      continue;
    }
    const x = 300 * choice.track[i][2] / choice.length;
    const y = 62 - 56 * (z - min) / Math.max(1, max - min);
    path.push((interrupted ? 'M' : 'L') + x.toFixed(2) + ' ' + y.toFixed(2));
    interrupted = false;
  }
  profile.setAttribute('d', path.join(' '));
  profile.setAttribute('fill', 'none');
  profile.setAttribute('stroke', 'var(--mint)');
  profile.setAttribute('stroke-width', '2');
  svg.append(profile);
  return svg;
}

const supplies = {
  water: 'Eau', pump: 'Pompe', workshop: 'Atelier', shelter: 'Abri', parking: 'Stationnement', charging: 'Recharge',
};
let supplyPin;
function focusPlace(point) {
  setListMode(false);
  if (!loaded) return;
  supplyPin?.remove();
  const marker = rideClub ? { element: el('span', 'supply-pin'), anchor: 'bottom' }
    : { color: day ? '#a6410a' : '#ffa76e' };
  if (marker.element) marker.element.append(icon('via'));
  supplyPin = new maplibregl.Marker(marker).setLngLat(point).addTo(map);
  map.easeTo({ center: point, zoom: 15, duration: animate(420) });
}

// Compare an actual ride to and from the closest point on the track. A single
// straight-line distance is not a travel time, especially around a river.
async function inspectSupply(result, row, control) {
  const { item, match } = row;
  const position = FuelPlan.at(plan.track, match.meters).slice(0, 2);
  if (FuelPlan.distance(position, item.point) < 20) {
    result.textContent = 'Sur le tracé · moins de 20 m. Vérifiez l’accès sur place.';
    return;
  }
  const route = {
    ...doc,
    stops: [position, item.point, position].map((point, i) => ({
      name: i === 1 ? item.name.slice(0, 80) : 'Tracé', kind: 'via', pause: 0, point,
    })),
  };
  if (!Roadbook.cycling(route)) return;
  const calculator = Roadbook.routing((input) => action('route', input), routeCache);
  control.disabled = true;
  result.textContent = 'Calcul du détour…';
  try {
    const detour = await calculator.calculate(route);
    if (!result.isConnected || !detour) return;
    result.textContent = 'Aller-retour · ' + km(detour.meters) + ' · ' + duration(detour.driving) +
      (detour.cycle.ascent == null ? ' · Dénivelé inconnu' : ' · D+ ' + detour.cycle.ascent + ' m');
  } catch {
    result.textContent = 'Détour à vélo indisponible. Vérifiez les accès avant de partir.';
  } finally {
    control.disabled = false;
  }
}

function showSupplies(items, failure = '', back = null) {
  const list = $('steps');
  list.replaceChildren();
  list.scrollTop = 0;
  const box = el('div', 'cycle-controls');
  list.append(box);
  if (back) box.append(button('Retour à l’itinéraire', () => { supplyPin?.remove(); back(); }));
  box.append(el('b', '', 'Ravitaillement · ' + Roadbook.activities[doc.activity]));
  if (failure) box.append(el('p', 'issue', failure));
  const options = ClubPlaces.along(items.filter(i => Object.hasOwn(supplies, i.category)), plan)
    .filter(r => r.match).sort((a,b) => a.match.meters - b.match.meters);
  const output = el('div', 'cycle-controls');
  const more = button('Voir les alternatives', () => {
    more.hidden = true;
    filter.hidden = false;
    update();
  });
  const filter = el('select');
  filter.hidden = true;
  filter.setAttribute('aria-label', 'Besoin');
  filter.add(new Option('Tous les besoins', ''));
  for (const [key, name] of Object.entries(supplies)) filter.add(new Option(name, key));
  filter.onchange = update;
  box.append(filter, output, more);
  function update() {
    output.replaceChildren();
    const results = options.filter(r => !filter.value || r.item.category === filter.value);
    if (!results.length && !failure) output.append(el('p', 'note', 'Aucun point enregistré dans cette zone.'));
    if (!results.length || results.length < 2) more.hidden = true;
    for (const row of results.slice(0, more.hidden ? results.length : 1)) {
      const { item, match } = row;
      const card = el('div', 'cycle-option');
      const place = button(supplies[item.category] + ' · ' + item.name, () => focusPlace(item.point), 'soft');
      const stamp = item.verified ? 'Vérifié le ' + new Date(item.verified).toLocaleDateString('fr-FR') : 'À vérifier';
      card.append(place, el('small', '', km(match.meters) + ' depuis le départ · ' + km(match.d) + ' du tracé · ' + stamp));
      const info = el('p', 'note');
      info.setAttribute('role','status');
      const details = el('details');
      details.append(el('summary', '', 'Détour à vélo'), el('p', 'note', cycleNotice));
      const control = button('Calculer le détour', () => inspectSupply(info, row, control));
      details.append(control, info);
      card.append(details);
      if (!viewer) card.append(button('Ajouter au roadbook', () => {
        const visit = ClubPlaces.visit(item, doc.stops, plan);
        if (!visit) return toast('Ce point figure déjà dans le roadbook.');
        pointEditor(visit.stop, -1, visit.position);
      }, 'copper'));
      output.append(card);
    }
  }
  update();
}
