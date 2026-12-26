// Distances are measured along one stage in metres. Only the pump access
// and return legs come from the routing service. Never assume a zero detour.
const FuelAssistant = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const maxRoutes = 12;

  // A local key for anonymous GPX tracks. An event step has a stable id
  // even when the file URL is signed again. No GPS fix is persisted.
  function scope(track, stepId) {
    if (stepId) return 'step:' + stepId;
    if (track.length < 2) return 'nearby';
    let hash = 2166136261;
    for (const p of track) {
      for (const n of p.slice(0, 2)) hash = Math.imul(hash ^ Math.round(n * 1e5), 16777619);
    }
    return 'track:' + (hash >>> 0);
  }

  // A station comparison uses fallback values, never a measured tank or average.
  function profile({ bike, liters, consumption, fuel }) {
    return {
      tank: bike ? bike.tank ?? '' : liters,
      average: bike?.needsConsumption ? '' : consumption,
      grade: bike?.needsFuel ? '' : fuel,
    };
  }

  function capacity(tank, consumption) {
    return Math.floor(100 * tank / consumption);
  }

  function range(prefs, key, progress, group, now) {
    const { bike, reading, consumption } = prefs;
    if (!bike || !reading || reading.key !== key || !Number.isFinite(reading.time) || reading.time > now + 3000 || now - reading.time > 86400000 ||
        !Number.isFinite(reading.limit) || !Number.isFinite(consumption) || consumption <= 0 ||
        !Number.isFinite(bike.tank) || !Number.isFinite(bike.reserve)) return null;
    const maximum = capacity(bike.tank, consumption);
    if (maximum <= bike.reserve || bike.reserve < 0) return null;
    const remaining = Math.min(maximum * 1000, Math.max(0, reading.limit - progress));
    const own = progress + Math.max(0, remaining - bike.reserve * 1000);
    const full = (maximum - bike.reserve) * 1000;
    const useGroup = group?.sharing && group.others > 0;
    const reach = useGroup ? Math.min(own, group.reach) : own;
    return {
      maximum, remaining, own, ownFull: full, reach, usable: Math.max(0, reach - progress),
      full: useGroup ? Math.min(full, group.full) : full,
      fuels: useGroup ? group.fuels : [], others: useGroup ? group.others : 0,
    };
  }

  // The station search and dashboard must honour exactly the same filters.
  function candidates(stations, prefs, here, track, progress, along, now) {
    const rows = [];
    for (const s of stations) {
      const rate = s.fuels[prefs.fuel];
      if (!rate || (prefs.card && !s.card) || (prefs.avoid && s.highway)) continue;
      const old = now - rate.updated > 604800000;
      if (prefs.recent && old) continue;
      const candidate = geo.candidate(s, here, track, progress, along, !!prefs.avoid);
      if (candidate) rows.push({
        ...s, ...rate, ...candidate, old, key: JSON.stringify(candidate.trip),
        at: along ? progress + candidate.ahead : null,
      });
    }
    return rows;
  }

  function compatible(s, range) {
    return range.fuels.every((grade) => s.fuels[grade]);
  }

  // Spread the limited request budget across successive refuelling windows,
  // so twelve nearby city stations cannot consume the whole budget.
  function shortlist(stations, range, origin, end) {
    if (!range || end <= range.reach || range.reach <= origin) return [];
    const pool = stations.filter((s) => compatible(s, range) && s.at >= origin);
    if (!pool.length) return [];
    const result = new Set();
    let start = origin;
    for (let limit = range.reach; start < end && limit < end; limit += range.full) {
      const area = pool.filter((s) => s.at >= start && s.at <= limit);
      const late = area.filter((s) => s.at >= start + (limit - start) * .55);
      const cheapest = (rows) => rows.sort((a,b) => a.price - b.price || b.at - a.at)[0];
      if (area.length) {
        if (late.length) result.add(cheapest(late));
        result.add(cheapest(area));
        result.add(area.sort((a,b) => b.at - a.at)[0]);
        result.add(area.sort((a,b) => a.at - b.at)[0]);
      }
      if (result.size >= maxRoutes || range.full <= 0) break;
      start = limit;
    }
    // Spend unused slots on alternatives that can be reached before a fill.
    for (const s of pool.filter(s => s.at <= range.reach).sort((a,b) => a.price - b.price || a.at - b.at)) {
      if (result.size >= maxRoutes) break;
      result.add(s);
    }
    return [...result].slice(0, maxRoutes);
  }

  function cost(s, prefs) {
    const route = s.route;
    if (!Number.isFinite(route?.extraMeters) || !Number.isFinite(route.extraSeconds)) return null;
    const extraLiters = Math.max(0, route.extraMeters) * prefs.consumption / 100000;
    const fill = Math.min(prefs.liters, prefs.bike?.tank ?? Infinity);
    return { fill, extraLiters, total: (extraLiters + fill) * s.price };
  }

  function stop(s, prefs) {
    const price = cost(s, prefs);
    if (!price || !Number.isFinite(s.route.toPumpMeters) || !Number.isFinite(s.route.meters) ||
        s.route.toPumpMeters < 0 || s.route.toPumpMeters > s.route.meters) return null;
    return {
      s, ...price,
      access: s.entry + s.route.toPumpMeters,
      resume: s.exit - (s.route.meters - s.route.toPumpMeters),
      score: price.total + Math.max(0, s.route.extraSeconds) / 600,
    };
  }

  // A path through stations must cover access to each pump AND rejoining
  // the planned road after each fill. Prefer complete plans, then fewer
  // stops, then total fuel cost with the same time weight as "Conseillé".
  function plan(stations, range, origin, end, prefs) {
    if (end <= range.reach) return { complete: true, stops: [], reach: range.reach };
    const pool = stations.filter((s) => s.at >= origin && s.entry >= origin && compatible(s, range))
      .map((s) => stop(s, prefs)).filter(Boolean).sort((a,b) => a.s.at - b.s.at);
    const better = (a,b) => a.stops.length - b.stops.length || a.score - b.score;
    const paths = [{ stops: [], reach: range.reach, exit: origin, score: 0 }];
    for (const p of pool) {
      const prev = paths.filter((v) => p.access <= v.reach && v.exit <= p.s.entry)
        .sort(better)[0];
      const reach = p.resume + range.full;
      if (!prev || reach <= prev.reach || reach <= p.s.exit) continue;
      paths.push({ stops: [...prev.stops, p], reach, exit: p.s.exit, score: prev.score + p.score });
    }
    const best = paths.sort((a,b) => {
      if (a.reach >= end && b.reach >= end) return better(a,b);
      return b.reach - a.reach || better(a,b);
    })[0];
    // Distances to subsequent pumps include earlier detours.
    let extra = 0;
    for (const item of best.stops) {
      item.distance = item.access - origin + extra;
      extra += item.s.route.meters - (item.s.exit - item.s.entry);
    }
    const first = best.stops[0];
    if (first) {
      const alternative = pool.filter((p) => p !== first && p.access <= range.reach &&
        p.resume + range.full >= Math.min(end, best.stops[1]?.access ?? best.reach) &&
        p.s.exit <= (best.stops[1]?.s.entry ?? end))
        .sort((a,b) => a.s.route.extraSeconds - b.s.route.extraSeconds)[0];
      if (alternative) {
        first.alternative = alternative.s;
        first.saving = alternative.total - first.total;
      }
    }
    return { complete: best.reach >= end, stops: best.stops, reach: best.reach };
  }

  // Tint just the part after the estimated reserve threshold.
  function beyond(track, reach) {
    if (track.length < 2 || reach >= track.at(-1)[2]) return null;
    return { type: 'LineString', coordinates: [
      geo.at(track, reach), ...track.filter(p => p[2] > reach).map(p => p.slice(0,2)),
    ] };
  }
  return { scope, profile, capacity, range, candidates, compatible, shortlist, cost, plan, beyond };
})();
if (typeof module !== 'undefined') module.exports = FuelAssistant;
