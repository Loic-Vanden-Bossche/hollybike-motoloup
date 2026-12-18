const $ = (id) => document.getElementById(id);
const iconPaths = {
  expand: '<path d="M3 9V3h6m6 0h6v6m0 6v6h-6m-6 0H3v-6"/>',
  group: '<circle cx="9" cy="8" r="4"/><path d="M2 21v-2a7 5 0 0 1 14 0v2m0-17a4 4 0 0 1 0 8m3 3q3 1 3 6"/>',
  close: '<path d="m6 6 12 12M6 18 18 6"/>',
  next: '<path d="m9 5 7 7-7 7"/>',
  prev: '<path d="m15 5-7 7 7 7"/>',
  route:
    '<circle cx="6" cy="6" r="3"/><circle cx="18" cy="18" r="3"/><path d="M9 6h7a3 3 0 0 1 0 6H8a3 3 0 0 0 0 6h7"/>',
  peak: '<path d="M2 19 10.2 4l4.3 7.8L17 8l5 11H2Zm5-9 3 2 3-2"/>',
  play: '<path fill="currentColor" d="M7 4 20 12 7 20Z"/>',
  pause: '<path stroke-width="4" d="M8 5v14m8-14v14"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M4.9 4.9l1.5 1.5m11.2 11.2 1.5 1.5m-14.2 0 1.5-1.5M17.6 6.4l1.5-1.5"/>',
  moon: '<path d="M20 14a9 9 0 0 1-10-11A9 9 0 1 0 20 14Z"/>',
  locate:
    '<circle cx="12" cy="12" r="7"/><path d="M12 2v3m0 14v3M2 12h3m14 0h3"/><circle cx="12" cy="12" r="1.7" fill="currentColor"/>',
  photo: '<rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="9" cy="9" r="2"/><path d="m3 17 5-4 4 3 4-6 5 7"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-9v.4"/>',
  arrow: '<path fill="currentColor" d="m12 3 8 18-8-4-8 4 8-18Z"/>',
};
const icon = (n) =>
  '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
  iconPaths[n] +
  '</svg>';
document.querySelectorAll('[data-i]').forEach((i) => (i.innerHTML = icon(i.dataset.i)));

let day,
  relief = false,
  fraction = 0,
  playing = false,
  following = true,
  map,
  pts,
  total,
  last,
  raf,
  ready = false,
  reduced,
  eventView;
function sample(f) {
  const d = total * f;
  let lo = 0,
    hi = pts.length - 1;
  while (hi - lo > 1) {
    let i = (hi + lo) >> 1;
    if (pts[i][2] < d) lo = i;
    else hi = i;
  }
  const a = pts[lo],
    b = pts[hi],
    t = (d - a[2]) / (b[2] - a[2] || 1);
  return a.map((v, i) => v + (b[i] - v) * t);
}
const dec = (n) => n.toFixed(1).replace('.', ',');
const clamp = (v, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, v));
const mix = (a, b, t) => a + (b - a) * t;
const time = () => performance.now();
const ease = (t) => 1 - (1 - t) ** 3;
let spec = [];
iconPaths.speed = '<path d="M3 18a10 10 0 1 1 18 0H3Zm9-5 5-6"/><circle cx="12" cy="13" r="1.5"/>';
iconPaths.slope = '<path d="M2 19h20V6L2 19Zm3-8L13 5m-6 0h6v5"/>';
const routeColors = [
  ['#6cc6ff', '#4de3d5', '#58ecac', '#bde986', '#ffcb68'],
  ['#6fcadc', '#f6e48f', '#ffc476', '#ffa064', '#ff7a66'],
  ['#68c8ed', '#55e1c3', '#c5afff', '#ed98d9', '#ff946e'],
];
const dayColors = [
  ['#225f94', '#007688', '#007862', '#497531', '#ab5613'],
  ['#126584', '#72740c', '#af6209', '#bb430b', '#a52932'],
  ['#1667a3', '#007862', '#65469d', '#9d3e87', '#ae3a1c'],
];
let metric = 0,
  series = [],
  curves = [],
  morphFrame,
  angle = null;
