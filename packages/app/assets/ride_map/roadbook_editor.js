'use strict';

// The same draft is used by the manual editor, the club directory and
// the generator. Temporary changes stay in the sheet until confirmation.
const isLoop = () =>
  doc.stops.length > 1 && FuelPlan.distance(doc.stops[0].point, doc.stops.at(-1).point) < 20;
const isListMode = () => $('book').classList.contains('list-mode');
function setListMode(expanded) {
  $('book').classList.toggle('list-mode', expanded);
  $('itineraryToggle').setAttribute('aria-expanded', String(expanded));
  $('itineraryToggle').setAttribute('aria-label', expanded ? 'Revenir à la carte' : 'Agrandir l’itinéraire');
}
function initEditor({ placesOnly }) {
  $('add').onclick = () => search();
  $('order').onclick = organize;
  $('sheet').addEventListener('close', () => {
    if (!$('sheet').open) cancelLookup();
  });
  const grip = $('itineraryToggle');
  const split = matchMedia('(orientation: landscape), (min-width: 840px)');
  split.addEventListener('change', () => setListMode(false));
  let drag,
    ignoreClickUntil = 0;
  grip.onclick = (e) => {
    if (!e.detail || performance.now() > ignoreClickUntil) setListMode(!isListMode());
  };
  grip.onpointerdown = (e) => {
    drag = e.clientY;
    grip.setPointerCapture(e.pointerId);
  };
  grip.onpointerup = (e) => {
    if (Math.abs(e.clientY - drag) > 24) {
      setListMode(e.clientY < drag);
      // A captured swipe can produce a click on touch screens.
      ignoreClickUntil = performance.now() + 350;
    }
  };
  if (!viewer && !placesOnly)
    $('title').setAttribute('aria-description', 'Modifier le nom et les préférences');
}
function routeButton(label, glyph, fn, cls = 'soft') {
  const b = button(label, fn, cls);
  b.prepend(icon(glyph));
  return b;
}
function welcome(list) {
  const origin = doc.stops[0];
  const intro = el('div', 'start');
  const story = el('div', 'intro');
  story.append(el('small', '', 'MON ROADBOOK'), el('h2', '', origin ? 'Où allez-vous ?' : 'On part d’où ?'));
  if (origin) {
    const row = routeButton('', 'flag', () => select(0), 'origin');
    row.append(el('b', '', origin.name), icon('edit'));
    story.append(row);
  } else {
    story.append(el('p', 'note', 'Touchez la carte ou recherchez un lieu.'));
  }
  story.append($('landscape').content.cloneNode(true));
  intro.append(
    story,
    practiceButton(),
    routeButton(origin ? 'Choisir l’arrivée' : 'Choisir le départ', 'search', () => search(), 'copper'),
  );
  const auto = loopButton();
  const text = el('span');
  text.append(
    el('b', '', 'Générer une boucle'),
    el('small', '', origin ? 'Depuis ce départ, selon vos envies' : 'Durée, distance, relief et pauses'),
  );
  auto.replaceChildren(icon('stars'), text, icon('next'));
  intro.append(auto);
  list.append(intro);
}
function returnStop(first) {
  return { name: 'Retour · ' + first.name.slice(0, 68), point: first.point, kind: 'via', pause: 0 };
}
function closeLoop() {
  if (isLoop() || doc.stops.length >= Roadbook.limits.stops) return;
  const next = clone(doc);
  next.stops.push(returnStop(next.stops[0]));
  accept(next);
  showStop(next.stops.length - 1);
}
function showStop(i) {
  const list = $('steps');
  if (doc.stops.length < 2) {
    list.scrollTop = 0;
    return;
  }
  const row = list.children[i];
  if (!row) return;
  row.classList.add('changed');
  row.scrollIntoView({ block: 'nearest', behavior: reduced ? 'instant' : 'smooth' });
}

