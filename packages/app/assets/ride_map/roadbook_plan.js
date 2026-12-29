// Coordinates in documents and on the wire are [longitude, latitude].
const Roadbook = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const kinds = { via: 'Passage', pause: 'Pause', food: 'Restaurant', view: 'Panorama', fuel: 'Station' };
  const profiles = { fast: 'Rapide', winding: 'Sinueux', scenic: 'Panoramique' };
  const activities = {
    moto: 'Moto', road: 'Vélo de route', leisure: 'Balade sur voie verte', hybrid: 'VTC', gravel: 'Gravel', mtb: 'VTT',
  };
  const speeds = { road: 23, leisure: 14, hybrid: 17, gravel: 16, mtb: 11 };
  const variants = { direct: 'Direct', cycleways: 'Voies cyclables', flat: 'Moins de montées' };
  const cycling = (d) => Object.hasOwn(speeds, d?.activity);
  function cycleOptions(d) {
    if (!cycling(d)) return {};
    return {
      activity: d.activity,
      variant: d.variant ?? 'direct',
      kph: d.kph ?? speeds[d.activity],
      ...(d.activity === 'mtb' || d.activity === 'gravel'
        ? { technical: d.technical ?? 'moderate', trailPercent: d.trailPercent ?? (d.activity === 'mtb' ? 75 : 50) }
        : {}),
    };
  }
  const limits = { stops: 24, total: 90000 };
  const point = (p) =>
    Array.isArray(p) &&
    p.length === 2 &&
    p.every(Number.isFinite) &&
    Math.abs(p[0]) <= 180 &&
    Math.abs(p[1]) <= 85;
  const text = (s) => typeof s === 'string' && s.trim().length && s.length <= 80;
  const valid = (d) =>
    d &&
    text(d.name) &&
    Number.isSafeInteger(d.start) &&
    d.start >= 0 &&
    d.start < 4102444800000 &&
    Object.hasOwn(profiles, d.profile) &&
    (d.activity == null || Object.hasOwn(activities, d.activity)) &&
    (d.variant == null || Object.hasOwn(variants, d.variant)) &&
    (d.kph == null || (Number.isFinite(d.kph) && d.kph >= 3 && d.kph <= 60)) &&
    (d.trailPercent == null || (Number.isInteger(d.trailPercent) && d.trailPercent >= 0 && d.trailPercent <= 100)) &&
    (d.technical == null || ['easy', 'moderate', 'hard'].includes(d.technical)) &&
    typeof d.avoidTolls === 'boolean' &&
    typeof d.avoidHighways === 'boolean' &&
    Array.isArray(d.stops) &&
    d.stops.length <= limits.stops &&
    d.stops.every(
      (s) =>
        point(s?.point) &&
        text(s.name) &&
        Object.hasOwn(kinds, s.kind) &&
        Number.isInteger(s.pause) &&
        s.pause >= 0 &&
        s.pause <= 360,
    );
  // Keep the intended destination when adding a stop, even while a leg
  // is recalculating. The editor always lets the rider override the position.
  function insertion(stops, plan, point) {
    if (stops.length < 2) return stops.length;
    if (plan && point) {
      const match = geo.project(plan.track, point);
      const index = plan.sections.findIndex((s) => plan.track[s.end][2] >= match?.meters);
      if (index >= 0) return index + 1;
    }
    return stops.length - 1;
  }

  function move(stops, from, to) {
    const next = stops.slice();
    next.splice(to, 0, ...next.splice(from, 1));
    return next;
  }

  function legProblem(a, b) {
    const length = geo.distance(a, b);
    if (length < 20) return 'Écartez les points de 20 m au minimum';
    if (length > 150000) return 'Ajoutez un passage intermédiaire tous les 150 km';
    return null;
  }

  // A rename or a change of schedule must not discard an already selected
  // geometry (including snapped junctions and generated alternatives).
  function retime(plan, doc) {
    if (!plan || !valid(doc)) return null;
    const before = plan.doc;
    if (
      JSON.stringify(cycleOptions(before)) !== JSON.stringify(cycleOptions(doc)) ||
      before.profile !== doc.profile ||
      before.avoidHighways !== doc.avoidHighways ||
      before.avoidTolls !== doc.avoidTolls ||
      before.stops.length !== doc.stops.length ||
      before.stops.some((s, i) => s.point.some((v, j) => v !== doc.stops[i].point[j]))
    )
      return null;
    return { ...plan, doc, ...timing(doc, plan.sections) };
  }
  function timing(doc, sections) {
    let finish = doc.start,
      pauses = 0,
      meters = 0,
      driving = 0;
    const schedule = doc.stops.map((stop, i) => {
      const row = { arrival: finish, departure: finish + stop.pause * 60000, meters };
      pauses += stop.pause * 60;
      const section = sections[i];
      finish = row.departure;
      if (section) {
        finish += section.seconds * 1000;
        driving += section.seconds;
        meters += section.meters;
      }
      return row;
    });
    return { schedule, finish, pauses, meters, driving };
  }
  function payload(doc, i) {
    return {
      start: doc.stops[i].point,
      end: doc.stops[i + 1].point,
      profile: cycling(doc) ? 'fast' : doc.profile,
      avoidHighways: cycling(doc) || doc.avoidHighways,
      avoidTolls: cycling(doc) || doc.avoidTolls,
      ...cycleOptions(doc),
    };
  }
  function check(leg, input) {
    return (
      leg &&
      (!cycling(input) || (leg.cycle && leg.cycle.variant === input.variant && Array.isArray(leg.cycle.terrain))) &&
      Array.isArray(leg.shape) &&
      leg.shape.length >= 2 &&
      leg.shape.length <= 30000 &&
      leg.shape.every(point) &&
      geo.distance(input.start, leg.shape[0]) <= 151 &&
      geo.distance(input.end, leg.shape.at(-1)) <= 151 &&
      Number.isFinite(leg.meters) &&
      leg.meters >= 10 &&
      leg.meters <= 400000 &&
      Number.isFinite(leg.seconds) &&
      leg.seconds > 0 &&
      leg.seconds <= 86400
    );
  }
  // Invalidate immediately on edits. A request can still finish and warm the
  // cache, but it can no longer replace the newer route or enable an export.
  function routing(fetchLeg, cache = new Map()) {
    const pending = new Map();
    let version = 0;
    async function leg(input) {
      const key = JSON.stringify(input);
      if (cache.has(key)) return cache.get(key);
      if (!pending.has(key)) {
        const work = Promise.resolve()
          .then(() => fetchLeg(input))
          .then((value) => {
            if (!check(value, input)) throw new Error(value?.error || 'Aucune route compatible');
            if (cycling(input)) value = { ...value, checked: Date.now() };
            cache.set(key, value);
            if (cache.size > 48) cache.delete(cache.keys().next().value);
            return value;
          })
          .finally(() => pending.delete(key));
        pending.set(key, work);
      }
      return pending.get(key);
    }
    return {
      invalidate() {
        version++;
      },
      async calculate(d, progress = () => {}) {
        const id = ++version;
        if (!valid(d) || d.stops.length < 2) return null;
        const legs = Array(d.stops.length - 1);
        let cursor = 0,
          done = 0,
          failed = false;
        async function worker() {
          while (id === version && !failed && cursor < legs.length) {
            const i = cursor++,
              input = payload(d, i);
            try {
              const reason = legProblem(input.start, input.end);
              if (reason) throw new Error(reason);
              legs[i] = await leg(input);
            } catch (error) {
              if (id !== version) return;
              failed = true;
              throw Object.assign(new Error('Tronçon ' + (i + 1) + ' · ' + error.message), { leg: i });
            }
            if (id === version && !failed) progress(++done, legs.length);
          }
        }
        await Promise.all([worker(), worker()]);
        // Opposite carriageways can give one stop two different snapped
        // positions. Re-route from the previous arrival, never draw a shortcut.
        const loop = geo.distance(d.stops[0].point, d.stops.at(-1).point) < 1;
        for (let i = 1; i < legs.length && id === version; i++) {
          const start = legs[i - 1].shape.at(-1);
          const close = loop && i === legs.length - 1;
          const end = close ? legs[0].shape[0] : d.stops[i + 1].point;
          if (
            geo.distance(start, legs[i].shape[0]) > 5 ||
            (close && geo.distance(end, legs[i].shape.at(-1)) > 5)
          ) {
            try {
              legs[i] = await leg({ ...payload(d, i), start, end });
            } catch (error) {
              if (id !== version) return null;
              throw Object.assign(new Error('Raccord au point ' + (i + 1) + ' · ' + error.message), {
                leg: i,
              });
            }
          }
        }
        return id === version ? assemble(d, legs) : null;
      },
    };
  }
  // Keep the original shape indices for each leg, rebased after shared vertices
  // are collapsed. Gaps remain unknown even if the rest of the leg is surveyed.
  function terrainAt(leg, offsets) {
    const ranges = [];
    let cursor = 0;
    const add = (to, row = {}) => {
      if (offsets[to] > offsets[cursor]) {
        ranges.push({
          from: offsets[cursor], to: offsets[to],
          surface: typeof row.surface === 'string' ? row.surface.slice(0, 60) : 'unknown',
          kind: ['road', 'cycleway', 'walk', 'steps', 'trail'].includes(row.kind) ? row.kind : 'unknown',
          ...(['easy', 'moderate', 'hard'].includes(row.technical) ? { technical: row.technical } : {}),
        });
      }
      cursor = to;
    };
    for (const row of leg.cycle.terrain) {
      if (!Number.isInteger(row?.from) || !Number.isInteger(row.to) ||
          row.from < cursor || row.from >= row.to || row.to >= offsets.length) continue;
      if (row.from > cursor) add(row.from);
      add(row.to, row);
    }
    if (cursor < offsets.length - 1) add(offsets.length - 1);
    return ranges;
  }
  function cycleMetrics(sections, elevations) {
    const meters = sections.reduce((sum, s) => sum + s.meters, 0);
    const weighted = (name) => sections.every((s) => Number.isFinite(s.cycle?.[name]))
      ? Math.round(sections.reduce((sum, s) => sum + s.meters * s.cycle[name], 0) / meters)
      : null;
    return {
      elevations,
      knownPercent: weighted('knownPercent'), cyclePercent: weighted('cyclePercent'),
      ascent: sections.every((s) => Number.isFinite(s.cycle?.ascent))
        ? sections.reduce((sum, s) => sum + s.cycle.ascent, 0) : null,
      checked: sections.every(s => Number.isFinite(s.checked)) ? Math.min(...sections.map(s => s.checked)) : null,
      terrain: sections.flatMap((s) => s.cycle.terrain),
    };
  }
  function assemble(doc, legs) {
    if (!valid(doc) || !legs.length || legs.length !== doc.stops.length - 1)
      throw new Error('Parcours incomplet');
    let length = 0;
    const line = [],
      track = [],
      elevations = [],
      sections = [],
      junctions = [];
    for (let i = 0; i < legs.length; i++) {
      const leg = legs[i];
      if (!check(leg, payload(doc, i))) throw new Error('Tronçon invalide');
      if (line.length && geo.distance(line.at(-1), leg.shape[0]) > 5)
        throw Object.assign(new Error('Tronçons disjoints · Déplacez le point ' + (i + 1)), { leg: i - 1 });
      const first = line.length;
      const offsets = [];
      for (const p of leg.shape) {
        const dist = line.length ? geo.distance(line.at(-1), p) : 0;
        const duplicate = line.length && dist < 0.01;
        offsets.push(duplicate ? line.length - 1 : line.length);
        if (duplicate) continue;
        length += dist;
        line.push(p);
        track.push([p[0], p[1], length]);
      }
      if (Array.isArray(leg.junctions)) {
        for (const mark of leg.junctions) {
          if (Number.isInteger(mark?.index) && mark.index > 0 && mark.index < offsets.length - 1)
            junctions.push({ ...mark, index: offsets[mark.index] });
        }
      }
      if (line.length > limits.total) throw new Error('Tracé trop long · Divisez la sortie en étapes');
      if (line.length <= first || line.length < 2) throw new Error('Tracé vide');
      const section = { end: line.length - 1, meters: leg.meters, seconds: leg.seconds };
      if (cycling(doc)) {
        const { variant, ascent, cyclePercent, knownPercent } = leg.cycle;
        for (const [i, index] of offsets.entries()) {
          const value = leg.cycle.elevations?.[i];
          if (Number.isFinite(value)) elevations[index] = value;
          else if (elevations[index] == null) elevations[index] = null;
        }
        section.checked = leg.checked;
        section.cycle = { variant, ascent, cyclePercent, knownPercent, terrain: terrainAt(leg, offsets) };
      }
      sections.push(section);
    }
    if (
      geo.distance(doc.stops[0].point, doc.stops.at(-1).point) < 1 &&
      geo.distance(line[0], line.at(-1)) > 5
    )
      throw new Error('Boucle incomplète · Déplacez le départ');
    return {
      doc,
      ...timing(doc, sections),
      ...(cycling(doc) ? { cycle: cycleMetrics(sections, elevations) } : {}),
      line,
      track,
      length,
      sections,
      junctions,
      relief: legs.some((l) => l.relief),
      alternatives: legs.some((l) => l.alternatives > 1),
    };
  }
  function feature(plan) {
    return {
      type: 'Feature',
      properties: {
        name: plan.doc.name,
        activity: plan.doc.activity ?? 'moto',
        roadbook: {
          version: 1,
          doc: plan.doc,
          sections: plan.sections,
          ...(plan.cycle ? { elevations: plan.cycle.elevations } : {}),
          junctions: plan.junctions,
          relief: plan.relief,
          alternatives: plan.alternatives,
        },
      },
      geometry: { type: 'LineString', coordinates: plan.line },
    };
  }
  // An attached roadbook always reopens on the published geometry, independent
  // of later changes in the routing provider or its availability.
  function read(feature) {
    const data = feature?.properties?.roadbook;
    const coords = feature?.geometry?.coordinates;
    if (
      data?.version !== 1 ||
      !valid(data.doc) ||
      !Array.isArray(coords) ||
      coords.length > limits.total ||
      !Array.isArray(data.sections) ||
      data.sections.length !== data.doc.stops.length - 1
    )
      throw new Error('Roadbook illisible');
    let start = 0;
    const legs = data.sections.map(({ end, meters, seconds, cycle, checked }) => {
      if (!Number.isInteger(end) || end <= start || end >= coords.length) throw new Error('Étape illisible');
      const shape = coords.slice(start, end + 1);
      const junctions = Array.isArray(data.junctions)
        ? data.junctions
            .filter((j) => j?.index > start && j.index < end)
            .map((j) => ({ ...j, index: j.index - start }))
        : [];
      const offset = start;
      start = end;
      return {
        shape,
        ...(cycling(data.doc) ? {
          checked,
          cycle: {
            elevations: Array.isArray(data.elevations) ? data.elevations.slice(offset, end + 1) : [],
            ...cycle, variant: cycle?.variant ?? data.doc.variant ?? 'direct',
            terrain: Array.isArray(cycle?.terrain)
              ? cycle.terrain.map((r) => ({...r, from: r.from - offset, to: r.to - offset})) : [],
          },
        } : {}),
        junctions,
        meters,
        seconds,
        relief: data.relief === true,
        alternatives: data.alternatives ? 2 : 1,
      };
    });
    if (start !== coords.length - 1) throw new Error('Tracé incomplet');
    return assemble(data.doc, legs);
  }
  // Sample metres, not vertices. The bike stays on the route while the
  // camera crosses the insides of tight bends. Taper at both endpoints.
  function flightPose(track, distance, previous, seconds) {
    const total = track.at(-1)[2];
    const point = geo.at(track, distance);
    const wave = Math.sin(Math.PI * distance / total);
    const zoom = Math.min(15, Math.max(10, 17.6 - Math.log2(total / 1000 + 1))) + .32 * wave;
    const cosine = Math.cos(point[1] * Math.PI / 180);
    const metresPerPixel = 40075016 * cosine / (512 * 2 ** zoom);
    const span = Math.min(total * .014, 48 * metresPerPixel, distance, total - distance);
    const center = point.slice();
    for (let i = 1; i <= 3 && span > 0; i++) {
      const before = geo.at(track, distance - i * span / 3);
      const after = geo.at(track, distance + i * span / 3);
      for (let j = 0; j < 2; j++) {
        center[j] += (4 - i) / 16 * (before[j] + after[j] - 2 * point[j]);
      }
    }

    // A hairpin may put both ends of the chord on top of each other.
    // Hold that bearing and limit the shortest turn by elapsed time.
    const back = geo.at(track, distance - total * .025);
    const ahead = geo.at(track, distance + total * .045);
    const course = Math.atan2((ahead[0] - back[0]) * cosine, ahead[1] - back[1]) * 180 / Math.PI;
    let bearing = previous ?? course;
    if (previous != null && geo.distance(back, ahead) > total * .003) {
      const delta = course - previous;
      const turn = delta - 360 * Math.round(delta / 360);
      const limit = 15 * seconds;
      bearing += Math.max(-limit, Math.min(limit, turn * (1 - Math.exp(-seconds / .95))));
    }
    return { point, camera: { center, bearing, zoom, pitch: 48 + 9 * wave } };
  }
  const xml = (s) =>
    s
      .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
  function gpx(plan) {
    const location = (p) => 'lat="' + p[1].toFixed(6) + '" lon="' + p[0].toFixed(6) + '"';
    const out = [
      '<?xml version="1.0" encoding="UTF-8"?>',
      '<gpx version="1.1" creator="HollyBike" xmlns="http://www.topografix.com/GPX/1/1">',
    ];
    plan.doc.stops.forEach((s, i) => {
      out.push(
        '<wpt ' +
          location(s.point) +
          '><time>' +
          new Date(plan.schedule[i].arrival).toISOString() +
          '</time><name>' +
          xml(s.name) +
          '</name><desc>' +
          kinds[s.kind] +
          ' · ' +
          s.pause +
          ' min</desc><type>' +
          s.kind +
          '</type></wpt>',
      );
    });
    out.push('<trk><name>' + xml(plan.doc.name) + '</name><trkseg>');
    for (const p of plan.line) out.push('<trkpt ' + location(p) + '/>');
    out.push('</trkseg></trk></gpx>');
    return out.join('\n');
  }
  return { valid, profiles, activities, cycling, cycleOptions, speeds, variants, kinds, limits, routing, assemble, read, feature, gpx, insertion, move, retime, flightPose };
})();
if (typeof module !== 'undefined') module.exports = Roadbook;
