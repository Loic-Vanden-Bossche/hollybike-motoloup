// Points are [longitude, latitude, cumulative metres] from prepareReplay.
// All projection and filtering stays on the phone.
const FuelPlan = (() => {
  const rad = Math.PI / 180;
  const delta = (a, b) => [
    (b[0] - a[0]) * 111195 * Math.cos(((a[1] + b[1]) * rad) / 2),
    (b[1] - a[1]) * 111195,
  ];
  const distance = (a, b) => Math.hypot(...delta(a, b));
  const xy = (p) => [Number(p[0].toFixed(6)), Number(p[1].toFixed(6))];

  function at(track, meters) {
    let lo = 0,
      hi = track.length - 1;
    while (lo + 1 < hi) {
      const mid = (lo + hi) >> 1;
      if (track[mid][2] < meters) lo = mid;
      else hi = mid;
    }
    const a = track[lo],
      b = track[hi],
      t = Math.min(1, Math.max(0, (meters - a[2]) / (b[2] - a[2])));
    return xy([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
  }

  // Skip whole blocks of the GPX before checking individual segments. A
  // 16,000-point ride can cross hundreds of stations in a dense region.
  const indexes = new WeakMap();
  function blocks(track) {
    if (indexes.has(track)) return indexes.get(track);
    const result = [];
    for (let i = 0; i < track.length - 1; i += 64) {
      const end = Math.min(track.length - 1, i + 64);
      const points = track.slice(i, end + 1);
      const x = points.map((p) => p[0]),
        y = points.map((p) => p[1]);
      result.push({
        i,
        end,
        west: Math.min(...x),
        east: Math.max(...x),
        south: Math.min(...y),
        north: Math.max(...y),
      });
    }
    indexes.set(track, result);
    return result;
  }

  // At a crossing prefer the previous leg until the GPS clearly moves away.
  function project(track, point, from = 0, previous = null, range = Infinity) {
    let best = null,
      score = range;
    const lonScale = 111195 * Math.cos(point[1] * rad);
    for (const block of blocks(track)) {
      if (
        track[block.end][2] < from ||
        (block.west - point[0]) * lonScale > score ||
        (point[0] - block.east) * lonScale > score ||
        (block.south - point[1]) * 111195 > score ||
        (point[1] - block.north) * 111195 > score
      )
        continue;
      for (let i = block.i + 1; i <= block.end; i++) {
        const a = track[i - 1],
          b = track[i];
        if (b[2] < from) continue;
        const x = (b[0] - a[0]) * lonScale,
          y = (b[1] - a[1]) * 111195;
        const px = (point[0] - a[0]) * lonScale,
          py = (point[1] - a[1]) * 111195;
        const t = Math.max(0, Math.min(1, (px * x + py * y) / (x * x + y * y)));
        const d = Math.hypot(px - x * t, py - y * t);
        const meters = a[2] + t * (b[2] - a[2]);
        if (meters < from) continue;
        const rank = d + (previous === null ? 0 : Math.min(80, Math.abs(meters - previous) * 0.03));
        if (rank < score) {
          score = rank;
          best = { meters, d };
        }
      }
    }
    return best;
  }

  // On a loop the last street can be a few metres closer to a parked bike
  // than the outbound street. Use the departure as a tie-breaker only until
  // the rider has a known position on the route. Station projections must
  // still consider every upcoming pass, including the return leg.
  function locate(track, point, previous = null) {
    if (previous == null && distance(track[0], point) <= 80 &&
        distance(track[0], track.at(-1)) <= 150) previous = 0;
    return project(track, point, 0, previous);
  }

  function area(track, here, progress) {
    const centers = [];
    function add(p) {
      centers.push(p.slice(0, 2).map((v) => Math.round(v * 100) / 100));
    }
    add(here);
    if (track.length > 1) {
      for (let d = progress; d < track.at(-1)[2] && centers.length < 63; d += 10000) add(at(track, d));
      add(track.at(-1));
    }
    return centers;
  }

  const nearFinish = (track, progress) => track.length > 1 && track.at(-1)[2] - progress < 100;

  function candidate(station, here, track, progress, along, avoidHighway) {
    const air = distance(here, station.point);
    const trip = { stationId: station.id, avoidHighway };
    if (!along) {
      if (air > 10000) return null;
      return { air, trip: { ...trip, start: xy(here) } };
    }
    if (track.length < 2) return null;
    const total = track.at(-1)[2];
    if (nearFinish(track, progress)) return null;
    const nearest = project(track, station.point, progress, null, 3001);
    if (!nearest || nearest.d > 3000 || nearest.meters < progress) return null;
    // A clamped endpoint on the remaining line must not turn a passed
    // station into an upcoming one. Allow a genuine second pass on loops.
    if (progress > 0) {
      const overall = project(track, station.point, 0, null, nearest.d + 1);
      if (overall.meters < progress && overall.d + 30 < nearest.d) return null;
    }
    const d = nearest.meters;
    const start = Math.max(progress, d - 1500),
      end = Math.min(total, d + 1500);
    trip.start = at(track, start);
    trip.via = at(track, d);
    trip.end = at(track, end);
    if (distance(trip.start, trip.end) < 25) return null;
    return { air, ahead: d - progress, entry: start, exit: end, trip };
  }

  // Gross difference for a fill, relative to the most expensive displayed
  // option. Rank by money including extra fuel and a transparent time weight.
  function score(result, liters, consumption) {
    const r = result.route;
    if (!r) return Infinity;
    return (
      result.price * (liters + (Math.max(0, r.extraMeters) / 100000) * consumption) +
      Math.max(0, r.extraSeconds) / 600
    );
  }
  return { distance, at, project, locate, area, nearFinish, candidate, score };
})();
if (typeof module !== 'undefined') module.exports = FuelPlan;
