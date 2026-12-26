// All times are Unix seconds. Local civil time is used only for display.
const WeatherPlan = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const hour = 3600;
  const finite = value => Number.isFinite(value) ? value : null;

  function forecast(hours, time) {
    const times = hours.time || [];
    const upper = times.indexOf((Math.floor(time / hour) + 1) * hour);
    const lower = times.indexOf(Math.floor(time / hour) * hour);
    function between(series) {
      const a = finite(series?.[lower]), b = finite(series?.[upper]);
      if (time === times[lower]) return a == null ? null : Math.round(a);
      if (a == null || b == null) return null;
      return Math.round(a + (b - a) * (time - times[lower]) / hour);
    }
    // Open-Meteo precipitation fields cover the hour ending at the timestamp.
    const risk = finite(hours.precipitation_probability?.[upper]);
    const gust = finite(hours.wind_gusts_10m?.[upper]);
    return {
      daylight: hours.is_day?.[lower] !== 0,
      temp: between(hours.temperature_2m),
      gust: gust != null && gust >= 0 ? Math.round(gust) : null,
      wind: between(hours.wind_speed_10m),
      risk: risk != null && risk >= 0 && risk <= 100 ? risk : null,
      mm: finite(hours.precipitation?.[upper]),
      code: finite(hours.weather_code?.[lower]),
    };
  }

  // Each checkpoint represents its half of both adjacent travel intervals.
  // Integrate over hourly boundaries. Missing cells make departures incomparable.
  function exposure(stops, start, duration) {
    let sum = 0;
    for (let i = 0; i < stops.length; i++) {
      const stop = stops[i];
      let time = start + (i ? (stops[i-1].seconds + (stops[i-1].pause || 0)*60 + stop.seconds) / 2 : 0);
      const end = start + (i + 1 < stops.length ? (stops[i+1].seconds + stop.seconds + (stop.pause || 0)*60) / 2 : duration);
      while (time < end) {
        const boundary = Math.min(end, (Math.floor(time / hour) + 1) * hour);
        const risk = forecast(stop.hours, (time + boundary) / 2).risk;
        if (risk === null) return null;
        sum += risk * (boundary - time);
        time = boundary;
      }
    }
    return Math.round(sum / duration);
  }

  function departures(data, now) {
    const options = [];
    for (let offset = -7200; offset <= 7200; offset += 1800) {
      const start = data.start + offset;
      if (offset && (data.start <= now || start < now)) continue;
      const risk = exposure(data.stops, start, data.duration);
      options.push({ start, offset, risk });
    }
    const original = options.find(o => !o.offset);
    const best = original.risk == null ? null :
      options.filter(o => o.risk != null && o.risk <= original.risk - 5)
        .sort((a,b) => a.risk - b.risk || Math.abs(a.offset) - Math.abs(b.offset))[0];
    return { original, best, options };
  }

  function frame(data, seconds, selected) {
    const rows = data.stops;
    if (selected != null && rows[selected]?.seconds === seconds) {
      return { index: selected, point: rows[selected].point, meters: rows[selected].meters };
    }
    let i = 0;
    while (i + 1 < rows.length && rows[i+1].seconds <= seconds) i++;
    const a = rows[i], b = rows[i+1];
    if (!b || b.stage !== a.stage) return { index: i, point: a.point, meters: a.meters };
    const departure = a.seconds + (a.pause || 0) * 60;
    if (seconds <= departure) return { index: i, point: a.point, meters: a.meters };
    const f = Math.max(0, (seconds - departure) / (b.seconds - departure));
    return {
      index: f < .5 ? i : i + 1,
      point: geo.at(data.lines[a.stage], a.at + f * (b.at - a.at)),
      meters: a.meters + f * (b.meters - a.meters),
    };
  }

  function condition(code, daylight = true) {
    if (code == null) return ['unknown', 'Prévision indisponible'];
    if (code === 0) return daylight ? ['sun', 'Ciel dégagé'] : ['moon', 'Nuit claire'];
    if (code === 1 || code === 2) return [daylight ? 'part' : 'cloud', 'Éclaircies'];
    if (code === 3) return ['cloud', 'Ciel couvert'];
    if (code === 45 || code === 48) return ['fog', 'Brouillard'];
    if (code >= 95) return ['storm', 'Orages'];
    if ([56,57,66,67].includes(code)) return ['snow', 'Pluie verglaçante'];
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return ['snow', 'Neige'];
    if (code >= 80) return ['rain', 'Averses'];
    if (code >= 61) return ['rain', code >= 65 ? 'Pluie forte' : 'Pluie'];
    if (code >= 51) return ['rain', 'Bruine'];
    return ['unknown', 'Prévision indisponible'];
  }
  return { forecast, exposure, departures, frame, condition };
})();
if (typeof module !== 'undefined') module.exports = WeatherPlan;