const N = 240;
function prepare(metrics) {
  const themes = [
    { icon: 'peak', night: '#56f0ca', light: '#007862' },
    { icon: 'speed', night: '#ffac70', light: '#aa440e' },
    { icon: 'slope', night: '#c5afff', light: '#6840a1' },
  ];
  spec = metrics.map((m) => ({ ...m, ...themes[m.palette] }));
  if (!spec.length) {
    spec.push({
      ...themes[0],
      label: 'Distance',
      unit: 'km',
      palette: 0,
      values: Array.from({ length: N + 1 }, (_, i) => (total * i) / N / 1000),
    });
    $('metrics').hidden = $('value').hidden = true;
    $('profile').classList.add('plain');
  }
  series = spec.map((m) => m.values);
  curves = series.map((a) => {
    const lo = Math.min(...a),
      span = Math.max(0.00001, Math.max(...a) - lo);
    return a.map((x) => 48 - ((x - lo) * 42) / span);
  });
  if (!metrics.length) curves[0].fill(26);
  const slots = Math.min(spec.length, 3);
  $('pill').style.width = 'calc((100% - 6px)/' + slots + ')';
  for (let i = 0; i < slots; i++) {
    const button = document.createElement('button');
    button.dataset.m = i;
    button.onclick = () => changeMetric(Number(button.dataset.m));
    $('metrics').append(button);
  }
  if (spec.length > slots) {
    $('more').hidden = false;
    $('more').onclick = () => {
      pause();
      $('choices').showModal();
    };
    spec.forEach((m, i) => {
      const option = document.createElement('button');
      option.textContent = m.label + ' · ' + m.unit;
      option.onclick = () => {
        changeMetric(i);
        $('choices').close();
      };
      $('choices').insertBefore(option, $('choices').querySelector('form'));
    });
  }
  $('total').textContent = '/ ' + (total < 1000 ? Math.round(total) + ' m' : dec(total / 1000) + ' km');
}
function at(arr, f) {
  const x = f * N,
    i = Math.min(N - 1, Math.floor(x));
  return mix(arr[i], arr[i + 1], x - i);
}
let shape;
function graph(path) {
  shape = path;
  const d = path.map((v, i) => (i ? 'L' : 'M') + i * 1.5 + ' ' + v.toFixed(1)).join('');
  $('outline').setAttribute('d', d);
  $('area').setAttribute('d', d + 'L360 52H0Z');
  $('done').setAttribute('d', d);
  $('knob').setAttribute('cy', at(shape, fraction));
}
function metricLook() {
  const m = spec[metric];
  $('ride').style.setProperty('--metric', day ? m.light : m.night);
  $('pill').style.transform = 'translateX(' + Math.min(2, metric) * 100 + '%)';
  document.querySelectorAll('[data-m]').forEach((el, i) => {
    const index = i === 2 ? Math.max(i, metric) : i;
    el.dataset.m = index;
    el.textContent = spec[index].label;
    el.setAttribute('aria-pressed', index === metric);
  });
  $('value').querySelector('i').innerHTML = icon(m.icon);
  $('unit').textContent = m.unit;
}
function changeMetric(next) {
  if (metric === next || !ready) return;
  const prev = shape.slice();
  cancelAnimationFrame(morphFrame);
  metric = next;
  metricLook();
  numbers();
  const goal = curves[next];
  if (reduced) {
    graph(goal);
    redraw();
    drawScene();
    return;
  }
  // Keep the precise old chart & line when a second switch interrupts a fade.
  const origin = time();
  const ctx = ghost.getContext('2d', { willReadFrequently: true });
  ctx.clearRect(0, 0, ghost.width, ghost.height);
  ctx.drawImage(trail, 0, 0);
  ghost.style.opacity = 1;
  trail.style.opacity = 0;
  redraw();
  function tween() {
    const t = ease(clamp((time() - origin) / 340));
    graph(goal.map((v, i) => mix(prev[i], v, t)));
    trail.style.opacity = t;
    ghost.style.opacity = 1 - t;

    if (!playing) drawScene();
    if (t < 1) morphFrame = requestAnimationFrame(tween);
  }
  tween();
}
function numbers() {
  const value = at(series[metric], fraction);
  const number =
    spec[metric].unit === '°'
      ? value.toFixed(5).replace('.', ',')
      : spec[metric].palette === 2
        ? dec(value)
        : String(Math.round(value));
  const km = total < 1000 ? String(Math.round(fraction * total)) : dec((fraction * total) / 1000);
  if ($('elevation').textContent !== number) $('elevation').textContent = number;
  if ($('km').textContent !== km) $('km').textContent = km;
  $('seek').setAttribute(
    'aria-valuetext',
    km +
      (total < 1000 ? ' m' : ' km') +
      ($('value').hidden ? '' : ', ' + spec[metric].label + ' ' + number + ' ' + spec[metric].unit),
  );
}
function cursor() {
  const x = 360 * fraction;
  $('seek').value = Math.round(fraction * 10000);
  $('crop').setAttribute('width', x);
  $('cursor').setAttribute('x1', x);
  $('cursor').setAttribute('x2', x);
  $('knob').setAttribute('cx', x);
  $('knob').setAttribute('cy', at(shape, fraction));
}
let trail,
  ghost,
  xy = [],
  colors = [],
  painted = 0,
  lastPoint,
  dx = 0,
  dy = 0,
  cx = 0,
  cy = 0,
  ratio = 1;
