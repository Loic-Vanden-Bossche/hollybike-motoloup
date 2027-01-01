'use strict';

let guideMap, frame, routeWindow, lastCamera, lastCameraTime, lastProgress, lastLink, viewport;
let styled = false, streets = false, trackReady = false, ready = false, failed = false;
let streetErrors = 0;
let economy = readMapEconomy(true) ?? false;
let following = true, returning = false, followTimer;
const followDelay = 8000;
const reliefLayers = ['altitude', 'shadows', 'block-shadows'];
const empty = {type: 'FeatureCollection', features: []};
const line = points => points.length ? {type: 'LineString', coordinates: points} : empty;
const priority = {traffic: 0, weather: 0, help: 0, stop: 1, fuel: 1, lead: 2, sweep: 2, rider: 2, station: 3};

function guideStyle(day, reduced, saved, eco = readMapEconomy(true) ?? false) {
  const style = rideStyle(day, []);
  if (saved) savedStyle(style, saved.vector, saved.terrain);
  style.sources.route.lineMetrics = true;
  style.sources.resume = {type: 'geojson', data: empty, tolerance: 0};
  // Keep the planned ride after a temporary return leg. Never connect
  // separate paths with an invented straight segment across the terrain.
  style.layers.splice(style.layers.findIndex(l => l.id === 'routeShade'), 0, {
    id: 'resume', source: 'resume', type: 'line', layout: smooth,
    paint: {'line-color': rideClub?.accent ?? (day ? '#006052' : '#53edcb'), 'line-width': 7, 'line-opacity': .78},
  });
  const paint = id => style.layers.find(l => l.id === id).paint;
  paint('routeShade')['line-width'] = 22;
  paint('outline')['line-width'] = 13;
  paint('path')['line-width'] = 8;
  if (eco) {
    for (const layer of style.layers) {
      if (reliefLayers.includes(layer.id)) {
        layer.layout = {...layer.layout, visibility: 'none'};
      }
    }
  }
  return saved || reduced || eco ? style : rideBuildings(style, day);
}

function updateGuideQuality() {
  const style = guideStyle(frame.day, frame.reduced, frame.saved, economy);
  const index = style.layers.findIndex(layer => layer.id === 'blocks');
  const buildings = style.layers[index];
  if (guideMap.getLayer('blocks').type !== buildings.type) {
    guideMap.removeLayer('blocks');
    guideMap.addLayer(buildings, style.layers[index + 1]?.id);
    if (style.light) guideMap.setLight(style.light);
  }
  for (const layer of style.layers) {
    if (reliefLayers.includes(layer.id)) {
      guideMap.setLayoutProperty(layer.id, 'visibility', layer.layout?.visibility ?? 'visible');
    }
  }
  if (guideMap.__fieldConfig) showField(guideMap, guideMap.__fieldConfig);
  guideMap.setMaxPitch(economy ? 0 : 60);
  guideMap.setPixelRatio(economy ? 1 : Math.min(devicePixelRatio, 1.5));
  document.getElementById('guideEco').setAttribute('aria-pressed', economy);
  updateGuide(true);
}

function scheduleGuideFollow() {
  clearTimeout(followTimer);
  if (!following) {
    followTimer = setTimeout(() => {
      if (guideMap.isMoving()) scheduleGuideFollow();
      else recenterGuide();
    }, followDelay);
  }
}

function exploreGuide(event) {
  if ((!following && !returning) || !event?.originalEvent || !ready || failed) return;
  following = returning = false;
  document.getElementById('guideTools').classList.add('exploring');
  scheduleGuideFollow();
}

function recenterGuide() {
  if (!ready || failed) return;
  clearTimeout(followTimer);
  following = true;
  returning = false;
  guideMap.stop();
  returning = !economy && !frame.reduced && !document.hidden;
  document.getElementById('guideTools').classList.remove('exploring');
  lastCamera = frame;
  guideMap.easeTo({...cameraPosition(frame), duration: returning ? 420 : 0});
  redrawGuide(false);
}

function guideFail() {
  if (failed) return;
  failed = true;
  clearTimeout(followTimer);
  console.info('guide:failed');
}

