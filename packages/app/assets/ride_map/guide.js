'use strict';

let guideMap, frame, routeWindow, lastCamera, lastProgress, lastLink;
let styled = false, streets = false, ready = false, failed = false;
const empty = {type: 'FeatureCollection', features: []};
const line = points => points.length ? {type: 'LineString', coordinates: points} : empty;
const priority = {traffic: 0, weather: 0, help: 0, stop: 1, lead: 2, sweep: 2, rider: 2};

function guideStyle(day) {
  const style = rideStyle(day, []);
  style.sources.route.lineMetrics = true;
  style.sources.resume = {type: 'geojson', data: empty, tolerance: 0};
  // Keep the planned ride after a temporary return leg. Never connect
  // separate paths with an invented straight segment across the terrain.
  style.layers.splice(style.layers.findIndex(l => l.id === 'routeShade'), 0, {
    id: 'resume', source: 'resume', type: 'line', layout: smooth,
    paint: {'line-color': day ? '#006052' : '#53edcb', 'line-width': 7, 'line-opacity': .78},
  });
  const paint = id => style.layers.find(l => l.id === id).paint;
  paint('routeShade')['line-width'] = 22;
  paint('outline')['line-width'] = 13;
  paint('path')['line-width'] = 8;
  return style;
}

function guideFail() {
  if (failed) return;
  failed = true;
  console.info('guide:failed');
}

function guideReady() {
  if (styled && streets && !ready && !failed) {
    ready = true;
    console.info('guide:ready');
  }
}

function cameraPosition(f, height) {
  const meters = 78271.52 * Math.cos(f.center[1] * Math.PI / 180);
  const zoom = Math.log2(meters * height * .78 / f.range);
  return {
    center: f.center, bearing: f.heading, pitch: 43,
    zoom: Math.min(17.4, Math.max(10, zoom)),
    padding: {top: height * .32, bottom: 0, left: 0, right: 0},
  };
}

function updateGuide(first = false) {
  if (routeWindow) {
    guideMap.getSource('route').setData(line(routeWindow.route));
    guideMap.getSource('resume').setData(line(routeWindow.resume));
    routeWindow = null;
  }
  // Marker refreshes should leave MapLibre's route style untouched.
  if (first || frame.progress !== lastProgress || frame.link !== lastLink) {
    const route = frame.day ? '#006052' : '#53edcb';
    const copper = frame.day ? '#ad390a' : '#ffa361';
    guideMap.setPaintProperty('path', 'line-gradient', [
      'step', ['line-progress'], frame.day ? '#799392' : '#607483',
      frame.progress, frame.link ? copper : route,
    ]);
    lastProgress = frame.progress;
    lastLink = frame.link;
  }

  const prev = lastCamera;
  const [x, y] = frame.center;
  // A pin refresh must not restart an in-progress camera animation.
  if (first || !prev || prev.valid !== frame.valid || prev.range !== frame.range ||
      prev.heading !== frame.heading || x !== prev.center[0] || y !== prev.center[1]) {
    const ease = !first && !frame.reduced && frame.valid && prev?.valid &&
      Math.abs(prev.center[0] - x) + Math.abs(prev.center[1] - y) < .004;
    guideMap.easeTo({
      ...cameraPosition(frame, guideMap.getCanvas().clientHeight),
      duration: ease ? 620 : 0,
    });
    lastCamera = frame;
  }
  drawGuide();
}

function guideUpdate(data) {
  if (failed) return false;
  try {
    if (data.route) routeWindow = data;
    data.pins.sort((a, b) => priority[a[1]] - priority[b[1]]);
    frame = data;
    if (guideMap) {
      if (styled) updateGuide();
      return true;
    }
    const container = document.getElementById('map');
    guideMap = new maplibregl.Map({
      container, style: guideStyle(frame.day),
      ...cameraPosition(frame, container.clientHeight),
      interactive: false, attributionControl: false, renderWorldCopies: false,
      pixelRatio: Math.min(devicePixelRatio, 1.5), fadeDuration: 0,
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
      if (e.sourceId === 'land' && e.tile?.state === 'loaded') {
        streets = true;
        guideReady();
      }
    });
    guideMap.on('move', drawGuide);
    guideMap.on('resize', () => { if (styled && !failed) updateGuide(true); });
    guideMap.on('webglcontextlost', guideFail);
    guideMap.on('error', e => {
      if (e.sourceId === 'land' || e.sourceId === 'route') guideFail();
    });
    window.addEventListener('offline', guideFail);
    return true;
  } catch {
    guideFail();
    return false;
  }
}

// Project a short step in the same direction. Distant riders behind a
// pitched camera can otherwise project past infinity, in front of us.
function guideEdge(location, me, w, bottom) {
  const {lng, lat} = guideMap.getCenter();
  const east = (location[0] - lng + 540) % 360 - 180;
  const north = location[1] - lat;
  const scale = Math.max(Math.abs(east), Math.abs(north)) * 5000;
  if (!scale) return null;
  const p = guideMap.project([lng + east / scale, lat + north / scale]);
  const angle = Math.atan2(p.y - me.y, p.x - me.x);
  const dx = Math.cos(angle), dy = Math.sin(angle);
  const reach = Math.min(
    (dx < 0 ? me.x - 24 : w - me.x - 24) / Math.abs(dx),
    (dy < 0 ? me.y - 24 : bottom - me.y - 24) / Math.abs(dy),
  );
  if (reach <= 0) return null;
  const y = me.y + reach * dy;
  // On very short screens slide a rear label along the lower edge so the
  // pointer remains clear of the rider arrow. Its direction never changes.
  const slide = reach < 48;
  const x = me.x + (slide ? (dx < -.01 ? -48 : 48) : reach * dx);
  return {x, y, dx, dy, slide};
}