function addLayer() {
  const el = document.createElement('canvas');
  el.className = 'trail';
  $('map').append(el);
  return el;
}
function projectRoute() {
  const m = $('map');
  ratio = map.getPixelRatio();
  const width = Math.round(m.clientWidth * ratio);
  const height = Math.round(m.clientHeight * ratio);
  for (const el of [trail, ghost]) {
    if (el.width !== width || el.height !== height) {
      el.width = width;
      el.height = height;
    }
  }
  xy = pts.map((p) => map.project([p[0], p[1]]));
  redraw();
}
function redraw() {
  if (!xy.length) return;
  const palette = (day ? dayColors : routeColors)[spec[metric].palette];
  colors = pts.map((p) =>
    eventView || $('value').hidden
      ? palette[1]
      : palette[Math.round(((48 - at(curves[metric], p[2] / total)) * 4) / 42)],
  );
  painted = 0;
  lastPoint = xy[0];
  const ctx = trail.getContext('2d', { willReadFrequently: true });
  ctx.resetTransform();
  ctx.clearRect(0, 0, trail.width, trail.height);
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  ctx.lineWidth = 4.8;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  extend();
}
// Paint only newly travelled segments in screen space while the camera is fixed.
function extend() {
  const distance = fraction * total;
  if (distance < painted) {
    redraw();
    return;
  }
  if (distance === painted || !xy.length) return;
  const ctx = trail.getContext('2d', { willReadFrequently: true });
  let start = 0,
    end = pts.length - 1;
  while (end - start > 1) {
    let i = (start + end) >> 1;
    if (pts[i][2] <= painted) start = i;
    else end = i;
  }
  ctx.beginPath();
  ctx.moveTo(lastPoint.x, lastPoint.y);
  let stroke = colors[start];
  for (let i = start + 1; i < pts.length; i++) {
    const finish = pts[i][2] >= distance;
    if (finish) {
      const t = (distance - pts[i - 1][2]) / (pts[i][2] - pts[i - 1][2] || 1);
      lastPoint = { x: mix(xy[i - 1].x, xy[i].x, t), y: mix(xy[i - 1].y, xy[i].y, t) };
    } else lastPoint = xy[i];
    ctx.lineTo(lastPoint.x, lastPoint.y);
    if (stroke !== colors[i] || finish) {
      ctx.strokeStyle = stroke;
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(lastPoint.x, lastPoint.y);
      stroke = colors[i];
    }
    if (finish) break;
  }
  painted = distance;
}

// In immersion the vector map covers the whole route plus a viewport margin.
// Composite the visible window, keeping the camera and tile requests still.
const rad = (18 * Math.PI) / 180,
  C = Math.cos(rad),
  S = Math.sin(rad);
let scale = 1,
  aim,
  limits;