function guideReady() {
  // Cached street tiles may finish before the worker has parsed the GPX.
  if (styled && streets && trackReady && !ready && !failed) {
    ready = true;
    document.documentElement.classList.toggle('day', frame.day);
    const controls = document.getElementById('guideTools');
    controls.hidden = false;
    document.getElementById('guideFollow').onclick = recenterGuide;
    const eco = document.getElementById('guideEco');
    eco.setAttribute('aria-pressed', economy);
    eco.onclick = () => {
      economy = !economy;
      saveMapEconomy(economy);
      try { updateGuideQuality(); } catch { guideFail(); }
    };
    window.bindDriveRadar?.(guideMap, () => {
      // Refit once when the radar credit changes the clear map area.
      viewport = null;
      if (!failed) updateGuide();
    });
    console.info('guide:ready');
  }
}

// The street tiles extend behind Flutter's controls. Camera padding, markers
// and attribution all refer to the same clear rectangle in CSS pixels.
function measureGuide() {
  const {clientWidth: width, clientHeight: height} = document.getElementById('markers');
  const key = [width, height, ...(frame.insets || [])].join();
  if (viewport?.key === key) return false;
  const [l, t, r, b] = frame.insets || [0, 0, 0, 0];
  // During rotation the old insets may outlive the old dimensions by a frame.
  const sx = Math.min(1, Math.max(0, width - 120) / Math.max(1, l + r));
  const sy = Math.min(1, Math.max(0, height - 90) / Math.max(1, t + b));
  const left = l * sx, right = width - r * sx, top = t * sy;
  const footer = document.querySelector('footer');
  const controls = document.getElementById('guideTools');
  controls.style.top = top + 6 + 'px';
  controls.style.right = r * sx + 8 + 'px';
  footer.style.bottom = b * sy + 'px';
  footer.style.right = r * sx + 8 + 'px';
  footer.style.maxWidth = Math.max(0, right - left - 16) + 'px';
  const bottom = height - b * sy - footer.offsetHeight;
  viewport = {key, width, height, left, top, right, bottom};
  return true;
}

function cameraPosition(f) {
  const {width, height, left, top, right, bottom} = viewport;
  const clear = Math.max(1, bottom - top);
  const meters = 78271.52 * Math.cos(f.center[1] * Math.PI / 180);
  let pixelsPerMeter = clear * .78 / f.range;
  if (f.approach) {
    // Reserve the entire 35 m approach zone plus the blue halo. A fixed
    // allowance for pitch keeps the zoom stable as a parked GPS fix drifts.
    const radius = Math.max(1, Math.min((right - left) / 2, clear * .32) - 16);
    pixelsPerMeter = Math.min(pixelsPerMeter, radius / (35 * 1.2));
  }
  const zoom = Math.log2(meters * pixelsPerMeter);
  return {
    center: f.center, bearing: f.heading, pitch: economy ? 0 : 43,
    zoom: Math.min(17.4, Math.max(10, zoom)),
    padding: {top: top + clear * .36, bottom: height - bottom, left, right: width - right},
  };
}

// Move immediately on a new fix and only brake near the end. Repeated
// ease-ins at GPS cadence can leave a moving rider almost stationary.
function followEase(t) {
  return t < .8 ? t / .9 : 1 - (1 - t) ** 2 / .36;
}

function followGuide(prev, next, reset) {
  const now = performance.now();
  const interval = now - lastCameraTime;
  lastCameraTime = now;
  const target = cameraPosition(next);
  let duration = 0;
  if (!reset && prev?.valid && next.valid && !economy && !next.reduced && !document.hidden &&
      !prev.approach && !next.approach && prev.aligned === next.aligned && prev.link === next.link) {
    // Measure from the displayed pose. A faster fix can interrupt easeTo.
    const {lng, lat} = guideMap.getCenter();
    const bearing = guideMap.getBearing();
    const delta = Math.abs((next.heading - bearing) % 360);
    const turn = Math.min(delta, 360 - delta);
    const east = (next.center[0] - lng) * Math.cos(lat * Math.PI / 180);
    const distance = Math.hypot(east, next.center[1] - lat) * 111195;
    if (distance <= 60 && turn <= 35) {
      duration = Math.min(620, interval);
    } else if (next.aligned && distance <= 30 && turn <= 90) {
      // Never interpolate a chord through a corner. Place the rider on
      // the new road immediately, then turn the map around that point.
      guideMap.jumpTo({center: next.center});
      duration = Math.min(300, interval);
    }
  }
  guideMap.easeTo({...target, duration, easing: followEase});
}