let cancelLookup = () => {};
// Use the same cancellable IGN search for departure, stops and loop origins.
function addressLookup(field, results, choose, suggest = true) {
  let timer, pending;
  function cancel() {
    clearTimeout(timer);
    pending?.abort();
  }
  async function lookup() {
    cancel();
    const q = field.value.trim();
    if (q.length < 3) {
      results.textContent = q.length ? 'Saisissez au moins trois caractères.' : '';
      return;
    }
    const task = (pending = new AbortController());
    const timeout = setTimeout(() => task.abort(), 9000);
    results.textContent = 'Recherche en cours…';
    try {
      const places = await LoopPlan.search(q, async (url) => {
        const response = await fetch(url, { credentials: 'omit', signal: task.signal });
        if (!response.ok) throw new Error();
        return response.json();
      });
      if (task.signal.aborted || !field.isConnected || !$('sheet').open) return;
      results.replaceChildren();
      for (const place of places) {
        const pick = routeButton(
          '',
          'via',
          () => {
            cancel();
            field.blur();
            choose(place);
          },
          'place-match',
        );
        const text = el('span');
        text.append(el('b', '', place.name));
        if (place.area) text.append(el('small', '', place.area));
        pick.append(text, icon('next'));
        results.append(pick);
      }
      if (!places.length) results.textContent = 'Aucun résultat. Précisez la commune.';
    } catch {
      if (task === pending && field.isConnected && $('sheet').open)
        results.textContent = 'Recherche indisponible. Réessayez ou choisissez un point sur la carte.';
    } finally {
      clearTimeout(timeout);
    }
  }
  cancelLookup = () => {
    cancel();
    pending = null;
  };
  field.addEventListener('input', () => {
    cancelLookup();
    results.replaceChildren();
    if (suggest && field.value.trim().length >= 3) timer = setTimeout(lookup, 360);
  });
  return lookup;
}

let pickingStop = null;
function pickOnMap(choose, center) {
  $('sheet').close();
  pickingStop = choose;
  $('pickStop').hidden = false;
  $('pickStop').onclick = () => pickForEditor(null);
  $('book').classList.add('placing');
  if (center) map.easeTo({ center, zoom: Math.max(map.getZoom(), 13), duration: animate(480) });
}
function pickForEditor(point) {
  if (!pickingStop) return false;
  const choose = pickingStop;
  pickingStop = null;
  $('book').classList.remove('placing');
  $('pickStop').hidden = true;
  choose(point);
  return true;
}
function search(onPick) {
  if (viewer || working || flight) return;
  const custom = typeof onPick === 'function';
  const count = doc.stops.length;
  const form = sheet(
    custom
      ? 'Trouver un lieu'
      : !count
        ? 'Choisir le départ'
        : count === 1
          ? 'Choisir l’arrivée'
          : 'Ajouter un point',
  );
  const field = el('div', 'lookup');
  const query = el('input');
  query.type = 'search';
  query.setAttribute('aria-label', 'Rechercher un lieu');
  query.placeholder = 'Ville, adresse, col…';
  query.enterKeyHint = 'search';
  const go = el('button', 'round');
  go.type = 'submit';
  go.setAttribute('aria-label', 'Rechercher');
  go.append(icon('search'));
  field.append(query, go);
  const results = el('div', 'locations');
  results.setAttribute('aria-live', 'polite');
  const choose = ({ name, point, area }) => {
    if (custom) return onPick({ name, point, address: [name, area].filter(Boolean).join(' ') });
    if (count < 2) {
      // A selected address already gives us everything needed for an endpoint.
      if (count && FuelPlan.distance(doc.stops[0].point, point) < 20) {
        results.textContent =
          'Départ et arrivée trop proches. Choisissez un autre lieu, puis ajoutez un retour au départ.';
        return;
      }
      accept({ ...doc, stops: [...doc.stops, { name, point, kind: 'via', pause: 0 }] });
      return;
    }
    pointEditor({ name, point });
  };
  const run = addressLookup(query, results, choose);
  form.onsubmit = (e) => {
    e.preventDefault();
    run();
  };
  form.append(field, results);
  if (!custom) {
    if (!count && club) {
      const shortcut = el('div', 'site-shortcut');
      form.append(shortcut);
      club.shortcut(shortcut, choose);
    }
    const methods = el('div', 'methods');
    if (loaded)
      methods.append(
        routeButton('Sur la carte', 'map', () => {
          pickOnMap((point) => {
            if (point) pointEditor({ point });
          });
        }),
      );
    if (club) methods.append(routeButton('Adresses du club', 'via', () => $('addresses').click()));
    if (plan && isCycle() && club) methods.append(button('Ravitaillement', () => club.supplies()));
    if (plan && !isCycle()) {
      const gas = routeButton('Station sur le trajet', 'fuel', async () => {
        const chosen = await chooseStation(plan.track, gas);
        if (chosen) pointEditor({ ...chosen, kind: 'fuel', pause: 10 });
      });
      methods.append(gas);
    }
    if (count >= 2 && !isLoop()) methods.append(routeButton('Retour au départ', 'loop', closeLoop));
    if (methods.childElementCount) form.append(methods);
  }
  form.append(el('small', 'source', 'Recherche de lieux · IGN'));
  query.focus();
}
async function chooseStation(track, control) {
  control.disabled = true;
  try {
    const station = await action('station', track);
    if (station && control.isConnected && $('sheet').open) return station;
  } catch {
    if (control.isConnected) control.textContent = 'Réessayer la recherche de station';
  } finally {
    control.disabled = false;
  }
  return null;
}

