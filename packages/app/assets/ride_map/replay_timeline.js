// Coordinates are [longitude, latitude, metres] on the route and
// [longitude, latitude, UTC milliseconds] on another rider's recording.
const ReplayTimeline = (() => {
  function segment(series, value) {
    if (!series.length || value < series[0][2] || value > series.at(-1)[2]) return null;
    let lo = 0, hi = series.length - 1;
    while (lo + 1 < hi) {
      const mid = (lo + hi) >> 1;
      if (series[mid][2] <= value) lo = mid;
      else hi = mid;
    }
    const a = series[lo], b = series[hi];
    return [a, b, (value - a[2]) / (b[2] - a[2] || 1)];
  }

  function position(path, stamp) {
    if (stamp == null) return null;
    const pair = segment(path, stamp);
    if (!pair) return null;
    const [a, b, t] = pair;
    if (b[2] - a[2] > 120000 && t > 0 && t < 1) return null;
    return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
  }

  // A planned route has no clock. Match a timestamped recording in order,
  // accepting only close fixes. Never stretch a ride to fit another one.
  function match(route, path) {
    const clock = [];
    let cursor = 0;
    const length = route.at(-1)[2];
    for (let i = 0; i <= 120; i++) {
      const distance = length * (i / 120);
      const [a, b, t] = segment(route, distance);
      const x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t;
      const scale = 111320 * Math.cos((y * Math.PI) / 180);
      let nearest = 250 ** 2, best = -1;
      for (let j = cursor; j < path.length; j++) {
        const d2 = ((path[j][0] - x) * scale) ** 2 + ((path[j][1] - y) * 111320) ** 2;
        if (d2 < nearest) {
          nearest = d2;
          best = j;
        }
      }
      if (best >= 0) {
        clock.push([path[best][2], 0, distance]);
        cursor = best;
      }
    }
    return clock.length >= 12 && clock.at(-1)[0] > clock[0][0] ? clock : [];
  }

  function timestamp(clock, distance, total) {
    const pair = segment(clock, distance);
    if (!pair) return null;
    const [a, b, t] = pair;
    if (t > 0 && t < 1 && (b[0] - a[0] > 120000 || b[2] - a[2] > total * 0.06)) return null;
    return a[0] + (b[0] - a[0]) * t;
  }

  // Place the badge near its GPS dot without covering the photo or the lead.
  // Prefer the previous angle to avoid flicker when riders are close together.
  function badgeAngle(point, previous, occupied, photo, bounds) {
    for (let i = 0; i < 8; i++) {
      const angle = previous + (i % 2 ? -1 : 1) * Math.ceil(i / 2) * Math.PI / 4;
      const x = point.x + 49 * Math.cos(angle), y = point.y + 49 * Math.sin(angle);
      if (x < 17 || x > bounds.right - 17 || y < bounds.top + 17 || y > bounds.bottom - 17) continue;
      if (photo && x > photo.left - 20 && x < photo.right + 20 && y > photo.top - 20 && y < photo.bottom + 20) continue;
      if (occupied.some((p) => (p.x - x) ** 2 + (p.y - y) ** 2 < 36 ** 2)) continue;
      occupied.push({ x, y });
      return angle;
    }
    return null;
  }

  function scenes(album, preferredKey) {
    const result = [];
    for (const [index, photo] of album.entries()) {
      if (photo.stop == null) continue;
      const last = result.at(-1);
      if (last && photo.stop - last.stop < 0.065) last.count++;
      else result.push({ stop: photo.stop, index, count: 1 });
    }
    // Selecting a photo from the album should show that exact shot even
    // when an earlier photo normally represents the same cluster.
    if (preferredKey != null) {
      const index = album.findIndex(p => p.key === preferredKey && p.stop != null);
      const group = result.find(s => index >= s.index && index < s.index + s.count);
      if (group) {
        group.index = index;
        group.stop = album[index].stop;
      }
    }
    return result;
  }

  return { match, timestamp, position, scenes, badgeAngle };
})();
if (typeof module !== 'undefined') module.exports = ReplayTimeline;