function updateGuide(first = false) {
  if (routeWindow) {
    if (!ready) trackReady = false;
    guideMap.getSource('route').setData(line(routeWindow.route));
    guideMap.getSource('resume').setData(line(routeWindow.resume));
    routeWindow = null;
  }
  // Marker refreshes should leave MapLibre's route style untouched.
  if (first || frame.progress !== lastProgress || frame.link !== lastLink) {
    const route = rideClub?.accent ?? (frame.day ? '#006052' : '#53edcb');
    const copper = rideClub?.action ?? (frame.day ? '#ad390a' : '#ffa361');
    guideMap.setPaintProperty('path', 'line-gradient', [
      'step', ['line-progress'], rideClub?.past ?? (frame.day ? '#799392' : '#607483'),
      frame.progress, frame.link ? copper : route,
    ]);
    lastProgress = frame.progress;
    lastLink = frame.link;
  }

  const layoutChanged = measureGuide();
  const prev = lastCamera;
  const [x, y] = frame.center;
  // A pin refresh must not restart a camera animation. A change of alignment
  // must cancel it even when the new fix happens to have the same coordinates.
  const cameraChanged = first || layoutChanged || !prev || prev.valid !== frame.valid || prev.range !== frame.range ||
      prev.aligned !== frame.aligned || prev.link !== frame.link ||
      Boolean(prev.approach) !== Boolean(frame.approach) ||
      frame.reduced && !prev.reduced ||
      prev.heading !== frame.heading || x !== prev.center[0] || y !== prev.center[1];
  if (following && !returning && cameraChanged) {
    followGuide(prev, frame, first || layoutChanged);
    lastCamera = frame;
  }
  drawGuide();
}

// Animation and rotation callbacks run after guideUpdate has returned. A
// failed canvas must never leave the old position frozen over moving streets.
function redrawGuide(resize) {
  if (!styled || failed) return;
  try {
    if (resize) updateGuide(true);
    else drawGuide();
  } catch { guideFail(); }
}

function guideUpdate(data) {
  if (failed) return false;
  try {
    // A renderer restart invalidates the track window cached in this document.
    if (!guideMap && !data.route?.length) throw new Error('Missing track');
    // A downloaded document must never create a live basemap or vice versa.
    if (!!data.saved !== (typeof savedStyle === 'function')) throw new Error('Unexpected map source');
    if (data.route) routeWindow = data;
    data.pins.sort((a, b) => priority[a[1]] - priority[b[1]]);
    frame = data;
    if (guideMap) {
      if (styled) updateGuide();
      return true;
    }
    setRideClub(data.club, document.documentElement, frame.day);
    measureGuide();
    const container = document.getElementById('map');
    guideMap = new maplibregl.Map({
      container, style: guideStyle(frame.day, frame.reduced, frame.saved, economy),
      ...cameraPosition(frame),
      attributionControl: false, renderWorldCopies: false, maxPitch: economy ? 0 : 60,
      pixelRatio: economy ? 1 : Math.min(devicePixelRatio, 1.5), fadeDuration: 0,
    });
    guideMap.on('style.load', () => {
      if (failed) return;
      try {
        guideMap.addImage('ripples', ripples(), {pixelRatio: 2});
        guideMap.addImage('clearance', new ImageData(16, 16));
        styled = true;
        updateGuide(true);
        guideReady();
      } catch { guideFail(); }
    });
    guideMap.on('sourcedata', e => {
      if (e.sourceId === 'land' && e.tile?.state === 'loaded' && (!frame.saved || hasLand)) {
        streetErrors = 0;
        streets = true;
        guideReady();
      } else if (e.sourceId === 'route' && (e.sourceDataType === 'content' || e.isSourceLoaded)) {
        trackReady = true;
        guideReady();
      }
    });
    guideMap.on('movestart', exploreGuide);
    guideMap.on('move', event => {
      exploreGuide(event);
      redrawGuide(false);
    });
    guideMap.on('moveend', () => {
      if (returning) {
        returning = false;
        redrawGuide(true);
      } else if (!following) scheduleGuideFollow();
    });
    guideMap.on('resize', () => redrawGuide(true));
    guideMap.on('webglcontextlost', guideFail);
    guideMap.on('error', e => {
      // One unavailable peripheral tile should not take down a healthy map.
      // Fail immediately for a broken source or an unreadable route.
      if (e.sourceId === 'land' && e.tile && (!following || ++streetErrors < 3)) return;
      if (e.sourceId === 'land' || e.sourceId === 'route' || e.sourceId === 'resume') guideFail();
    });
    if (!frame.saved) window.addEventListener('offline', guideFail);
    return true;
  } catch {
    guideFail();
    return false;
  }
}

