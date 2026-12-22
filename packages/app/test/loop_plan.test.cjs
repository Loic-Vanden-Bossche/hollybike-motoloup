const { test } = require('node:test');
const assert = require('node:assert/strict');
const loops = require('../assets/ride_map/loop_plan.js');
const book = require('../assets/ride_map/roadbook_plan.js');
const geo = require('../assets/ride_map/fuel_plan.js');

const start = Date.parse('2026-06-07T08:00:00Z');
const input = {
  origin: { name: 'Chambéry', point: [5.912472, 45.580268] },
  start,
  minutes: 240,
  km: 180,
  terrain: 'mountain',
  coffee: 15,
  lunch: 60,
  consumption: 5.2,
  avoidHighways: true,
  avoidTolls: true,
};
function pointFeature(point, properties) {
  return { geometry: { type: 'Point', coordinates: point }, properties };
}
function env() {
  const controller = new AbortController(),
    calls = [],
    urls = [];
  async function get(url) {
    const u = new URL(url),
      params = u.searchParams;
    urls.push(u);
    if (params.get('q') === 'Mairie') {
      // Eight disjoint neighbourhoods. Each supplies a closer alternative.
      const here = [+params.get('lon'), +params.get('lat')];
      const id = Math.round(Math.atan2(here[0] - 5.912472, here[1] - 45.580268) * 20);
      return {
        features: [1, 0.8, 0.55].map((f) =>
          pointFeature(
            here.map((v, i) => input.origin.point[i] + f * (v - input.origin.point[i])),
            { toponym: 'Village ' + id + '-' + f, citycode: [id + '-' + f] },
          ),
        ),
      };
    }
    if (u.pathname.endsWith('/elevation.json')) {
      const points = params.get('lon').split('|');
      return { elevations: points.map((_, i) => ({ z: 300 + Math.min(i, points.length - i - 1) * 10 })) };
    }
    if (u.hostname === 'api.open-meteo.com') {
      const time = Array.from({ length: 6 }, (_, i) => start / 1000 + i * 3600);
      return Array.from({ length: 4 }, () => ({
        hourly: {
          time,
          temperature_2m: time.map((_, i) => i * 2),
          weather_code: time.map(() => 2),
          precipitation_probability: time.map((_, i) => i * 10),
        },
      }));
    }
    if (u.pathname.endsWith('/reverse')) {
      return {
        features: [pointFeature([+params.get('lon'), +params.get('lat')], { toponym: 'Musée du village' })],
      };
    }
    return { features: [] };
  }
  async function route(leg) {
    calls.push(leg);
    const { start: a, end: b } = leg;
    return {
      shape: [a, a.map((v, i) => (v + b[i]) / 2), b],
      meters: Math.round(geo.distance(a, b) * 1.3),
      seconds: 3000,
      junctions: [{ index: 1, road: 'D 91' }],
      alternatives: 2,
    };
  }
  return {
    get,
    route,
    calls,
    urls,
    controller,
    signal: controller.signal,
    cache: new Map(),
    now: start - 3600000,
  };
}

test('Chambéry · three distinct roadbooks respect four hours including lunch and a 180 km maximum', async () => {
  const io = env();
  const result = await loops.generate(input, io);
  assert.deepEqual(
    result.options.map((o) => o.plan.doc.profile),
    ['scenic', 'winding', 'fast'],
  );
  assert.ok(io.calls.every((c) => c.avoidHighways && c.avoidTolls));
  const engine = book.routing(() => assert.fail('recalculating a cached, unmodified leg'), io.cache);
  for (const [i, o] of result.options.entries()) {
    const p = o.plan;
    assert.equal(p.finish - start, 225 * 60000);
    assert.ok(p.meters <= 180000);
    assert.deepEqual(p.line[0], p.line.at(-1));
    assert.deepEqual(
      p.doc.stops.map((s) => s.pause),
      [0, 15, 60, 0],
    );
    assert.ok(o.gain > 0);
    assert.equal(o.litres, (p.meters * 5.2) / 100000);
    assert.equal(o.forecast[0].temp, 0);
    assert.equal(o.forecast[2].risk, 20);
    assert.equal(o.forecast[3].risk, 40);
    assert.ok(o.nearby.some((poi) => poi.name === 'Musée du village'));
    assert.equal(p.junctions.length, 3);
    const copy = book.read(book.feature(p));
    assert.deepEqual(copy.line, p.line);
    assert.match(book.gpx(copy), /Déjeuner/);
    const edit = structuredClone(p.doc);
    edit.stops[2].pause = 45;
    const shorter = await engine.calculate(edit);
    assert.equal(shorter.finish, p.finish - 900000);
    assert.deepEqual(shorter.line, p.line);
    for (const previous of result.options.slice(0, i)) assert.equal(loops.overlaps(p, previous.plan), false);
  }
  assert.ok(io.urls.every((u) => ['data.geopf.fr', 'api.open-meteo.com'].includes(u.hostname)));
});

