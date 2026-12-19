// Coordinates in documents and on the wire are [longitude, latitude].
const Roadbook = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const kinds = { via: 'Passage', pause: 'Pause', food: 'Restaurant', view: 'Panorama', fuel: 'Station' };
  const profiles = { fast: 'Rapide', winding: 'Sinueux', scenic: 'Panoramique' };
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
  function payload(doc, i) {
    return {
      start: doc.stops[i].point,
      end: doc.stops[i + 1].point,
      profile: doc.profile,
      avoidHighways: doc.avoidHighways,
      avoidTolls: doc.avoidTolls,
    };
  }
  function check(leg, input) {
    return (
      leg &&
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
  function routing(fetchLeg) {
    const cache = new Map(),
      pending = new Map();
    let version = 0;
    async function leg(input) {
      const key = JSON.stringify(input);
      if (cache.has(key)) return cache.get(key);
      if (!pending.has(key)) {
        const work = Promise.resolve()
          .then(() => fetchLeg(input))
          .then((value) => {
            if (!check(value, input)) throw new Error(value?.error || 'Aucune route compatible');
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
              const length = geo.distance(input.start, input.end);
              if (length < 20) throw new Error('Écartez les points de 20 m au minimum');
              if (length > 150000) throw new Error('Ajoutez un passage intermédiaire tous les 150 km');
              legs[i] = await leg(input);
            } catch (error) {
              if (id !== version) return;
              failed = true;
              throw new Error('Tronçon ' + (i + 1) + ' · ' + error.message);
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
              throw new Error('Raccord au point ' + (i + 1) + ' · ' + error.message);
            }
          }
        }
        return id === version ? assemble(d, legs) : null;
      },
    };
  }
  function assemble(doc, legs) {
    if (!valid(doc) || !legs.length || legs.length !== doc.stops.length - 1)
      throw new Error('Parcours incomplet');
    let meters = 0,
      driving = 0,
      pauses = 0,
      time = doc.start,
      length = 0;
    const schedule = [],
      line = [],
      track = [],
      sections = [],
      junctions = [];
    for (let i = 0; i < doc.stops.length; i++) {
      const stop = doc.stops[i];
      const pause = stop.pause * 60;
      schedule.push({ arrival: time, departure: time + pause * 1000, meters });
      pauses += pause;
      time += pause * 1000;
      if (i === legs.length) break;
      const leg = legs[i];
      if (!check(leg, payload(doc, i))) throw new Error('Tronçon invalide');
      if (line.length && geo.distance(line.at(-1), leg.shape[0]) > 5)
        throw new Error('Tronçons disjoints · Déplacez le point ' + (i + 1));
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
      sections.push({ end: line.length - 1, meters: leg.meters, seconds: leg.seconds });
      meters += leg.meters;
      driving += leg.seconds;
      time += leg.seconds * 1000;
    }
    if (
      geo.distance(doc.stops[0].point, doc.stops.at(-1).point) < 1 &&
      geo.distance(line[0], line.at(-1)) > 5
    )
      throw new Error('Boucle incomplète · Déplacez le départ');
    return {
      doc,
      schedule,
      meters,
      driving,
      pauses,
      finish: time,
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
        roadbook: {
          version: 1,
          doc: plan.doc,
          sections: plan.sections,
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
    const legs = data.sections.map(({ end, meters, seconds }) => {
      if (!Number.isInteger(end) || end <= start || end >= coords.length) throw new Error('Étape illisible');
      const shape = coords.slice(start, end + 1);
      const junctions = Array.isArray(data.junctions)
        ? data.junctions.filter(j => j?.index > start && j.index < end).map(j => ({ ...j, index: j.index - start }))
        : [];
      start = end;
      return {
        shape,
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
  return { valid, profiles, kinds, limits, routing, assemble, read, feature, gpx };
})();
if (typeof module !== 'undefined') module.exports = Roadbook;