// Project a short step in the same direction. Distant riders behind a
// pitched camera can otherwise project past infinity, in front of us.
function guideEdge(location, me, right, bottom, left = 0, top = 0) {
  const {lng, lat} = guideMap.getCenter();
  const east = (location[0] - lng + 540) % 360 - 180;
  const north = location[1] - lat;
  const scale = Math.max(Math.abs(east), Math.abs(north)) * 5000;
  if (!scale) return null;
  const p = guideMap.project([lng + east / scale, lat + north / scale]);
  const angle = Math.atan2(p.y - me.y, p.x - me.x);
  const dx = Math.cos(angle), dy = Math.sin(angle);
  const reach = Math.min(
    (dx < 0 ? me.x - left - 24 : right - me.x - 24) / Math.abs(dx),
    (dy < 0 ? me.y - top - 24 : bottom - me.y - 24) / Math.abs(dy),
  );
  if (reach <= 0) return null;
  const y = me.y + reach * dy;
  // On very short screens slide a rear label along the lower edge so the
  // pointer remains clear of the rider arrow. Its direction never changes.
  const slide = reach < 48;
  const x = me.x + (slide ? (dx < -.01 ? -48 : 48) : reach * dx);
  return {x, y, dx, dy, slide};
}

// Screen-upright instructions match the turn banner as the terrain rotates.
// The roundabout describes circulation without assuming an exit number.
const turnPaths = {
  straight: 'M0 10V-10M-6 -4L0 -10L6 -4',
  left: 'M7 9V-3H-9M-3 -9L-9 -3L-3 3',
  right: 'M-7 9V-3H9M3 -9L9 -3L3 3',
  bearLeft: 'M6 9V3L-6 -9M2 -9H-6V-1',
  bearRight: 'M-6 9V3L6 -9M-2 -9H6V-1',
  sharpLeft: 'M7 9V-9L-8 6M0 6H-8V-2',
  sharpRight: 'M-7 9V-9L8 6M0 6H8V-2',
  turnBack: 'M7 10V-2A7 7 0 0 0 -7 -2V8M-12 3L-7 8L-2 3',
  circle: 'M0 10V7A8 8 0 1 0 -7 3M-10 -2L-7 4L-1 1',
  finish: 'M-7 10V-9C-1 -13 3 -5 9 -9V1C4 5 -1 -3 -7 1',
  merge: 'M-8 9L0 1L8 9M0 1V-10M-5 -5L0 -10L5 -5',
};
const turnIcons = new Map();