function pointEditor(stop, index = -1, insertAt = null) {
  const adding = index < 0;
  if (adding && doc.stops.length >= Roadbook.limits.stops) {
    toast('24 points maximum par étape');
    return;
  }
  const others = doc.stops.filter((_, i) => i !== index);
  const at = adding ? (insertAt ?? Roadbook.insertion(others, plan, stop.point)) : index;
  const title = !at ? 'Départ' : at === others.length ? 'Arrivée' : 'Point ' + (at + 1);
  const form = sheet(adding && others.length > 1 ? 'Nouvel arrêt' : title);
  form.className = 'stop-editor';
  const minutes = { via: 0, pause: 15, food: 60, view: 10, fuel: 10 };
  let point = stop.point,
    kind = isCycle() && stop.kind === 'fuel' ? 'pause' : stop.kind || 'via';
  const suggested = adding && others.length > 1 ? 'Passage ' + (at + 1) : title;
  const location = el('div', 'location-row');
  const label = input(location, 'Nom du lieu', stop.name || suggested);
  if (!adding && loaded) {
    location.append(
      routeButton('Déplacer', 'map', () => {
        const scroll = $('sheet').scrollTop;
        pickOnMap((chosen) => {
          if (chosen) point = chosen;
          $('sheet').showModal();
          $('sheet').scrollTop = scroll;
          update();
        }, point);
      }),
    );
  }
  form.append(location);
  label.addEventListener('focus', () => {
    if (label.value === suggested) label.select();
  });
  const station = routeButton('Choisir une station', 'fuel', async () => {
    const chosen = await chooseStation(plan?.track || [[...point, 0]], station);
    if (!chosen) return;
    point = chosen.point;
    label.value = chosen.name;
    station.textContent = 'Changer de station';
    if (adding) place.value = String(Roadbook.insertion(others, plan, point));
    update();
  });
  station.hidden = kind !== 'fuel';
  choices(form, { via: 'Point', pause: 'Pause', food: 'Repas', view: 'Vue', ...(!isCycle() ? { fuel: 'Station' } : {}) }, kind, (k) => {
    station.hidden = k !== 'fuel';
    if (label.value === suggested || label.value === Roadbook.kinds[kind])
      label.value = k === 'via' ? suggested : Roadbook.kinds[k];
    if (+pause.value === minutes[kind]) pause.value = minutes[k];
    kind = k;
    update();
  });
  form.append(station);
  const pauseBox = el('div', 'pause-row');
  const pause = input(pauseBox, 'Pause (min)', stop.pause ?? minutes[kind], 'number');
  Object.assign(pause, { min: 0, max: 360, step: 1, inputMode: 'numeric' });
  pause.oninput = () => update();
  const quick = el('div', 'quick');
  for (const n of [0, 10, 15, 30, 60]) {
    const b = button(
      n === 0 ? 'Sans' : String(n),
      () => {
        pause.value = n;
        update();
      },
      'chip',
    );
    b.setAttribute('aria-label', n === 0 ? 'Sans pause' : n + ' minutes');
    b.dataset.minutes = n;
    quick.append(b);
  }
  pauseBox.append(quick);
  form.append(pauseBox);
  const wrap = el('label', '', 'Position dans le parcours');
  const place = el('select');
  for (let i = 0; i <= others.length; i++) {
    const text =
      i === 0
        ? 'Départ'
        : i === others.length
          ? 'Arrivée · après ' + others.at(-1).name
          : 'Après ' + others[i - 1].name;
    place.add(new Option(i + 1 + ' · ' + text, i));
  }
  place.value = String(at);
  place.onchange = update;
  wrap.append(place);
  if (others.length) form.append(wrap);
  const note = el('p', 'note timing');
  const error = el('p', 'issue');
  error.setAttribute('role', 'alert');
  form.append(note, error);
  function update() {
    for (const chip of quick.children)
      chip.setAttribute('aria-pressed', String(pause.value === chip.dataset.minutes));
    error.textContent = '';
    const position = +place.value;
    const next = others[position];
    const schedule = !adding && position === index && point === stop.point && plan?.schedule[index];
    if (!adding && point !== stop.point) {
      note.textContent = 'Repère déplacé. Les horaires seront recalculés après enregistrement.';
    } else if (schedule) {
      const start = position ? 'Arrivée à ' : 'Rendez-vous à ';
      const end = next ? ' · Départ à ' : ' · Fin à ';
      note.textContent =
        start +
        arrival(schedule.arrival) +
        (+pause.value > 0 ? end + arrival(schedule.arrival + +pause.value * 60000) : '');
    } else {
      note.textContent =
        next && position > 0 ? 'Avant ' + next.name : 'Vous pouvez déplacer le repère sur la carte.';
    }
  }
  update();
  submit(
    adding
      ? others.length > 1
        ? 'Ajouter au parcours'
        : 'Valider ' + (others.length ? 'l’arrivée' : 'le départ')
      : 'Enregistrer',
    () => {
      const pos = +place.value;
      if (!label.value.trim()) {
        label.focus();
        return;
      }
      if ([others[pos - 1], others[pos]].some((n) => n && FuelPlan.distance(n.point, point) < 20)) {
        error.textContent =
          'Ce lieu est à moins de 20 m du point voisin. Changez sa position ou déplacez le repère.';
        return;
      }
      const stops = others.slice();
      stops.splice(pos, 0, { name: label.value.trim(), point, kind, pause: +pause.value });
      accept({ ...doc, stops });
      showStop(pos);
    },
  );
  if (!adding)
    form.append(
      button(
        'Supprimer ce point',
        () => {
          accept({ ...doc, stops: others });
          toast('Point supprimé · Annulation possible sur la carte.');
        },
        'danger',
      ),
    );
}