const onPlane = (p) => map.project(p.slice(0, 2));
function immersionGestures() {
  const drag = new Map();
  const gap = () => {
    const [a, b] = drag.values();
    return Math.max(1, Math.hypot(a.x - b.x, a.y - b.y));
  };
  const surface = $('replay');
  surface.onpointerdown = (e) => {
    pause();
    following = false;
    surface.setPointerCapture(e.pointerId);
    drag.set(e.pointerId, { x: e.clientX, y: e.clientY });
  };
  surface.onpointermove = (e) => {
    const old = drag.get(e.pointerId);
    if (!old) return;
    if (drag.size === 2) {
      const before = gap();
      drag.set(e.pointerId, { x: e.clientX, y: e.clientY });
      scale = clamp((scale * gap()) / before, 1.14, 2.4);
    } else {
      const x = (e.clientX - old.x) / scale,
        y = (e.clientY - old.y) / (0.85 * scale);
      drag.set(e.pointerId, { x: e.clientX, y: e.clientY });
      aim = {
        x: clamp(aim.x - C * x - S * y, limits.left, limits.right),
        y: clamp(aim.y + S * x - C * y, limits.top, limits.bottom),
      };
    }
    translate();
    rider();
  };
  surface.onlostpointercapture = (e) => drag.delete(e.pointerId);
}
function translate() {
  const a = C * scale,
    b = S * scale * 0.85,
    c = -S * scale,
    d = C * scale * 0.85;
  dx = cx - a * aim.x - c * aim.y;
  dy = cy - b * aim.x - d * aim.y;
  if (!captured) $('map').style.transform = 'matrix(' + [a, b, c, d, dx, dy].join(',') + ')';
}
// Keep the vector layer visible until the GPU has finished the last tile.
// Reading WebGL back synchronously for each tile would block the UI thread.
const ground = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
let captured = false,
  snapshotVersion = 0;
function refreshBackground() {
  const version = ++snapshotVersion;
  if (!relief) return;
  map.once('idle', () => {
    if (version !== snapshotVersion || !relief) return;
    const gl = map.getCanvas().getContext('webgl2');
    if (!gl) return;
    const fence = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0);
    if (!fence) return;
    gl.flush();
    function check() {
      if (version !== snapshotVersion || !relief || gl.isContextLost()) {
        gl.deleteSync(fence);
        return;
      }
      const result = gl.clientWaitSync(fence, 0, 0);
      if (result === gl.TIMEOUT_EXPIRED) {
        requestAnimationFrame(check);
        return;
      }
      gl.deleteSync(fence);
      if (result !== gl.WAIT_FAILED) capture();
    }
    requestAnimationFrame(check);
  });
}
function capture() {
  const source = map.getCanvas();
  if (ground.canvas.width !== source.width || ground.canvas.height !== source.height) {
    ground.canvas.width = source.width;
    ground.canvas.height = source.height;
  }
  ground.drawImage(source, 0, 0);
  captured = true;
  drawScene();
  $('window').hidden = false;
  $('map').style.visibility = 'hidden';
}
let surface,
  dpr = 1;