// Only the bundled document sees markers. Initials use system fonts and do
// not enter the basemap's glyph requests or tile sources.
function drawGuide() {
  if (failed || !styled) return;
  const canvas = document.getElementById('markers');
  const w = canvas.clientWidth, h = canvas.clientHeight;
  const scale = Math.min(2, devicePixelRatio);
  if (canvas.width !== Math.round(w * scale) || canvas.height !== Math.round(h * scale)) {
    canvas.width = Math.round(w * scale);
    canvas.height = Math.round(h * scale);
  }
  const ctx = canvas.getContext('2d');
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.clearRect(0, 0, w, h);
  ctx.lineJoin = ctx.lineCap = 'round';
  const ink = '#09202a', white = '#faffff', copper = '#ffa361';
  const me = guideMap.project(guideMap.getCenter());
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
  const turn = frame.valid && frame.turn ? guideMap.project(frame.turn) : null;
  if (turn) {
    dot(turn.x, turn.y, 13, '#ffa36166');
    dot(turn.x, turn.y, 9, ink);
    dot(turn.x, turn.y, 6, copper);
  }

  const taken = [], outside = [];
  const bottom = h - document.querySelector('footer').offsetHeight;
  for (const [location, kind, initials] of frame.pins) {
    const point = guideMap.project(location);
    let {x, y} = point;
    if (x < 16 || y < 16 || x > w - 16 || y > bottom - 16) {
      if (['help', 'rider', 'lead', 'sweep'].includes(kind)) outside.push({location, kind, initials});
      continue;
    }
    const alert = kind === 'traffic' || kind === 'weather' || kind === 'help';
    const close = frame.valid && Math.hypot(me.x - x, me.y - y) < 44;
    if (close) {
      // Keep the arrow legible in a tight group. Connect displaced labels
      // to their true location rather than moving the reported position.
      x = me.x + (x < me.x ? -45 : 45);
      y = Math.min(y, bottom - 22);
    }
    if (taken.some(p => Math.hypot(p.x - x, p.y - y) < 32)) continue;
    taken.push({x, y});
    const crew = kind === 'lead' || kind === 'sweep';
    const bg = alert ? '#bc3049' : crew || kind === 'stop' ? copper : '#60f2d2';
    if (close) {
      ctx.beginPath();
      ctx.moveTo(point.x, point.y);
      ctx.lineTo(x, y);
      ctx.strokeStyle = ink;
      ctx.lineWidth = 3;
      ctx.stroke();
      dot(point.x, point.y, 4, bg);
    }
    dot(x, y, 16, ink);
    dot(x, y, 14, white);
    dot(x, y, 12.5, bg);
    ctx.fillStyle = alert ? white : ink;
    ctx.font = 'bold 12px sans-serif';
    if (kind === 'weather') {
      ctx.fill(new Path2D(`M${x+4} ${y-10}l-11 12h6l-3 8 11-13h-6z`));
    } else if (kind === 'stop') {
      ctx.fillRect(x - 5, y - 6, 3.5, 12);
      ctx.fillRect(x + 1.5, y - 6, 3.5, 12);
    } else if (kind === 'help') {
      ctx.fillRect(x - 7, y - 2, 14, 4);
      ctx.fillRect(x - 2, y - 7, 4, 14);
    } else {
      if (kind === 'traffic') ctx.font = 'bold 20px sans-serif';
      ctx.fillText(kind === 'traffic' ? '!' : initials, x, y + 1, 21);
      if (crew) chevron(x, y, 0, kind === 'lead' ? -1 : 1, copper);
    }
  }
  if (!frame.valid) return;
  // Help first, then nearest riders in the order supplied by Flutter.
  if (turn) taken.push(turn);
  let visible = 0;
  for (const {location, kind, initials} of outside) {
    const edge = guideEdge(location, me, w, bottom);
    if (!edge) continue;
    const overlaps = p => Math.hypot(p.x - edge.x, p.y - edge.y) < 44;
    if (edge.slide && taken.some(overlaps)) edge.x = 2 * me.x - edge.x;
    if (taken.some(overlaps)) continue;
    const {x, y, dx, dy} = edge;
    taken.push(edge);
    const color = kind === 'help' ? '#ff778b' : '#60f2d2';
    dot(x, y, 14, color);
    dot(x, y, 12, ink);
    ctx.fillStyle = white;
    ctx.font = 'bold 11px sans-serif';
    ctx.fillText(initials, x, y + 1, 21);
    chevron(x, y, dx, dy, color);
    if (++visible === 2) break;
  }
  dot(me.x, me.y, 30, '#ff9d5040');
  ctx.beginPath();
  ctx.moveTo(me.x, me.y - 20);
  ctx.lineTo(me.x + 15, me.y + 15);
  ctx.lineTo(me.x, me.y + 9);
  ctx.lineTo(me.x - 15, me.y + 15);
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