// Only the bundled document sees markers. Initials use system fonts and do
// not enter the basemap's glyph requests or tile sources.
function drawGuide() {
  if (failed || !styled) return;
  const canvas = document.getElementById('markers');
  const {width: w, height: h, left, top, right, bottom} = viewport;
  const scale = economy ? 1 : Math.min(2, devicePixelRatio);
  if (canvas.width !== Math.round(w * scale) || canvas.height !== Math.round(h * scale)) {
    canvas.width = Math.round(w * scale);
    canvas.height = Math.round(h * scale);
  }
  const ctx = canvas.getContext('2d');
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.clearRect(0, 0, w, h);
  if (!frame.valid) return;
  ctx.lineJoin = ctx.lineCap = 'round';
  const ink = rideClub?.actionInk ?? '#09202a', white = rideClub?.ink ?? '#faffff';
  const copper = rideClub?.action ?? '#ffa361', mint = rideClub?.accent ?? '#60f2d2';
  const freeCamera = !following || returning;
  const me = guideMap.project(freeCamera ? frame.center : guideMap.getCenter());
  // Before joining, the camera follows the start. Keep the actual GPS fix
  // at its own coordinates, even if it is close to the edge of the viewport.
  const gps = frame.approach ? guideMap.project(frame.approach) : null;
  const dot = (x, y, radius, color) => {
    ctx.beginPath();
    ctx.fillStyle = color;
    ctx.arc(x, y, radius, 0, Math.PI * 2);
    ctx.fill();
  };
  const chevron = (x, y, dx, dy, color) => {
    ctx.beginPath();
    ctx.moveTo(x + dx * 14 - dy * 6, y + dy * 14 + dx * 6);
    ctx.lineTo(x + dx * 20, y + dy * 20);
    ctx.lineTo(x + dx * 14 + dy * 6, y + dy * 14 - dx * 6);
    ctx.strokeStyle = ink;
    ctx.lineWidth = 6;
    ctx.stroke();
    ctx.strokeStyle = color;
    ctx.lineWidth = 3;
    ctx.stroke();
  };
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';

  const inside = (x, y, pad = 0) => x >= left + pad && x <= right - pad &&
    y >= top + pad && y <= bottom - pad;
  // Keep the precise route point. Only displace a badge if a control, the
  // arrow or the manoeuvre would cover it. A leader identifies its anchor.
  const taken = gps ? [gps] : [], outside = [];
  function place(point, turn) {
    const x = Math.max(left + 22, Math.min(point.x, right - 22));
    const y = Math.max(top + 22, Math.min(point.y, bottom - 22));
    const collision = at => Math.hypot(me.x - at, me.y - y) < 46 ? me :
      gps && Math.hypot(gps.x - at, gps.y - y) < 38 ? gps :
      turn && Math.hypot(turn.x - at, turn.y - y) < 38 ? turn : null;
    const other = collision(x);
    if (!other) return {x, y};
    const shift = x < other.x ? -48 : 48;
    for (const next of [other.x + shift, other.x - shift]) {
      if (inside(next, y, 22) && !collision(next) &&
          !taken.some(p => Math.hypot(p.x - next, p.y - y) < 32)) return {x: next, y};
    }
    return null;
  }
  function leader(point, x, y, color) {
    if (point.x === x && point.y === y) return;
    ctx.beginPath();
    ctx.moveTo(point.x, point.y);
    ctx.lineTo(x, y);
    ctx.strokeStyle = ink;
    ctx.lineWidth = 3;
    ctx.stroke();
    dot(point.x, point.y, 4, color);
  }
  const junction = !gps && frame.turn ? guideMap.project(frame.turn) : null;
  const turn = junction && inside(junction.x, junction.y) ? place(junction) : null;
  let caption;
  for (const [location, kind, label] of frame.pins) {
    const point = guideMap.project(location);
    if (!inside(point.x, point.y)) {
      if (['help', 'rider', 'lead', 'sweep'].includes(kind)) outside.push({location, kind, initials: label});
      continue;
    }
    const badge = place(point, turn);
    if (!badge) continue;
    const {x, y} = badge;
    const alert = kind === 'traffic' || kind === 'weather' || kind === 'help';
    if (taken.some(p => Math.hypot(p.x - x, p.y - y) < 32)) continue;
    taken.push(badge);
    if (!caption && (kind === 'traffic' || kind === 'weather') && label && label !== '!') {
      caption = {anchor: badge, label};
    }
    const crew = kind === 'lead' || kind === 'sweep';
    const bg = alert ? rideClub?.alert ?? '#bc3049' : crew || kind === 'stop' || kind === 'fuel' ? copper : mint;
    leader(point, x, y, bg);
    dot(x, y, 16, ink);
    dot(x, y, 14, white);
    dot(x, y, 12.5, bg);
    ctx.fillStyle = alert ? rideClub?.alertInk ?? white : ink;
    ctx.font = 'bold 12px sans-serif';
    if (kind === 'weather') {
      ctx.fill(new Path2D(`M${x+4} ${y-10}l-11 12h6l-3 8 11-13h-6z`));
    } else if (kind === 'fuel' || kind === 'station') {
      ctx.fillRect(x - 7, y + 6, 12, 2);
      ctx.fillRect(x - 6, y - 7, 9, 14);
      ctx.fillStyle = bg;
      ctx.fillRect(x - 4, y - 5, 5, 4);
      ctx.beginPath();
      ctx.moveTo(x + 2, y + 1);
      ctx.lineTo(x + 6, y + 5);
      ctx.lineTo(x + 7, y + 4);
      ctx.lineTo(x + 7, y - 3);
      ctx.lineTo(x + 5, y - 5);
      ctx.strokeStyle = ink;
      ctx.lineWidth = 2;
      ctx.stroke();
    } else if (kind === 'stop') {
      ctx.fillRect(x - 5, y - 6, 3.5, 12);
      ctx.fillRect(x + 1.5, y - 6, 3.5, 12);
    } else if (kind === 'help') {
      ctx.fillRect(x - 7, y - 2, 14, 4);
      ctx.fillRect(x - 2, y - 7, 4, 14);
    } else {
      if (kind === 'traffic') ctx.font = 'bold 20px sans-serif';
      ctx.fillText(kind === 'traffic' ? '!' : label, x, y + 1, 21);
      if (crew) chevron(x, y, 0, kind === 'lead' ? -1 : 1, copper);
    }
  }
  if (turn) {
    const {x, y} = turn;
    taken.push(turn);
    leader(junction, x, y, copper);
    dot(x, y, 20, ink);
    dot(x, y, 18, white);
    dot(x, y, 16, copper);
    const path = turnPaths[frame.direction];
    if (path) {
      if (!turnIcons.has(path)) turnIcons.set(path, new Path2D(path));
      ctx.save();
      ctx.translate(x, y);
      ctx.lineWidth = 3.5;
      ctx.strokeStyle = ink;
      ctx.stroke(turnIcons.get(path));
      ctx.restore();
    }
  }
  // Help first, then nearest riders in the order supplied by Flutter.
  let visible = 0;
  for (const {location, kind, initials} of inside(me.x, me.y) ? outside : []) {
    const edge = guideEdge(location, me, right, bottom, left, top);
    if (!edge) continue;
    const overlaps = p => Math.hypot(p.x - edge.x, p.y - edge.y) < 44;
    if (edge.slide && taken.some(overlaps)) edge.x = 2 * me.x - edge.x;
    if (!inside(edge.x, edge.y, 22) || taken.some(overlaps)) continue;
    const {x, y, dx, dy} = edge;
    taken.push(edge);
    const color = kind === 'help' ? rideClub?.alert ?? '#ff778b' : mint;
    dot(x, y, 14, color);
    dot(x, y, 12, ink);
    ctx.fillStyle = white;
    ctx.font = 'bold 11px sans-serif';
    ctx.fillText(initials, x, y + 1, 21);
    chevron(x, y, dx, dy, color);
    if (++visible === 2) break;
  }
  // Text is secondary to positions, off-screen bearings and the turn.
  if (caption) {
    const {anchor: badgeAnchor, label} = caption;
    const {x, y} = badgeAnchor;
    ctx.font = 'bold 12px sans-serif';
    const width = Math.ceil(ctx.measureText(label).width) + 20;
    for (const start of [x + 20, x - 20 - width]) {
      if (!inside(start, y, 1) || !inside(start + width, y, 1)) continue;
      const overlaps = (p, pad) => Math.abs(p.y - y) < 13 + pad &&
        p.x > start - pad && p.x < start + width + pad;
      if (overlaps(me, 32) || taken.some(p => p !== badgeAnchor && overlaps(p, 22))) continue;
      ctx.beginPath();
      ctx.moveTo(start + 13, y);
      ctx.lineTo(start + width - 13, y);
      ctx.lineWidth = 28;
      ctx.strokeStyle = ink + '55';
      ctx.stroke();
      ctx.lineWidth = 26;
      ctx.strokeStyle = rideClub?.surface ?? (frame.day ? white : ink);
      ctx.stroke();
      ctx.fillStyle = rideClub?.ink ?? (frame.day ? ink : white);
      ctx.fillText(label, start + width / 2, y + 1);
      break;
    }
  }
  if (gps) {
    if (inside(me.x, me.y)) {
      const rim = rideClub?.accentInk ?? white;
      dot(me.x, me.y, 11, rim);
      dot(me.x, me.y, 9, rideClub?.accent ?? '#006052');
      dot(me.x, me.y, 3, rim);
    }
    if (inside(gps.x, gps.y)) {
      const fix = rideClub?.action ?? '#1673e6';
      dot(gps.x, gps.y, 16, fix + '40');
      dot(gps.x, gps.y, 9, rideClub?.actionInk ?? white);
      dot(gps.x, gps.y, 7, fix);
    }
    return;
  }
  if (!inside(me.x, me.y)) return;
  // The arrow keeps the current road heading while the camera catches up.
  const angle = (frame.heading - guideMap.getBearing()) * Math.PI / 180;
  const cos = Math.cos(angle), sin = Math.sin(angle);
  const point = (x, y) => [me.x + x * cos - y * sin, me.y + x * sin + y * cos];
  dot(me.x, me.y, 30, (rideClub?.action ?? '#ff9d50') + '40');
  ctx.beginPath();
  ctx.moveTo(...point(0, -20));
  ctx.lineTo(...point(15, 15));
  ctx.lineTo(...point(0, 9));
  ctx.lineTo(...point(-15, 15));
  ctx.closePath();
  ctx.lineWidth = 9;
  ctx.strokeStyle = white;
  ctx.stroke();
  ctx.lineWidth = 4;
  ctx.strokeStyle = ink;
  ctx.stroke();
  ctx.fillStyle = copper;
  ctx.fill();
}