function organize() {
  if (viewer || working) return;
  const form = sheet('Organiser les points');
  form.className = 'order-editor';
  let stops = doc.stops.slice();
  const bar = el('div', 'order-actions');
  const list = el('div', 'order-list');
  const state = el('p', 'issue');
  state.setAttribute('role', 'status');
  bar.append(
    routeButton('Inverser', 'sort', () => {
      stops.reverse();
      refresh();
    }),
  );
  function swap(from, to, focus) {
    if (from === to || to < 0 || to >= stops.length) return;
    stops = Roadbook.move(stops, from, to);
    refresh();
    const row = list.children[to];
    row.scrollIntoView({ block: 'nearest' });
    if (focus)
      (row.querySelector('.' + focus + ':enabled') || row.querySelector('.grip')).focus({
        preventScroll: true,
      });
  }
  function grip(i) {
    const handle = el('span', 'grip');
    handle.tabIndex = 0;
    handle.setAttribute('role', 'button');
    handle.setAttribute('aria-label', 'Déplacer ' + stops[i].name + ' avec les flèches');
    handle.append(icon('handle'));
    handle.onkeydown = (e) => {
      if (!['ArrowUp', 'ArrowDown'].includes(e.key)) return;
      e.preventDefault();
      swap(i, i + (e.key === 'ArrowDown' ? 1 : -1), 'grip');
    };
    let target = i;
    handle.onpointerdown = (e) => {
      handle.setPointerCapture(e.pointerId);
      handle.parentElement.classList.add('moving');
    };
    handle.onpointermove = (e) => {
      if (!handle.hasPointerCapture(e.pointerId)) return;
      const bounds = list.getBoundingClientRect();
      if (e.clientY < bounds.top + 30) list.scrollTop -= 14;
      if (e.clientY > bounds.bottom - 30) list.scrollTop += 14;
      let distance = Infinity;
      for (const [j, row] of [...list.children].entries()) {
        const rect = row.getBoundingClientRect();
        const d = Math.abs(rect.top + rect.height / 2 - e.clientY);
        if (d < distance) {
          target = j;
          distance = d;
        }
      }
      for (const [j, row] of [...list.children].entries()) {
        row.classList.toggle('before', j === target && target < i);
        row.classList.toggle('after', j === target && target > i);
      }
    };
    handle.onpointerup = () => {
      if (target !== i) swap(i, target);
      else refresh();
    };
    handle.onpointercancel = refresh;
    return handle;
  }
  function refresh() {
    list.replaceChildren();
    state.textContent = '';
    for (const [i, s] of stops.entries()) {
      const row = el('div', 'order-row');
      const name = el('span', 'order-name');
      name.append(
        el('small', '', i === 0 ? 'Départ' : i === stops.length - 1 ? 'Arrivée' : 'Point ' + (i + 1)),
        el('b', '', s.name),
      );
      row.append(grip(i), name);
      for (const [dir, delta, text] of [
        ['up', -1, 'Monter'],
        ['down', 1, 'Descendre'],
      ]) {
        const b = routeButton('', dir, () => swap(i, i + delta, dir), dir);
        b.disabled = !stops[i + delta];
        b.setAttribute('aria-label', text + ' ' + s.name);
        row.append(b);
      }
      list.append(row);
    }
    const blocked = stops.findIndex((s, i) => i > 0 && FuelPlan.distance(s.point, stops[i - 1].point) < 20);
    if (blocked !== -1)
      state.textContent = 'Les points ' + blocked + ' et ' + (blocked + 1) + ' doivent être séparés de 20 m.';
  }
  if (!isLoop() && stops.length < Roadbook.limits.stops) {
    const loop = routeButton('Boucler', 'loop', () => {
      stops.push(returnStop(stops[0]));
      loop.remove();
      refresh();
    });
    bar.append(loop);
  }
  form.append(bar, list, state);
  refresh();
  submit('Valider l’ordre', () => {
    if (state.textContent) return;
    if (stops.every((s, i) => doc.stops[i] === s)) return $('sheet').close();
    accept({ ...doc, stops });
    $('steps').scrollTop = 0;
  });
}

