'use strict';
// The generator lives inside the local roadbook page. Until the rider chooses
// a route it owns neither the editor state nor the saved draft.
let loopConsumption;
function loopButton() {
  const b = button('Générer une boucle', openGenerator, 'inspire');
  b.prepend(icon('stars'));
  return b;
}

function openGenerator() {
  if (viewer || working || flight) return;
  const dialog = $('sheet');
  const first = doc.stops[0];
  const state = {
    origin: first ? { name: first.name, point: first.point } : null,
    start: doc.start,
    ...Roadbook.cycleOptions(doc),
    km: Roadbook.cycling(doc) ? 45 : 180,
    minutes: 240,
    terrain: 'mixed',
    lunch: 60,
    coffee: 0,
    consumption: loopConsumption || 5,
    avoidHighways: doc.avoidHighways,
    avoidTolls: doc.avoidTolls,
  };
  let task;
  const stop = () => task?.abort();
  dialog.addEventListener('close', stop, { once: true });

  function page(title) {
    stop();
    task = new AbortController();
    const form = sheet(title);
    form.classList.add('loops');
    return [form, task.signal];
  }
  dialog.addEventListener('close', () => $('form').classList.remove('loops'), { once: true });

  function requests(signal) {
    const pending = new Map();
    return function get(url) {
      signal.throwIfAborted();
      if (pending.has(url)) return pending.get(url);
      const controller = new AbortController();
      const cancel = () => controller.abort();
      signal.addEventListener('abort', cancel, { once: true });
      const timeout = setTimeout(cancel, 9000);
      const job = fetch(url, { credentials: 'omit', signal: controller.signal })
        .then((response) => {
          if (!response.ok) throw new Error('Données indisponibles');
          return response.json();
        })
        .finally(() => {
          clearTimeout(timeout);
          signal.removeEventListener('abort', cancel);
        });
      pending.set(url, job);
      return job;
    };
  }
  function options(parent, label, values, selected) {
    const wrap = el('label', '', label),
      select = el('select');
    for (const [id, title] of values) select.add(new Option(title, id, false, id === selected));
    wrap.append(select);
    parent.append(wrap);
    return select;
  }
  function number(parent, label, value, min, max, step = 1) {
    const n = input(parent, label, value, 'number');
    Object.assign(n, { min, max, step, inputMode: step === 1 ? 'numeric' : 'decimal' });
    return n;
  }
  function formPage() {
    const [form] = page('Générer une boucle');
    if (Roadbook.cycling(state)) form.append(el('b', 'caption', Roadbook.activities[state.activity]));
    const startBox = el('div', 'from-place'),
      actions = el('div', 'row');
    const query = input(actions, 'Départ et retour', state.origin?.name || '', 'search');
    query.placeholder = 'Ville, adresse ou lieu-dit';
    const searchButton = button('', lookup);
    searchButton.setAttribute('aria-label', 'Rechercher un départ');
    searchButton.append(icon('search'));
    actions.append(searchButton);
    const matches = el('div', 'locations');
    matches.setAttribute('aria-live', 'polite');
    startBox.append(actions, matches);
    form.append(startBox);
    function choose(place) {
      state.origin = place;
      query.value = place.name;
      startBox.classList.add('located');
      matches.replaceChildren();
    }
    if (state.origin) choose(state.origin);
    if (!state.origin && club) {
      const shortcut = el('div', 'site-shortcut');
      startBox.append(shortcut);
      club.shortcut(shortcut, (place) => {
        choose(place);
        shortcut.remove();
      });
    }
    query.addEventListener('input', () => {
      state.origin = null;
      startBox.classList.remove('located');
    });
    const runLookup = addressLookup(query, matches, choose);
    function lookup() {
      if (!state.origin) runLookup();
      else query.select();
    }
    query.onkeydown = (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        lookup();
      }
    };
    const dt = new Date(state.start);
    const date = input(
      form,
      'Date et heure de départ',
      new Date(dt.getTime() - dt.getTimezoneOffset() * 60000).toISOString().slice(0, 16),
      'datetime-local',
    );
    date.min = '1970-01-02T00:00';
    date.max = '2099-12-30T23:59';
    const bounds = el('div', 'row');
    const hours = options(
      bounds,
      'Durée totale',
      Array.from({ length: 23 }, (_, i) => [60 + i * 30, duration((60 + i * 30) * 60)]),
      state.minutes,
    );
    const distance = number(bounds, 'Maximum (km)', state.km, Roadbook.cycling(state) ? 5 : 30, 500);
    form.append(bounds, el('b', 'caption', 'Envie de route'));
    choices(
      form,
      { mixed: 'Variée', mountain: 'Montagne', gentle: 'Peu de relief' },
      state.terrain,
      (key) => (state.terrain = key),
    );
    const pauses = el('div', 'row');
    const lengths = (mins) => mins.map((n) => [n, n ? n + ' min' : 'Sans pause']);
    const lunch = options(pauses, 'Déjeuner', lengths([0, 30, 45, 60, 75, 90, 120]), state.lunch);
    const coffee = options(pauses, 'Pause café', lengths([0, 10, 15, 20, 30, 45]), state.coffee);
    const estimate = el('p', 'balance');
    const update = () => {
      const stops = +lunch.value + +coffee.value;
      const available = hours.value - stops;
      estimate.textContent =
        available >= 45
          ? duration(available * 60) + ' de route · ' + stops + ' min de pause'
          : 'Gardez au moins 45 min pour rouler.';
      estimate.classList.toggle('bad', available < 45);
    };
    for (const control of [hours, lunch, coffee]) control.onchange = update;
    update();
    form.append(pauses, estimate);
    const avoids = el('div', 'exclusions');
    const highways = input(avoids, 'Sans autoroute', state.avoidHighways, 'checkbox');
    const tolls = input(avoids, 'Sans péage', state.avoidTolls, 'checkbox');
    const advanced = el('details', 'advanced');
    advanced.append(el('summary', '', 'Préférences et carburant'), avoids);
    if (Roadbook.cycling(state)) form.append(el('p', 'note', cycleNotice));
    else form.append(advanced);
    const consumption = number(advanced, 'Consommation (L/100 km)', state.consumption, 1, 30, 0.1);
    consumption.oninvalid = () => (advanced.open = true);
    const error = el('div', 'bad');
    error.setAttribute('role', 'alert');
    form.append(error);
    submit('Trouver mes boucles', () => {
      if (!state.origin) {
        startBox.scrollIntoView({ block: 'start' });
        lookup();
        return;
      }
      Object.assign(state, {
        minutes: +hours.value,
        km: +distance.value,
        start: new Date(date.value).getTime(),
        coffee: +coffee.value,
        lunch: +lunch.value,
        avoidHighways: highways.checked,
        avoidTolls: tolls.checked,
        consumption: +consumption.value,
      });
      try {
        LoopPlan.validate(state);
      } catch (e) {
        error.textContent = e.message;
        return;
      }
      calculateLoops();
    });
    form.append(
      el(
        'p',
        'note',
        'Boucles en France · Départ et étapes transmis à l’IGN pour le calcul et à Open-Meteo pour les prévisions. Les pauses sont incluses dans la durée.',
      ),
    );
  }

  async function calculateLoops() {
    const [form, signal] = page('Recherche de boucles');
    const label = el('strong', '', 'Recherche des villages');
    label.setAttribute('role', 'status');
    const status = el('div', 'loop-wait');
    const bar = el('progress');
    bar.setAttribute('aria-label', 'Propositions étudiées');
    bar.max = 3;
    status.append(
      icon('loop'),
      label,
      bar,
      el('span', 'note', state.origin.name + ' · ' + state.km + ' km max.'),
    );
    form.append(status, button('Modifier mes critères', formPage));
    try {
      const data = await LoopPlan.generate(state, {
        signal,
        get: requests(signal),
        cache: routeCache,
        route: (payload) => action('route', payload),
        progress: (name, index, attempt, details) => {
          if (signal.aborted) return;
          bar.value = index + (details ? 0.9 : 0.2 + attempt * 0.2);
          label.textContent =
            index +
            1 +
            '/3 · ' +
            name +
            ' · ' +
            (details ? 'Relief et météo' : attempt ? 'Autre variante' : 'Tracé');
        },
      });
      if (!signal.aborted) compare(data);
    } catch (e) {
      if (signal.aborted) return;
      status.replaceChildren(
        icon('via'),
        el('strong', '', 'Recherche interrompue'),
        el('p', 'note', e.message),
      );
    }
  }

  function compare({ options: routes, error }) {
    const [form] = page(routes.length === 1 ? 'Une boucle trouvée' : 'Comparer les boucles');
    if (routes.length < 3)
      form.append(
        el(
          'p',
          'note',
          error ||
            'Moins de trois tracés distincts respectent vos critères. Essayez une durée plus longue ou un autre départ.',
        ),
      );
    const tabs = el('div', 'loop-tabs'),
      details = el('section', 'loop-info');
    tabs.setAttribute('role', 'group');
    tabs.setAttribute('aria-label', 'Propositions de balade');
    let selected;
    const open = button(
      doc.stops.length > 1 ? 'Remplacer le tracé' : 'Ouvrir dans le roadbook',
      () => {
        if (!selected || !dialog.open) return;
        dialog.close();
        apply(selected.plan.doc, true, true, selected.plan);
      },
      'copper',
    );
    open.prepend(icon('check'));
    const body = el('div', 'loop-body');
    body.append(details);
    form.append(tabs, body, open);
    if (doc.stops.length > 1)
      body.append(
        el(
          'p',
          'note',
          'Les points du brouillon seront remplacés. Utilisez Annuler dans l’éditeur pour les restaurer.',
        ),
      );
    body.append(button('Modifier mes critères', formPage));
    body.append(
      el(
        'p',
        'note',
        'Temps hors trafic, dénivelé et carburant estimés. Pauses libres en centre de commune. Vérifiez les accès avant le départ. Tracé, lieux et relief IGN · Météo Open-Meteo.',
      ),
    );
    if (Roadbook.cycling(state)) {
      const absent = Object.values(Roadbook.variants).filter(name => !routes.some(r => r.style.name === name));
      if (absent.length) form.append(el('p', 'note', 'Indisponible · ' + absent.join(' · ')));
    }
    for (const choice of routes) {
      const tab = button('', () => display(choice, tab), '');
      tab.append(
        el('b', '', choice.style.name),
        el('span', '', km(choice.plan.meters)),
        el('small', '', duration(choice.plan.driving + choice.plan.pauses)),
      );
      tabs.append(tab);
    }
    function display(choice, tab) {
      selected = choice;
      for (const b of tabs.children) b.setAttribute('aria-pressed', String(b === tab));
      const { plan, litres, forecast, gain, nearby } = choice;
      details.replaceChildren();
      body.scrollTop = 0;
      const hero = el('div', 'loop-hero'),
        metrics = el('div', 'loop-metrics');
      const statistic = (title, value) => {
        const item = el('div');
        item.append(el('small', '', title), el('strong', '', value));
        metrics.append(item);
      };
      statistic('Dénivelé +', gain == null ? 'Indisponible' : gain.toLocaleString('fr-FR') + ' m');
      if (plan.cycle) statistic('Voies cyclables', cyclePercent(plan.cycle.cyclePercent));
      else statistic(
        'Carburant',
        litres.toLocaleString('fr-FR', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + ' L',
      );
      statistic('Retour', arrival(plan.finish, plan.doc.start));
      hero.append(drawLoop(plan), metrics);
      details.append(hero);
      const schedule = el('div', 'loop-stops');
      for (const [i, s] of plan.doc.stops.entries()) {
        const t = plan.schedule[i],
          row = el('div', 'loop-stop');
        const text = el('div');
        text.append(el('b', '', s.name));
        if (s.pause)
          text.append(el('small', '', s.pause + ' min · reprise à ' + arrival(t.departure, plan.doc.start)));
        row.append(el('time', '', arrival(t.arrival, plan.doc.start)), text);
        const prediction = forecast?.[i];
        if (prediction?.temp != null) {
          const description = WeatherPlan.condition(prediction.code, prediction.daylight)[1];
          const rain =
            prediction.risk == null
              ? ''
              : (description.startsWith('Pluie') ? ' · ' : ' · pluie ') + prediction.risk + ' %';
          text.append(el('small', '', description + rain));
          row.append(el('strong', '', prediction.temp + ' °C'));
        }
        schedule.append(row);
      }
      details.append(schedule);
      if (forecast?.outside || !forecast || forecast.some((p) => p?.temp == null))
        details.append(
          el(
            'p',
            'note',
            forecast?.outside
              ? 'Date hors de la période de prévision.'
              : 'Prévisions indisponibles pour certains passages.',
          ),
        );
      if (nearby.length) {
        details.append(el('b', 'caption', 'À proximité du tracé'));
        for (const poi of nearby) {
          const item = el('div', 'sight');
          item.append(
            icon('view'),
            el('span', '', poi.name),
            el('small', '', 'km ' + poi.km + ' · ' + poi.meters + ' m'),
          );
          details.append(item);
        }
      }
    }
    display(routes[0], tabs.firstElementChild);
  }
  formPage();
}

