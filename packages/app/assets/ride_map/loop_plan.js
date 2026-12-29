'use strict';
// All distances used for acceptance come from the routed legs. The ring of
// nearby villages is only a way of limiting how many routes we have to try.
const LoopPlan = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const book = typeof module === 'undefined' ? Roadbook : require('./roadbook_plan.js');
  const weatherPlan = typeof module === 'undefined' ? WeatherPlan : require('./weather_plan.js');
  const styles = [
    { name: 'Panoramique', profile: 'scenic', scale: 1 },
    { name: 'Sinueuse', profile: 'winding', scale: 0.92 },
    { name: 'Découverte', profile: 'fast', scale: 0.78 },
  ];
  const url = (base, fields) => base + '?' + new URLSearchParams(fields);
  const ign = 'https://data.geopf.fr/';
  const clean = (s) => (typeof s === 'string' ? s.trim().slice(0, 80) : '');
  const position = (f) => {
    const p = f?.geometry?.coordinates;
    if (
      f?.geometry?.type !== 'Point' ||
      !Array.isArray(p) ||
      p.length < 2 ||
      !Number.isFinite(p[0]) ||
      !Number.isFinite(p[1]) ||
      Math.abs(p[0]) > 180 ||
      Math.abs(p[1]) > 85
    )
      return null;
    return p.slice(0, 2);
  };

  async function search(q, get) {
    const result = await get(url(ign + 'geocodage/search', { q, index: 'address,poi', limit: 6 }));
    const found = [];
    for (const f of result.features || []) {
      const p = f.properties;
      const name = clean(p?.label || p?.toponym || p?.name),
        point = position(f);
      if (!name || !point || found.some((s) => s.name === name && geo.distance(s.point, point) < 700))
        continue;
      const first = (x) => clean(Array.isArray(x) ? x[0] : x);
      const area = [first(p.postcode), first(p.city)].filter((t) => t && !name.includes(t)).join(' ');
      found.push({ name, point, area });
    }
    return found;
  }

  // Optional data must not prevent a rider from editing a valid loop.
  async function optional(work, signal) {
    try {
      return await work();
    } catch {
      signal.throwIfAborted();
      return null;
    }
  }

  async function heights(points, get) {
    const result = await get(
      url(ign + 'altimetrie/1.0/calcul/alti/rest/elevation.json', {
        resource: 'ign_rge_alti_wld',
        lon: points.map((p) => p[0].toFixed(5)).join('|'),
        lat: points.map((p) => p[1].toFixed(5)).join('|'),
      }),
    );
    const z = result.elevations?.map((v) => v.z);
    return z?.length === points.length && z.every((n) => Number.isFinite(n) && n >= -450 && n <= 6000)
      ? z
      : null;
  }

  async function towns(origin, radius, get, signal) {
    const sites = new Map();
    const [lon, lat] = origin;
    async function sector(i) {
      const angle = (i * Math.PI) / 4;
      const response = await get(
        url(ign + 'geocodage/search', {
          q: 'Mairie',
          index: 'poi',
          category: 'mairie',
          limit: 10,
          lon: (lon + (radius * Math.sin(angle)) / (111195 * Math.cos((lat * Math.PI) / 180))).toFixed(5),
          lat: (lat + (radius * Math.cos(angle)) / 111195).toFixed(5),
        }),
      );
      for (const f of response.features || []) {
        const point = position(f),
          props = f.properties;
        const name = clean((Array.isArray(props?.city) ? props.city[0] : props?.city) || props?.toponym);
        if (!point || !name) continue;
        const d = geo.distance(point, origin);
        if (d < radius * 0.31 || d > radius * 1.6) continue;
        const key = (Array.isArray(props.citycode) ? props.citycode[0] : props.citycode) || name;
        if (!sites.has(key)) sites.set(key, { name, point, d });
      }
    }
    for (let i = 0; i < 8; i += 4) {
      signal.throwIfAborted();
      await Promise.all([0, 1, 2, 3].map((n) => optional(() => sector(i + n), signal)));
    }
    const list = [...sites.values()].sort((a, b) => a.name.localeCompare(b.name));
    if (list.length < 2)
      throw new Error(
        'Trop peu de lieux accessibles. Vérifiez le réseau ou choisissez un autre départ en France.',
      );
    const z = await optional(
      () =>
        heights(
          list.map((s) => s.point),
          get,
        ),
      signal,
    );
    list.forEach((s, i) => (s.height = z?.[i] ?? 0));
    return list;
  }

  function pairs(list, radius, terrain) {
    const options = [];
    for (const [i, a] of list.entries()) {
      for (const b of list.slice(i + 1)) {
        const d = geo.distance(a.point, b.point);
        // Keep a useful angle at the origin and avoid out-and-back spokes.
        const cos = (a.d * a.d + b.d * b.d - d * d) / (2 * a.d * b.d);
        if (cos > 0.54 || cos < -0.36 || d > 149000 || Math.max(a.d, b.d) > 149000) continue;
        const error =
          Math.abs(a.d / radius - 1) + Math.abs(b.d / radius - 1) + 0.85 * Math.abs(d / radius - 1.23);
        const elevation = Math.min(1.7, (a.height + b.height) / 1300);
        const bonus = terrain === 'mountain' ? elevation * 0.8 : terrain === 'gentle' ? -elevation * 0.6 : 0;
        options.push({ a, b, score: error - bonus });
      }
    }
    return options.sort((a, b) => a.score - b.score);
  }

  function documentFor(input, style, a, b) {
    const { origin, start, avoidHighways, avoidTolls, coffee, lunch } = input;
    const departure = { name: origin.name, point: origin.point, kind: 'via', pause: 0 };
    const stop = (s, pause, label) => ({
      point: s.point,
      kind: pause ? 'pause' : 'via',
      pause,
      name: clean(pause ? label + ' · ' + s.name : s.name),
    });
    return {
      start,
      profile: book.cycling(input) ? 'fast' : style.profile,
      ...book.cycleOptions(input),
      ...(style.variant ? { variant: style.variant } : {}),
      avoidHighways,
      avoidTolls,
      name: clean(style.name + ' · ' + origin.name),
      stops: [
        departure,
        stop(a, coffee, 'Café'),
        stop(b, lunch, 'Déjeuner'),
        { ...departure, name: clean('Retour · ' + origin.name) },
      ],
    };
  }

  function samples(plan, count) {
    return Array.from({ length: count }, (_, i) => geo.at(plan.track, (plan.length * i) / (count - 1)));
  }

  // Compare geometry regardless of direction. The same roads ridden in reverse,
  // or a renamed loop with a small extension, are not a new suggestion.
  function overlaps(a, b) {
    const small = a.length < b.length ? a : b,
      large = small === a ? b : a;
    return samples(small, 49).filter((p) => geo.project(large.track, p, 0, null, 180)).length >= 35;
  }

  function retraces(plan) {
    const pts = samples(plan, 101);
    // Compare the entire loop against later sections, skipping nearby bends.
    const shared = pts.filter((p, i) =>
      geo.project(plan.track, p, (plan.length * (i + 5)) / 100, null, 85),
    ).length;
    const backAtStart = pts.slice(22, 79).some((p) => geo.distance(p, pts[0]) < plan.length * 0.019);
    return shared > 19 || backAtStart;
  }

  async function sights(plan, get, signal) {
    const [lon, lat] = plan.doc.stops[1].point;
    const queries = plan.doc.stops.slice(1, -1).map((s) =>
      url(ign + 'geocodage/reverse', {
        index: 'poi',
        category:
          'musée,monument,office de tourisme,barrage,maison du parc,baignade surveillée,site skiable,col',
        lon: s.point[0],
        lat: s.point[1],
        limit: 10,
      }),
    );
    for (const q of ['Château', 'Musée', 'Col']) {
      queries.push(url(ign + 'geocodage/search', { index: 'poi', q, lon, lat, limit: 50 }));
    }
    const responses = await Promise.all(queries.map((query) => optional(() => get(query), signal)));
    const points = new Map();
    for (const result of responses) {
      for (const f of result?.features || []) {
        const p = position(f),
          name = clean(f.properties?.toponym);
        if (
          !p ||
          !name ||
          points.has(name) ||
          /château d.eau|réservoir|^zone |^détail |^seuil$|^col$|^barrage$/i.test(name)
        )
          continue;
        const match = geo.project(plan.track, p, 0, null, 850);
        if (!match || match.meters < 2000 || match.meters > plan.length - 2000) continue;
        points.set(name, { name, km: Math.round(match.meters / 1000), meters: Math.round(match.d) });
      }
    }
    return [...points.values()]
      .sort((a, b) => a.meters - b.meters)
      .slice(0, 3)
      .sort((a, b) => a.km - b.km);
  }

  async function weather(plan, get, now) {
    if (plan.doc.start < now - 3600000 || plan.finish > now + 15 * 86400000) return { outside: true };
    const day = (t) => new Date(t).toISOString().slice(0, 10);
    const stops = plan.doc.stops;
    const result = await get(
      url('https://api.open-meteo.com/v1/forecast', {
        latitude: stops.map((s) => s.point[1].toFixed(3)).join(','),
        longitude: stops.map((s) => s.point[0].toFixed(3)).join(','),
        hourly: 'temperature_2m,precipitation_probability,weather_code,is_day',
        timezone: 'UTC',
        timeformat: 'unixtime',
        start_date: day(plan.doc.start),
        end_date: day(plan.finish + 3600000),
      }),
    );
    if (!Array.isArray(result) || result.length !== stops.length) return null;
    return result.map(({ hourly }, i) => weatherPlan.forecast(hourly || {}, plan.schedule[i].arrival / 1000));
  }

  async function details(plan, input, get, signal, now) {
    const [elevation, forecast, nearby] = await Promise.all([
      optional(() => heights(samples(plan, Math.min(96, Math.ceil(plan.length / 400) + 1)), get), signal),
      optional(() => weather(plan, get, now), signal),
      optional(() => sights(plan, get, signal), signal),
    ]);
    let gain = null;
    if (elevation) {
      gain = 0;
      let previous = elevation[0];
      for (const z of elevation) {
        if (Math.abs(z - previous) < 4) continue;
        gain += Math.max(0, z - previous);
        previous = z;
      }
      gain = Math.round(gain);
    }
    return { plan, gain, forecast, nearby: nearby || [], litres: (plan.meters * input.consumption) / 100000 };
  }

  function validate(input) {
    const { minutes, km, coffee, lunch, consumption, terrain, origin } = input;
    if (
      !Number.isInteger(minutes) ||
      minutes < 60 ||
      minutes > 720 ||
      !Number.isInteger(km) ||
      km < (book.cycling(input) ? 5 : 30) ||
      km > 500
    )
      throw new Error('Prévoyez entre 1 et 12 h et une distance maximale de ' + (book.cycling(input) ? 5 : 30) + ' à 500 km.');
    if (
      ![coffee, lunch].every((v) => Number.isInteger(v) && v >= 0 && v <= 180) ||
      minutes - coffee - lunch < 45
    )
      throw new Error('Gardez au moins 45 min de route après les pauses.');
    if (!book.cycling(input) && (!Number.isFinite(consumption) || consumption < 1 || consumption > 30))
      throw new Error('Indiquez une consommation de 1 à 30 L/100 km.');
    if (
      !['mountain', 'gentle', 'mixed'].includes(terrain) ||
      !origin ||
      !book.valid(documentFor(input, styles[0], origin, origin))
    )
      throw new Error('Vérifiez le départ et les options du parcours.');
  }

  async function generate(input, { get, route, signal, cache, progress = () => {}, now = Date.now() }) {
    validate(input);
    signal.throwIfAborted();
    const budget = input.minutes - input.coffee - input.lunch;
    const mountain = input.terrain === 'mountain';
    const pace = book.cycling(input) ? book.cycleOptions(input).kph * 1000 / 60 : (mountain ? 575 : 750);
    const radius = Math.min(input.km * 1000, budget * pace) / (mountain ? 5.8 : 5.2);
    const list = await towns(input.origin.point, radius, get, signal);
    const engine = book.routing(async (payload) => {
      signal.throwIfAborted();
      const leg = await Promise.resolve()
        .then(() => route(payload))
        .catch(() => null);
      signal.throwIfAborted();
      if (!leg) error = 'Calcul routier indisponible. Vérifiez la connexion.';
      if (leg?.error && !leg.unroutable) error = leg.error;
      return leg;
    }, cache);
    const output = [],
      used = new Set();
    let error;
    const options = book.cycling(input)
      ? Object.entries(book.variants).map(([variant, name], i) => ({ variant, name, scale: styles[i].scale }))
      : styles;
    for (const [index, style] of options.entries()) {
      let scale = style.scale;
      for (let attempt = 0; attempt < 3; attempt++) {
        signal.throwIfAborted();
        const pair = pairs(list, radius * scale, input.terrain).find(
          ({ a, b }) =>
            !used.has(a) &&
            !used.has(b) &&
            output.every((o) =>
              [a, b].every((v) => !geo.project(o.plan.track, v.point, 0, null, radius * 0.14)),
            ),
        );
        if (!pair) break;
        used.add(pair.a);
        used.add(pair.b);
        const doc = documentFor(input, style, pair.a, pair.b);
        progress(style.name, index, attempt);
        let plan;
        try {
          plan = await engine.calculate(doc);
        } catch {
          signal.throwIfAborted();
          if (error) break;
          scale *= 0.91;
          continue;
        }
        signal.throwIfAborted();
        const ratio = Math.max(plan.meters / (input.km * 1000), plan.driving / (budget * 60));
        if (ratio > 1) {
          scale *= Math.max(0.5, 0.86 / ratio);
          continue;
        }
        if (retraces(plan) || output.some((o) => overlaps(o.plan, plan))) continue;
        progress(style.name, index, attempt, true);
        const detail = await details(plan, input, get, signal, now);
        signal.throwIfAborted();
        output.push({ ...detail, style });
        break;
      }
      if (error) break;
    }
    if (!output.length)
      throw new Error(
        error || 'Aucune boucle compatible. Augmentez la durée ou la distance, ou changez de départ.',
      );
    return { options: output, error };
  }
  return { generate, search, overlaps, validate };
})();
if (typeof module !== 'undefined') module.exports = LoopPlan;