function sizeScene(w, h) {
  const canvas = $('window');
  dpr = Math.min(1.5, devicePixelRatio, Math.sqrt(650000 / (w * h)));
  canvas.width = Math.round(w * dpr);
  canvas.height = Math.round(h * dpr);
  surface = canvas.getContext('2d', { alpha: false, willReadFrequently: true });
}
function screen(p) {
  return relief ? { x: dx + scale * (C * p.x - S * p.y), y: dy + scale * 0.85 * (S * p.x + C * p.y) } : p;
}
const pins = [];
// Rasterize each endpoint once. Both the free camera and the moving canvas
// use the same markers, at a constant size regardless of the zoom.
function routePin(finish) {
  const canvas = document.createElement('canvas');
  canvas.className = 'pin';
  canvas.width = canvas.height = 96;
  canvas.setAttribute('aria-label', finish ? 'Arrivée' : 'Départ');
  const ctx = canvas.getContext('2d');
  ctx.scale(3, 3);
  const ink = '#092330',
    paper = '#f2fff9',
    mint = '#55e1c3';
  function disc(r, color) {
    ctx.beginPath();
    ctx.arc(16, 16, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  }
  ctx.shadowColor = '#00151fcc';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 3;
  disc(12, ink);
  ctx.shadowColor = 'transparent';
  disc(10, finish ? paper : mint);
  if (finish) {
    disc(8, paper);
    ctx.clip();
    ctx.fillStyle = ink;
    for (let i = 0; i < 4; i++) for (let j = i % 2; j < 4; j += 2) ctx.fillRect(8 + i * 4, 8 + j * 4, 4, 4);
  } else {
    disc(6, ink);
    disc(3, mint);
  }
  return canvas;
}
// Composite just the visible window. The cached tiles remain in Mercator
// coordinates so the route, other riders and anchors share one transform.
function drawScene() {
  if (!captured || !relief) return;
  const s = surface;
  s.setTransform(
    dpr * C * scale,
    dpr * S * 0.85 * scale,
    -dpr * S * scale,
    dpr * C * 0.85 * scale,
    dpr * dx,
    dpr * dy,
  );
  s.scale(1 / ratio, 1 / ratio);
  s.drawImage(ground.canvas, 0, 0);
  const prev = Number(ghost.style.opacity);
  if (prev > 0) {
    s.globalAlpha = prev;
    s.drawImage(ghost, 0, 0);
  }
  s.globalAlpha = Number(trail.style.opacity || 1);
  s.drawImage(trail, 0, 0);
  s.globalAlpha = 1;
  s.setTransform(dpr, 0, 0, dpr, 0, 0);
  for (const [index, pin] of pins.entries()) {
    const { x, y } = screen(xy[index ? xy.length - 1 : 0]);
    s.drawImage(pin, x - 16, y - 16, 32, 32);
  }
}
function rider() {
  if (!lastPoint || eventView) return;
  const proj = onPlane;
  const h = proj(sample(clamp(fraction - 0.0018))),
    k = proj(sample(clamp(fraction + 0.0018)));
  const u = k.x - h.x,
    v = k.y - h.y;
  const target =
    ((relief ? Math.atan2(C * u - S * v, -0.85 * (S * u + C * v)) : Math.atan2(u, -v)) * 180) / Math.PI;
  angle =
    playing && angle !== null ? angle + (((((target - angle) % 360) + 540) % 360) - 180) * 0.38 : target;
  drawScene();
  const { x, y } = screen(lastPoint);
  if (relief) memories.paint(x, y);
  $('rider').style.transform = 'translate3d(' + x + 'px,' + y + 'px,0) rotate(' + angle + 'deg)';
}
function follow() {
  if (!relief || !following || !lastPoint) return;
  // Smooth the camera over hairpins without cutting corners with the marker.
  const a = onPlane(sample(clamp(fraction - 0.004))),
    b = onPlane(sample(clamp(fraction + 0.004)));
  aim = { x: (a.x + lastPoint.x * 2 + b.x) * 0.25, y: (a.y + lastPoint.y * 2 + b.y) * 0.25 };
  translate();
}
let lastNumber = 0;
function update(f) {
  fraction = clamp(f);
  if (!ready) return;
  if (!pts.length) return;
  if (!playing || time() - lastNumber >= 86 || fraction === 1) {
    numbers();
    lastNumber = time();
  }
  cursor();
  extend();
  follow();
  rider();
}
function fit() {
  following = true;
  map.stop();
  const w = $('ride').clientWidth,
    h = $('ride').clientHeight;
  const wide = matchMedia('(max-height:490px) and (orientation:landscape)').matches;
  // The Flutter control rows stay in place when the photo count changes.
  let top = eventView ? 80 : 84,
    bottom = eventView ? 108 : wide ? 50 : $('panel').offsetHeight + 70;
  if (top + bottom > h - 65) {
    bottom = Math.max(10, h - 65 - top);
  }
  const left = 34,
    right = !eventView && wide ? $('panel').offsetWidth + 28 : 34;
  cx = (w + left - right) / 2;
  cy = (h + top - bottom) / 2;
  // Bound memory independently of recording length and display density.
  const host = $('map');
  const bbox = new maplibregl.LngLatBounds();
  for (const p of pts) bbox.extend(p.slice(0, 2));
  if (eventView) extendEventBounds(bbox);
  let padding = { top, bottom, left, right },
    width = w,
    height = h;
  if (relief) {
    // Size the backing map to the actual route aspect ratio. Reserve a
    // rotated viewport at both extremities, even on a horizontal journey.
    const nw = maplibregl.MercatorCoordinate.fromLngLat(bbox.getNorthWest());
    const se = maplibregl.MercatorCoordinate.fromLngLat(bbox.getSouthEast());
    const x = se.x - nw.x,
      y = se.y - nw.y;
    const zoom = Math.min((w - left - right) / (x || 1e-10), (h - top - bottom) / (y || 1e-10)) * 1.74;
    const extent = (a, b) => Math.ceil((C * a + S * b) / 1.14) + 4;
    padding = {
      left: extent(cx, cy / 0.85),
      right: extent(w - cx, (h - cy) / 0.85),
      top: extent(cy / 0.85, w - cx),
      bottom: extent((h - cy) / 0.85, cx),
    };
    width = padding.left + padding.right + Math.max(1, Math.ceil(x * zoom));
    height = padding.top + padding.bottom + Math.max(1, Math.ceil(y * zoom));
    limits = {
      left: padding.left,
      right: width - padding.right,
      top: padding.top,
      bottom: height - padding.bottom,
    };
    scale = 1.19;
    sizeScene(w, h);
  }
  captured = false;
  host.style.visibility = 'visible';
  host.style.transform = '';
  $('window').hidden = true;
  host.style.width = width + 'px';
  host.style.height = height + 'px';
  $('replay').hidden = !relief;
  // The moving window keeps its own lower budget. Supersample the stationary
  // background once to keep lettering and ridgelines legible after rotation.
  const pixelBudget = relief ? 2400000 : 1750000;
  const density = Math.min(
    2,
    Math.max(relief ? 1.2 : 1, devicePixelRatio),
    Math.sqrt(pixelBudget / (width * height)),
  );
  if (map.getPixelRatio() !== density) map.setPixelRatio(density);
  map.resize();
  if (!bbox.isEmpty()) map.fitBounds(bbox, { padding, maxZoom: 16, duration: 0, retainPadding: false });
  if (relief) memories.layout();
  if (pts.length) {
    projectRoute();
    follow();
    rider();
    refreshBackground();
  }
}
function frame(now) {
  if (!playing) return;
  const delta = clamp(now - last, 0, 150);
  last = now;
  update(fraction + delta / (relief ? memories.duration() : 24000));
  if (fraction >= 1) pause();
  else raf = requestAnimationFrame(frame);
}
function pause() {
  playing = false;
  cancelAnimationFrame(raf);
  $('ride').classList.remove('playing');
  $('play').innerHTML = icon('play');
  $('play').setAttribute('aria-label', 'Lire le parcours');
  if (ready) numbers();
}
function ui() {
  $('ride').classList.toggle('day', day);
  $('ride').style.setProperty('--panelH', $('panel').offsetHeight + 'px');
  $('theme').innerHTML = icon(day ? 'moon' : 'sun');
  $('theme').setAttribute('aria-label', day ? 'Passer en mode sombre' : 'Passer en mode clair');
  $('overview').setAttribute('aria-pressed', !relief);
  $('mountain').setAttribute('aria-pressed', relief);
  metricLook();
}
function mode(next) {
  if (!ready) return;
  const resume = playing;
  pause();
  trail.hidden = ghost.hidden = false;
  relief = next;
  memories.mode(next);
  ui();
  fit();
  if (!reduced) $('map').animate([{ opacity: 0.25 }, { opacity: 1 }], { duration: 280, easing: 'ease-out' });
  if (resume) start();
}
function start() {
  if (!ready) return;
  if (playing) return pause();
  cancelAnimationFrame(raf);
  if (fraction === 1) update(0);
  playing = true;
  last = time();
  $('ride').classList.add('playing');
  $('play').innerHTML = icon('pause');
  $('play').setAttribute('aria-label', 'Mettre en pause');
  raf = requestAnimationFrame(frame);
}

function changeTheme(light) {
  if (day === light) return;
  const previous = rideLayers(day);
  day = light;
  ui();
  refreshBackground();
  for (const [i, layer] of rideLayers(day).entries()) {
    for (const [key, value] of Object.entries(layer.paint ?? {})) {
      if (JSON.stringify(value) !== JSON.stringify(previous[i].paint[key])) {
        map.setPaintProperty(layer.id, key, value);
      }
    }
  }
  redraw();
  rider();
}
let interacted = false;
function reveal() {
  if (interacted || playing || !pts.length) return;
  const target = eventView ? 1 : 0.58;
  if (reduced) {
    update(target);
    return;
  }
  const begin = time();
  function draw(now) {
    if (interacted || playing) return;
    const t = clamp((now - begin) / 2200);
    update(target * ease(t));
    if (t < 1) raf = requestAnimationFrame(draw);
  }
  raf = requestAnimationFrame(draw);
}

// Called only by the bundled Flutter screen. The WebView never fetches a
// signed journey URL, account data or a remote script.
function openRide(track, options) {
  if (map) return false;
  day = options.day;
  eventView = options.event;
  reduced = options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  $('ride').classList.toggle('event', !!eventView);
  $('ride').classList.toggle('reduced', reduced);
  document.querySelector('h1').textContent = options.title;
  pts = track.points;
  total = pts.at(-1)?.[2] || 0;
  if (options.memories) memories.init(options.recording ? track.times : null);
  prepare(track.metrics);
  graph(curves[0]);
  ui();
  map = new maplibregl.Map({
    container: 'map',
    style: rideStyle(day, pts),
    center: pts.length ? pts[0].slice(0, 2) : [2.4, 46.6],
    zoom: 5,
    maxZoom: 18,
    attributionControl: false,
    renderWorldCopies: false,
    canvasContextAttributes: { preserveDrawingBuffer: !eventView },
    trackResize: false,
    fadeDuration: 0,
    pixelRatio: Math.min(2, devicePixelRatio),
  });
  ghost = addLayer();
  trail = addLayer();
  if (pts.length) {
    for (const [index, point] of [pts[0], pts.at(-1)].entries()) {
      const pin = routePin(index === 1);
      pins.push(pin);
      new maplibregl.Marker({ element: pin }).setLngLat(point.slice(0, 2)).addTo(map);
    }
  }
  $('rider').innerHTML = icon('arrow');
  map.on('style.load', () => {
    map.addImage('ripples', ripples(), { pixelRatio: 2 });
    map.addImage('clearance', new ImageData(16, 16));
    ready = true;
    if (eventView) {
      initEvent();
      syncEvent(options.event);
    }
    fit();
    update(0);
    $('loading').hidden = true;
    reveal();
  });
  map.on('movestart', (e) => {
    if (e.originalEvent) {
      following = false;
      pause();
    }
    if (!relief && pts.length) {
      trail.hidden = ghost.hidden = true;
    }
  });
  map.on('move', () => {
    if (!relief && lastPoint) {
      lastPoint = onPlane(sample(fraction));
      rider();
    }
  });
  map.on('moveend', () => {
    if (!ready || !pts.length || relief) return;
    projectRoute();
    trail.hidden = ghost.hidden = false;
    rider();
  });

  map.on('webglcontextlost', () => {
    pause();
    console.warn('ride-context-lost');
  });
  map.on('error', (e) => {
    if (e.sourceId === 'land') $('warning').hidden = false;
  });
  map.on('sourcedata', (e) => {
    if (e.sourceId === 'land' && e.isSourceLoaded && map.areTilesLoaded()) $('warning').hidden = true;
  });
  $('ride').addEventListener(
    'pointerdown',
    () => {
      if (!interacted && eventView && pts.length) update(1);
      interacted = true;
    },
    { capture: true },
  );
  $('map').addEventListener(
    'pointerdown',
    () => {
      pause();
      following = false;
    },
    { capture: true },
  );
  immersionGestures();
  window.addEventListener('resize', () => {
    if (ready) {
      ui();
      fit();
    }
  });
  $('detail').onclick = () => {
    pause();
    $('credits').showModal();
  };
  let previewing = true;
  $('play').onclick = () => {
    previewing = false;
    start();
  };
  $('seek').oninput = (e) => {
    previewing = false;
    pause();
    map.stop();
    update(e.target.value / 10000);
  };
  $('overview').onclick = () => mode(false);
  $('mountain').onclick = () => {
    if (relief) return;
    if (previewing && options.memories) {
      cancelAnimationFrame(raf);
      update(0);
    }
    mode(true);
    if (previewing && options.memories && !reduced) start();
    previewing = false;
  };
  $('recenter').onclick = () => {
    pause();
    fit();
  };
  $('theme').onclick = () => changeTheme(!day);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) pause();
  });
  return true;
}