// North-up overview of the routed geometry. Keep a common scale on both axes.
function drawLoop(plan) {
  const node = (name, attrs = {}) => {
    const n = document.createElementNS('http://www.w3.org/2000/svg', name);
    for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
    return n;
  };
  const drawing = node('svg', { viewBox: '0 0 170 130', 'aria-label': 'Tracé du parcours', role: 'img' });
  const scale = Math.cos((plan.line[0][1] * Math.PI) / 180);
  const pts = Array.from({ length: 260 }, (_, i) => FuelPlan.at(plan.track, (plan.length * i) / 259));
  const x = pts.map((p) => p[0] * scale),
    y = pts.map((p) => -p[1]);
  const x0 = Math.min(...x),
    y0 = Math.min(...y),
    w = Math.max(...x) - x0,
    h = Math.max(...y) - y0;
  const size = Math.min(146 / Math.max(w, 1e-8), 106 / Math.max(h, 1e-8));
  const project = (p) => [85 + (p[0] * scale - x0 - w / 2) * size, 65 + (-p[1] - y0 - h / 2) * size];
  drawing.append(
    node('polyline', {
      points: pts
        .map((p) =>
          project(p)
            .map((n) => n.toFixed(1))
            .join(','),
        )
        .join(' '),
      pathLength: 1,
    }),
  );
  const loop = FuelPlan.distance(plan.line[0], plan.line.at(-1)) < 20;
  for (let i = 0; i <= plan.sections.length; i++) {
    const last = i === plan.sections.length;
    if (loop && last) break;
    const [cx, cy] = project(plan.line[i ? plan.sections[i - 1].end : 0]);
    drawing.append(
      node('circle', {
        cx,
        cy,
        r: !i || last ? 5 : 3.4,
        fill: last || (loop && !i) ? 'var(--orange)' : 'var(--mint)',
      }),
    );
  }
  return drawing;
}