function review(library) {
  if (!plan || working || viewer) return;
  const form = sheet(library ? 'Enregistrer le roadbook' : 'Ajouter à la sortie');
  const overview = el('div', 'loop-hero');
  const metrics = el('div', 'loop-metrics');
  for (const [text, value] of [
    ['Distance', km(plan.meters)],
    ['Sur la route', duration(plan.driving)],
    ['Pauses', plan.pauses ? duration(plan.pauses) : 'Aucune'],
    ['Fin prévue', arrival(plan.finish)],
  ]) {
    const line = el('div');
    line.append(el('small', '', text), el('strong', '', value));
    metrics.append(line);
  }
  overview.append(drawLoop(plan), metrics);
  form.append(overview);
  const name = input(form, 'Nom du parcours', doc.name);
  form.append(
    el(
      'p',
      'note',
      library
        ? 'Les membres du club pourront réutiliser ce parcours.'
        : 'Le tracé et les horaires de ces ' +
            doc.stops.length +
            ' points seront visibles dans une nouvelle étape.',
    ),
  );
  submit(library ? 'Enregistrer' : 'Ajouter cette étape', () => {
    if (!name.value.trim()) {
      name.focus();
      return;
    }
    if (name.value.trim() !== doc.name) apply({ ...doc, name: name.value.trim() });
    $('sheet').close();
    publish('save');
  });
}
