// Inputs are metres, metres per second and Unix milliseconds. The planned
// line is a reference only. The rider's marker always uses the actual fix.
const LiveMetrics = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const coordinates = (point) => Array.isArray(point) &&
    Number.isFinite(point[0]) && Number.isFinite(point[1]) &&
    Math.abs(point[0]) <= 180 && Math.abs(point[1]) <= 85;
  const fresh = (p, now, maxAge) => p && coordinates(p.point) &&
    Number.isFinite(p.time) && now - p.time <= maxAge && p.time <= now + 3000;

  function bearing(a, b) {
    return Math.atan2((b[0] - a[0]) * Math.cos(a[1] * Math.PI / 180), b[1] - a[1]) * 180 / Math.PI;
  }

  class Session {
    constructor(points, free = false, cycling = false) {
      this.cycling = cycling;
      this.free = free;
      this.track = points;
      this.total = free ? null : points.at(-1)[2];
      this.meters = null;
      this.speed = null;
      this.average = null;
      this.moving = cycling;
      this.heading = 0;
      this.hasHeading = false;
      this.fix = null;
      this.off = false;
      this.recorded = { meters: 0, seconds: 0, ascent: 0 };
      this.trail = [];
      this.tail = [];
    }

    // The local journal owns the totals and the current continuous section.
    // Replace the temporary tail when its points have been written.
    record(data) {
      if (!this.free || !data) return false;
      const { meters, seconds, ascent, trail } = data;
      if ([meters, seconds, ascent].every(n => Number.isSafeInteger(n) && n >= 0)) {
        this.recorded = { meters, seconds, ascent };
      }
      if (!Array.isArray(trail)) return false;
      const next = [];
      for (let i = Math.max(0, trail.length - 256); i < trail.length; i++) {
        const point = trail[i];
        if (coordinates(point)) next.push([point[0], point[1]]);
        else next.length = 0; // Never draw a line across a gap in the journal.
      }
      if (!this.tail.length && next.length === this.trail.length &&
          next.every(([x, y], i) => x === this.trail[i][0] && y === this.trail[i][1])) return false;
      this.tail = [];
      this.trail = next;
      return true;
    }

    accept(p, now) {
      if (!fresh(p, now, 12000) || !Number.isFinite(p.accuracy) || p.accuracy < 0 ||
          p.accuracy > 65 || (this.fix && p.time <= this.fix.time)) return false;
      const last = this.fix;
      const dt = last ? (p.time - last.time) / 1000 : Infinity;
      const delta = last ? geo.distance(last.point, p.point) : 0;
      if (dt < 15 && delta > dt * 110 + last.accuracy + p.accuracy) return false;
      const speed = Number.isFinite(p.speed) && p.speed >= 0 && p.speed <= 110 ? p.speed : null;
      this.speed = speed == null ? null : speed < 0.7 ? 0 : speed;
      const displaced = dt < 12 && delta > Math.max(6, p.accuracy + last.accuracy);
      if (this.speed >= 1.5 || displaced || (this.cycling && (speed === null || speed > 0.4 || p.accuracy === 0 || p.accuracy > 25))) {
        this.moving = true;
        this.stoppedAt = null;
      } else if (this.speed != null && this.speed < 1) {
        if (dt > 6) this.stoppedAt = null;
        this.stoppedAt ??= p.time;
        if (p.time - this.stoppedAt >= 3000) this.moving = false;
      } else this.stoppedAt = null;
      if (!this.free) {
        this.project(p, dt, delta);
      } else if (dt > 6) {
        this.tail = [];
        this.hasHeading = false;
        this.heading = 0;
      } else if (this.moving && delta > .5 && this.tail.length < 6) {
        // The journal samples every five seconds. Draw measured fixes in
        // between only if they continue the last sample (rounded to 1e-5°).
        const end = this.tail.at(-1) ?? this.trail.at(-1);
        if (end && geo.distance(end, last.point) < 2) this.tail.push(p.point);
      }
      if (this.speed >= 2 && Number.isFinite(p.heading) && p.heading >= 0 && p.heading < 360) {
        this.heading = p.heading;
        this.hasHeading = true;
      } else if (displaced) {
        this.heading = bearing(last.point, p.point);
        this.hasHeading = true;
      } else if (!last && !this.free && !this.off) {
        this.heading = bearing(geo.at(this.track, this.meters), geo.at(this.track, this.meters + 40));
      }
      this.fix = p;
      return true;
    }

    project(p, dt, delta) {
      const projection = geo.locate(this.track, p.point, this.meters);
      this.off = !projection || projection.d > Math.max(70, 2 * p.accuracy);
      if (!this.off) {
        // Avoid latching onto the return leg at a crossing, including loop starts.
        if (!this.relocating && this.meters != null && dt < 15 &&
            Math.abs(projection.meters - this.meters) > Math.max(200, 3 * delta + 60)) {
          this.off = true;
          this.relocating = true;
        } else {
          this.relocating = false;
          this.meters = projection.meters;
          if (this.speed >= 2) {
            // Moving average with a 90 second time constant. Stops delay the
            // arrival clock but don't make the remaining time infinite.
            const weight = 1 - Math.exp(-dt / 90);
            this.average = this.average == null ? this.speed : this.average + weight * (this.speed - this.average);
          }
        }
      }
    }

    read(now) {
      const valid = !!fresh(this.fix, now, 12000);
      const onTrack = valid && !this.off && this.meters != null;
      const remaining = onTrack ? Math.max(0, this.total - this.meters) : null;
      return {
        valid, onTrack, remaining,
        speed: valid && this.speed != null ? Math.round(this.speed * 3.6) : null,
        eta: onTrack && this.average != null ? now + 1000 * remaining / this.average : null,
        arrived: onTrack && remaining < 35,
      };
    }
  }

  // The next station is the next passage
  // on the GPX, not the closest pump as the crow flies. Cache until passed.
  function nextFuel(stations, prefs, session, now) {
    if (session.free) return null;
    let best;
    const at = session.meters;
    for (const station of stations) {
      const rate = station.fuels?.[prefs.fuel];
      if (!rate || (prefs.card && !station.card) || (prefs.avoid && station.highway) ||
          (prefs.recent && now - rate.updated > 604800000)) continue;
      const result = geo.candidate(station, session.fix.point, session.track, at, true, !!prefs.avoid);
      if (!result || (best && result.ahead >= best.at - at)) continue;
      best = { station, rate, at: at + result.ahead, offset: geo.distance(station.point, result.trip.via) };
    }
    return best;
  }

  function crew(positions, self, now) {
    return positions.filter((p) => p.id !== self && fresh(p, now, 60000));
  }
  return { Session, nextFuel, crew };
})();
if (typeof module !== 'undefined') module.exports = LiveMetrics;