test('rejects candidates over the time or distance budget even if the other limit fits', async () => {
  for (const change of [{ seconds: 3400 }, { meters: 60001 }]) {
    const io = env();
    await assert.rejects(
      loops.generate(input, { ...io, route: async (q) => ({ ...(await io.route(q)), ...change }) }),
      /Aucune boucle compatible/,
    );
    assert.ok(io.calls.length <= 27);
    assert.ok(!io.urls.some((u) => u.hostname === 'api.open-meteo.com'));
  }
});

test('missing weather, points of interest and elevation never invent readings or block a valid route', async () => {
  const io = env();
  const result = await loops.generate(input, {
    ...io,
    get: async (url) => {
      if (url.includes('Mairie')) return io.get(url);
      throw Error('unavailable');
    },
  });
  for (const o of result.options) {
    assert.equal(o.forecast, null);
    assert.equal(o.gain, null);
    assert.deepEqual(o.nearby, []);
  }
});

test('a distant event has no weather request and no mandatory pause', async () => {
  const io = env();
  const { options } = await loops.generate(
    { ...input, start: start + 86400000 * 45, coffee: 0, lunch: 0 },
    io,
  );
  assert.ok(options.every((o) => o.forecast.outside && o.plan.pauses === 0));
  assert.ok(!io.urls.some((u) => u.hostname === 'api.open-meteo.com'));
});

test('cancellation while routing stops new requests and prevents results from reaching the editor', async () => {
  const io = env();
  await assert.rejects(
    loops.generate(input, {
      ...io,
      route: async (q) => {
        io.controller.abort();
        return io.route(q);
      },
    }),
    { name: 'AbortError' },
  );
  assert.ok(io.calls.length <= 2);
  assert.equal(io.cache.size, 0);
});

test('a partial response is honest and the router is not hammered on a service error', async () => {
  const io = env();
  const result = await loops.generate(input, {
    ...io,
    route: async (q) => (q.profile === 'scenic' ? io.route(q) : { error: 'Indisponible' }),
  });
  assert.equal(result.options.length, 1);
  assert.equal(result.error, 'Indisponible');
  const offline = env();
  await assert.rejects(
    loops.generate(input, {
      ...offline,
      route: async (q) => {
        offline.calls.push(q);
        throw Error('offline');
      },
    }),
    /indisponible/,
  );
  assert.ok(offline.calls.length <= 2);
});

test('the same geometry in reverse is not a distinct loop', async () => {
  const { options } = await loops.generate(input, env());
  const a = options[0].plan;
  const b = { length: a.length, track: a.track.map(([x, y, d]) => [x, y, a.length - d]).reverse() };
  assert.equal(loops.overlaps(a, b), true);
});

test('invalid inputs never trigger a request and homonymous towns can be distinguished', async () => {
  const io = env();
  for (const invalid of [
    { minutes: 90 },
    { km: 10 },
    { coffee: -1 },
    { consumption: 0 },
    { origin: null },
    { start: NaN },
  ]) {
    await assert.rejects(loops.generate({ ...input, ...invalid }, io));
  }
  assert.equal(io.urls.length, 0);
  const hits = await loops.search('Chambéry', async () => ({
    features: [
      pointFeature([5.91, 45.58], { toponym: 'Chambéry', postcode: ['73000'] }),
      pointFeature([5.911, 45.581], { label: 'Chambéry', postcode: '73000' }),
      pointFeature([-0.58, 44.76], { toponym: 'Chambéry', postcode: ['33140'], city: ['Villenave-d’Ornon'] }),
      pointFeature([6.12,45.55], { name: 'Col', city:'Savoie' }),
      pointFeature([NaN, 0], { label: 'Bad' }),
    ],
  }));
  assert.deepEqual(
    hits.map((h) => h.area),
    ['73000', '33140 Villenave-d’Ornon', 'Savoie'],
  );
});

test('mountain and gentle rides favour different villages when elevations are available', async () => {
  for (const terrain of ['mountain', 'gentle']) {
    const io = env();
    const { options } = await loops.generate(
      { ...input, terrain },
      {
        ...io,
        get: async (url) => {
          const u = new URL(url);
          if (!u.pathname.endsWith('/elevation.json')) return io.get(url);
          const points = u.searchParams.get('lat').split('|');
          return { elevations: points.map((lat) => ({ z: +lat > input.origin.point[1] ? 1000 : 100 })) };
        },
      },
    );
    for (const stop of options[0].plan.doc.stops.slice(1, -1)) {
      assert.equal(stop.point[1] > input.origin.point[1], terrain === 'mountain');
    }
  }
});

test('rejects two out-and-back rides joined at the departure instead of a loop', async () => {
  const io = env();
  await assert.rejects(
    loops.generate(input, {
      ...io,
      route: async (q) => {
        const leg = await io.route(q);
        if (q.start !== input.origin.point && q.end !== input.origin.point) {
          leg.shape = [q.start, input.origin.point, q.end];
        }
        return leg;
      },
    }),
    /Aucune boucle compatible/,
  );
});
