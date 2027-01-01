const $ = (id) => document.getElementById(id);
const iconPaths = {
  city: '<path d="M2 21h20M4 21V8h7v13m0-16V3h8v18M7 12h1m-1 4h1m6-9h2m-2 4h2m-2 4h2"/>',
  leaf: '<path d="M20 3C16 7 4 3 4 13a7 7 0 0 0 7 7c9 0 10-10 9-17ZM3 21l11-11"/>',
  chart: '<path d="M3 4v16h18M7 15l4-5 3 3 6-8"/>',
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
  photo:
    '<rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="9" cy="9" r="2"/><path d="m3 17 5-4 4 3 4-6 5 7"/>',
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
  street = false,
  streets,
  locator,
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
  $('km').parentElement.classList.toggle('metres', total < 1000);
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
  const color = rideClub ? (m.palette === 1 ? rideClub.action : rideClub.accent) : (day ? m.light : m.night);
  $('ride').style.setProperty('--metric', color);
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
  const previousMetric = metric;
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
  if (!relief) {
    const ctx = ghost.getContext('2d', { willReadFrequently: true });
    ctx.clearRect(0, 0, ghost.width, ghost.height);
    ctx.drawImage(trail, 0, 0);
  }
  redraw(previousMetric);
  function tween() {
    const t = ease(clamp((time() - origin) / 340));
    graph(goal.map((v, i) => mix(prev[i], v, t)));
    if (relief) {
      transition = t;
      if (!playing) drawScene();
    } else {
      trail.style.opacity = t;
      ghost.style.opacity = 1 - t;
    }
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
  if (relief) {
    xy = pts.map(onPlane);
    lastPoint = onPlane(sample(fraction));
    return;
  }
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
let transition = 1;
function redraw(previousMetric = metric) {
  if (street) {
    const ramp = rideClub?.ramp ?? (day ? dayColors : routeColors)[spec[metric].palette];
    const palette = $('value').hidden ? [ramp[1]] :
      curves[metric].filter((_, i) => i % 3 === 0).map(v => ramp[Math.round((48 - v) * 4 / 42)]);
    streets.progress(fraction, time(), palette);
    return;
  }
  if (!xy.length) return;
  if (relief) {
    if (!captured) return;
    const strip = document.createElement('canvas');
    strip.width = N + 1;
    strip.height = 2;
    const ctx = strip.getContext('2d');
    [previousMetric, metric].forEach((index, row) => {
      const ramp = rideClub?.ramp ?? (day ? dayColors : routeColors)[spec[index].palette];
      curves[index].forEach((value, i) => {
        ctx.fillStyle = ramp[$('value').hidden ? 1 : Math.round(((48 - value) * 4) / 42)];
        ctx.fillRect(i, row, 1, 1);
      });
    });
    renderer.palette(strip);
    return;
  }
  const palette = rideClub?.ramp ?? (day ? dayColors : routeColors)[spec[metric].palette];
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

// MapLibre paints a stationary, north-up texture. The mesh and route are
// uploaded only once per framing. Each animation frame changes uniforms.
let renderer,
  terrain,
  view,
  viewport,
  flight,
  cameraTarget,
  heading,
  pitch,
  bank = 0,
  approach = 1,
  zoom = 1;
let pending,
  captured = false,
  statusTimer,
  terrainKey,
  flyIn;
const onPlane = (p) => map.project(p.slice(0, 2));
const screen = (p) => (view ? view.project(p) : p);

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
    if (!old || !captured) return;
    const before = drag.size === 2 ? gap() : 0;
    drag.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (before) zoom *= gap() / before;
    else {
      heading += (e.clientX - old.x) * 0.009;
      zoom *= Math.exp((e.clientY - old.y) * 0.004);
    }
    zoom = clamp(zoom, 0.8, 2.4);
    rider();
  };
  surface.onlostpointercapture = (e) => drag.delete(e.pointerId);
  $('window').addEventListener('webglcontextlost', (event) => {
    event.preventDefault();
    renderer = null;
    if (relief) unavailable();
  });
}

function unavailable() {
  mode(false);
  $('reliefStatus').textContent = 'Relief indisponible · Carte 2D';
  $('reliefStatus').hidden = false;
  statusTimer = setTimeout(() => ($('reliefStatus').hidden = true), 4000);
}

function refreshBackground() {
  if (!relief || street) return;
  pending?.abort();
  pending = new AbortController();
  const { signal } = pending;
  const timeout = setTimeout(unavailable, 12000);
  signal.addEventListener('abort', () => clearTimeout(timeout));
  const size = $('map').clientWidth;
  const nw = maplibregl.MercatorCoordinate.fromLngLat(map.unproject([0, 0]));
  const world = 512 * 2 ** map.getZoom();
  const key = [nw.x, nw.y, size, world].join('/');
  let painted = false;
  function show() {
    if (signal.aborted || !painted || terrainKey !== key) return;
    clearTimeout(timeout);
    if (!captured) {
      const entering = $('replay').hidden;
      sizeScene();
      renderer.load(terrain, xy, pts);
      captured = true;
      if (entering && playing && !reduced && !economy)
        flyIn = { start: time(), offset: -0.24, pitch: 0.68, zoom: 0.82 };
      redraw();
      follow();
      $('reliefStatus').hidden = $('preview').hidden = true;
      $('preview').width = 0;
      $('ride').classList.add('immersive');
      $('replay').hidden = false;
      $('rider').hidden = false;
      if (playing) {
        cancelAnimationFrame(raf);
        last = time();
        raf = requestAnimationFrame(frame);
      }
      if (entering && !reduced) $('replay').animate([{ opacity: 0 }, { opacity: 1 }], { duration: 380 });
    }
    rider();
  }
  function capture() {
    if (signal.aborted) return;
    try {
      renderer.background(map.getCanvas());
      painted = true;
      show();
    } catch {
      unavailable();
    }
  }
  try {
    renderer ??= RideTerrain.create($('window'));
    if (key !== terrainKey) {
      RideTerrain.heights(
        {
          nw,
          economy,
          world,
          width: size,
          height: size,
          latitude: map.getCenter().lat,
          template: map.getStyle().sources.shading.tiles[0],
        },
        signal,
      )
        .then((grid) => {
          if (signal.aborted) return;
          terrain = grid;
          flight = RideTerrain.flight(grid, (f) => onPlane(sample(f)));
          terrainKey = key;
          show();
        })
        .catch(() => {
          if (!signal.aborted) unavailable();
        });
    }
    map.once('idle', capture);
    signal.addEventListener('abort', () => map.off('idle', capture));
    map.triggerRepaint();
  } catch {
    unavailable();
  }
}

const pins = [];
// Rasterize each endpoint once. Both the free camera and the moving canvas
// use the same markers, at a constant size regardless of the zoom.
function routePin(finish, canvas = document.createElement('canvas')) {
  canvas.className = 'pin';
  canvas.width = canvas.height = 96;
  canvas.setAttribute('aria-label', finish ? 'Arrivée' : 'Départ');
  const ctx = canvas.getContext('2d');
  ctx.scale(3, 3);
  const ink = rideClub?.base ?? '#092330',
    paper = rideClub?.action ?? '#f2fff9',
    mint = rideClub?.accent ?? '#55e1c3';
  function disc(r, color) {
    ctx.beginPath();
    ctx.arc(16, 16, r, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  }
  ctx.shadowColor = rideClub ? ink + 'cc' : '#00151fcc';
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
// If playback stays below 24 fps, reduce only the moving surface.
// DOM markers, controls and the paused view retain their full resolution.
let slowFrames = 0;
function sizeScene() {
  const { width, height } = viewport;
  const density = Math.min(
    1.7,
    devicePixelRatio,
    Math.sqrt(RideTerrain.quality(economy).pixels / (width * height)),
  );
  const scale = playing && slowFrames >= 8 ? density * 0.74 : density;
  const canvas = $('window');
  if (canvas.width !== Math.round(width * scale)) canvas.width = Math.round(width * scale);
  if (canvas.height !== Math.round(height * scale)) canvas.height = Math.round(height * scale);
}
let framing;
function drawScene() {
  if (!captured || !relief) return;
  const focus = { x: cx, y: cy };
  if (framing) {
    const progress = framing.motion.effect.getComputedTiming().progress ?? 1;
    focus.x = mix(framing.from.x, cx, progress);
    focus.y = mix(framing.from.y, cy, progress);
  }
  const t = flyIn ? ease(clamp((time() - flyIn.start) / 1450)) : 1;
  const scale = zoom * approach * (flyIn ? mix(flyIn.zoom, 1, t) : 1);
  const tilt = flyIn ? mix(flyIn.pitch, pitch, t) : pitch;
  const bearing = flyIn ? heading + flyIn.offset * (1 - t) : heading;
  view = RideTerrain.camera(terrain, lastPoint, bearing, scale, focus, viewport, tilt, bank, cameraTarget);
  // Keep the actual rider visible even if a ridge gets in the way.
  if (cameraTarget && view.obscured(lastPoint)) {
    view = RideTerrain.camera(terrain, lastPoint, bearing, scale, focus, viewport, tilt, bank);
  }
  const pilot = view.project(lastPoint);
  if (t === 1) flyIn = null;
  renderer.draw(terrain, view, fraction, day, transition, rideClub);
  for (const [index, pin] of pins.entries()) {
    const point = xy[index ? xy.length - 1 : 0];
    const p = screen(point);
    pin.hidden = view.obscured(point) || Math.hypot(p.x - pilot.x, p.y - pilot.y) < 33;
    pin.style.transform = 'translate3d(' + p.x + 'px,' + p.y + 'px,0)';
  }
}
function rider() {
  if (!lastPoint || eventView || (relief && !street && !captured)) return;
  drawScene();
  const step = street ? Math.min(.01, 18 / Math.max(1, total)) : .0018;
  const h = screen(onPlane(sample(clamp(fraction - step))));
  const k = screen(onPlane(sample(clamp(fraction + step))));
  const target = (Math.atan2(k.x - h.x, h.y - k.y) * 180) / Math.PI;
  angle =
    playing && angle !== null ? angle + (((((target - angle) % 360) + 540) % 360) - 180) * 0.38 : target;
  const { x, y } = screen(lastPoint);
  if (relief) {
    memories.paint(x, y);
    locator.update(sample(fraction), RideStreets.course(sample, total, fraction, 30));
  }
  $('rider').style.transform = 'translate3d(' + x + 'px,' + y + 'px,0) rotate(' + angle + 'deg)';
}
function follow() {
  if (!relief || !captured) return;
  const planned = flight(fraction);
  // A switch to Eco changes map coordinates, even during a manual orbit.
  cameraTarget = planned.aim;
  if (!following) return;
  heading = planned.heading;
  pitch = planned.pitch;
  approach = reduced || economy ? 1.14 : planned.approach;
  bank = reduced || economy ? 0 : planned.bank;
}
let lastNumber = 0;
function update(f, elapsed) {
  fraction = clamp(f);
  if (!ready) return;
  if (!pts.length) return;
  if (!playing || time() - lastNumber >= 86 || fraction === 1) {
    numbers();
    lastNumber = time();
  }
  cursor();
  if (street) {
    if (following) streets.follow(fraction, elapsed);
    streets.progress(fraction, elapsed == null ? null : time());
  }
  if (relief) lastPoint = onPlane(sample(fraction));
  else extend();
  follow();
  rider();
}
function fit() {
  if (!relief) following = true;
  map.stop();
  const w = $('ride').clientWidth,
    h = $('ride').clientHeight;
  const wide = matchMedia('(max-height:490px) and (orientation:landscape)').matches;
  // The Flutter control rows stay in place when the photo count changes.
  const spacious = !eventView && !relief && !wide && h > 630;
  let top = eventView ? 80 : spacious ? 105 : 84,
    bottom = eventView ? 108 : wide ? 50 : $('panel').offsetHeight + (spacious ? 115 : 70);
  if (top + bottom > h - 65) {
    bottom = Math.max(10, h - 65 - top);
  }
  const left = spacious ? Math.min(w * .14, 54) : 34,
    right = !eventView && wide ? $('panel').offsetWidth + 28 : left;
  cx = (w + left - right) / 2;
  cy = top + (h - top - bottom) * (relief ? 0.65 : 0.5);
  // Bound memory independently of recording length and display density.
  const host = $('map');
  if (street) {
    host.style.visibility = 'visible';
    host.style.width = w + 'px';
    host.style.height = h + 'px';
    const density = Math.min(economy ? 1 : 1.8, devicePixelRatio,
      Math.sqrt((economy ? 340000 : 860000) / (w * h)));
    if (map.getPixelRatio() !== density) map.setPixelRatio(density);
    map.resize();
    const insets = { left, right, top: top + Math.max(0, h - top - bottom) * .30, bottom };
    streets.layout(insets, economy, reduced);
    memories.layout();
    redraw();
    update(fraction);
    return;
  }
  const bbox = new maplibregl.LngLatBounds();
  for (const p of pts) bbox.extend(p.slice(0, 2));
  if (eventView) extendEventBounds(bbox);
  let padding = { top, bottom, left, right },
    width = w,
    height = h;
  if (relief) {
    width = height = RideTerrain.quality(economy).size;
    const margin = Math.round(width * 0.228);
    padding = { left: margin, right: margin, top: margin, bottom: margin };
    viewport = { width: w, height: h };
    if (captured) {
      sizeScene();
      memories.layout();
      rider();
      return;
    }
  }
  if (relief && (map.getPitch() || map.getBearing())) {
    map.jumpTo({ pitch: 0, bearing: 0 });
  }
  host.style.visibility = relief ? 'hidden' : 'visible';
  host.style.width = width + 'px';
  host.style.height = height + 'px';
  // Supersample the stationary base once. The moving surface has its own budget.
  const pixelBudget = relief ? RideTerrain.quality(economy).mapPixels : 1750000;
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
  if (relief && !street && !captured) return;
  const fps = street ? (economy ? 20 : 30) : RideTerrain.quality(economy).fps;
  if (relief && now - last < 1000 / fps - 1) {
    raf = requestAnimationFrame(frame);
    return;
  }
  const delta = clamp(now - last, 0, 150);
  last = now;
  if (relief && !street && slowFrames < 8) {
    slowFrames = delta > 42 ? slowFrames + 1 : 0;
    if (slowFrames === 8) sizeScene();
  }
  const duration = street ? RideStreets.duration(total, memories.duration()) : relief ? memories.duration() : 24000;
  update(fraction + delta / duration, delta);
  if (fraction >= 1) pause();
  else raf = requestAnimationFrame(frame);
}
function pause() {
  if (flyIn && view) {
    heading = Math.atan2(view.forward[0], -view.forward[1]);
    pitch = Math.asin(view.sin);
    flyIn = null;
  }
  playing = false;
  if (slowFrames >= 8 && captured && renderer) {
    sizeScene();
    drawScene();
  }
  slowFrames = 0;
  cancelAnimationFrame(raf);
  $('ride').classList.remove('playing');
  $('play').innerHTML = icon('play');
  $('play').setAttribute('aria-label', 'Lire le parcours');
  if (ready) numbers();
}
const ecoKey = 'hollybike.ride.eco';
let economy = false,
  compact = true;

function setEconomy(active) {
  economy = active;
  $('eco').setAttribute('aria-pressed', active);
  $('ride').classList.toggle('economy', active);
}

function stopFraming() {
  if (!framing) return;
  framing.motion.cancel();
  framing.buttons?.cancel();
  framing = null;
}

function initControls() {
  // Android WebView may have storage disabled by device policy.
  try {
    setEconomy(localStorage.getItem(ecoKey) === '1');
  } catch {
    setEconomy(false);
  }
  $('eco').onclick = () => {
    stopFraming();
    setEconomy(!economy);
    if (economy) bank = 0;
    try {
      localStorage.setItem(ecoKey, economy ? '1' : '0');
    } catch {
      /* Session only. */
    }
    clearTimeout(statusTimer);
    const label = economy ? 'Mode Éco · 3D allégée' : 'Mode détaillé · 3D complète';
    $('reliefStatus').textContent = label;
    $('reliefStatus').hidden = false;
    if (!relief || street) {
      if (street) fit();
      statusTimer = setTimeout(() => ($('reliefStatus').hidden = true), 2500);
      return;
    }
    // Leave the last frame on screen while the backing map changes. Rebuild
    // only the terrain, keeping the playback clock, metric and photo intact.
    cancelAnimationFrame(raf);
    slowFrames = 0;
    flyIn = null;
    captured = false;
    fit();
  };
  $('perspective').onclick = () => mode(true, !street);
  $('dashboard').onclick = () => {
    stopFraming();
    const before = $('panel').getBoundingClientRect();
    compact = !compact;
    ui();
    if (captured && !reduced && !economy) {
      const after = $('panel').getBoundingClientRect();
      const dy = before.top - after.top;
      const timing = { duration: 360, easing: 'cubic-bezier(.22,.75,.22,1)', fill: 'backwards' };
      const motion = $('panel').animate(
        [{ transform: 'translateY(' + dy + 'px)' }, { transform: 'translateY(0)' }],
        timing,
      );
      // The DOM controls and the projected landmarks use one animation clock.
      framing = { motion, from: view.focus };
      if (before.bottom === after.bottom && before.left === after.left) {
        framing.buttons = $('controls').animate(motion.effect.getKeyframes(), timing);
      }
      function followPanel() {
        if (framing?.motion !== motion) return;
        if (motion.playState === 'finished' || motion.playState === 'idle') framing = null;
        if (captured && !playing) rider();
        if (framing) requestAnimationFrame(followPanel);
      }
      requestAnimationFrame(followPanel);
    }
    fit();
  };
}

function ui() {
  $('ride').classList.toggle('compact', relief && compact);
  $('dashboard').hidden = !relief;
  $('perspective').hidden = !relief;
  $('perspective').querySelector('span').textContent = street ? 'Panorama' : 'Rues';
  $('perspective').querySelector('i').innerHTML = icon(street ? 'peak' : 'city');
  $('perspective').setAttribute('aria-label', street ? 'Voir le panorama' : 'Suivre les rues en 3D');
  $('dashboard').innerHTML = icon(compact ? 'chart' : 'expand');
  $('dashboard').setAttribute('aria-expanded', !compact);
  $('dashboard').setAttribute('aria-label', compact ? 'Afficher les mesures' : 'Agrandir le paysage');
  $('ride').classList.toggle('day', day);
  $('ride').style.setProperty('--panelH', $('panel').offsetHeight + 'px');
  $('theme').innerHTML = icon(day ? 'moon' : 'sun');
  $('theme').setAttribute('aria-label', day ? 'Passer en mode sombre' : 'Passer en mode clair');
  $('overview').setAttribute('aria-pressed', !relief);
  $('mountain').setAttribute('aria-pressed', relief);
  metricLook();
}
function mode(next, local = next) {
  if (!ready || eventView || (next === relief && local === street) || !pts.length) return;
  interacted = true;
  const resume = playing;
  pause();
  cancelAnimationFrame(morphFrame);
  graph(curves[metric]);
  transition = 1;
  trail.style.opacity = 1;
  ghost.style.opacity = 0;
  clearTimeout(statusTimer);
  pending?.abort();
  locator.stop();
  if (street) streets.leave();
  street = local;
  relief = next;
  const panorama = relief && !street;
  following = true;
  captured = false;
  view = heading = cameraTarget = null;
  zoom = approach = 1;
  bank = 0;
  $('replay').hidden = true;
  stopFraming();
  $('ride').classList.toggle('immersive', street);
  $('ride').classList.toggle('street', street);
  trail.hidden = ghost.hidden = next;
  $('rider').hidden = panorama;
  const preview = $('preview');
  preview.hidden = $('reliefStatus').hidden = !panorama;
  if (panorama) {
    $('reliefStatus').textContent = 'Chargement du relief…';
    preview.width = $('ride').clientWidth;
    preview.height = $('ride').clientHeight;
    const ctx = preview.getContext('2d');
    ctx.drawImage(map.getCanvas(), 0, 0, preview.width, preview.height);
    ctx.drawImage(trail, 0, 0, preview.width, preview.height);
  } else preview.width = 0;
  // Text would warp on steep slopes. The shaders supply the route, tint
  // and hillshade from the same elevation grid used for the camera.
  for (const layer of rideLayers(day)) {
    // Reserve saturated blue as a water mask in the offscreen texture.
    if (layer.id === 'lake')
      map.setPaintProperty('lake', 'fill-color', panorama ? '#0000ff' : layer.paint['fill-color']);
    if (
      layer.type === 'symbol' ||
      layer.source === 'route' ||
      layer.source === 'shading' ||
      ['water-grain', 'shallows', 'shore'].includes(layer.id)
    ) {
      map.setLayoutProperty(layer.id, 'visibility', panorama ? 'none' : 'visible');
    }
  }
  if (street) streets.enter(day);
  if (relief) locator.start(map, pts);
  memories.mode(next);
  ui();
  fit();
  if (resume && !playing) start();
}
function start() {
  if (!ready) return;
  if (playing) return pause();
  cancelAnimationFrame(raf);
  following = true;
  if (fraction === 1) update(0);
  if (captured && !reduced && view && !economy) {
    const planned = flight(fraction);
    const delta = heading - planned.heading;
    flyIn = {
      start: time(),
      offset: Math.atan2(Math.sin(delta), Math.cos(delta)),
      pitch: Math.asin(view.sin),
      zoom: 1,
    };
  }
  playing = true;
  last = time();
  $('ride').classList.add('playing');
  $('play').innerHTML = icon('pause');
  $('play').setAttribute('aria-label', 'Mettre en pause');
  if (!relief || street || captured) raf = requestAnimationFrame(frame);
}

let ridePalettes;
function syncMapTheme(theme) {
  ridePalettes = {light: theme.light, dark: theme.dark};
  changeTheme(theme.day, true);
}

// Only replay has a second stroke showing the distance already covered.
// Keep that progress visible even when the file has no recorded metrics.
function replayLayers(layers) {
  if (rideClub && !eventView) {
    layers.find(layer => layer.id === 'path').paint['line-color'] = mapTint(rideClub.base, rideClub.accent, .66);
  }
  return layers;
}

function changeTheme(light, force = false) {
  if (!force && day === light) return;
  const previous = replayLayers(rideLayers(day));
  day = light;
  setRideClub(day ? ridePalettes.light : ridePalettes.dark, $('ride'), day);
  document.querySelectorAll('canvas.pin').forEach(canvas =>
    routePin(canvas.getAttribute('aria-label') === 'Arrivée', canvas));
  map.updateImage('ripples', ripples());
  if (eventView) updatePhotoColors();
  ui();
  for (const [i, layer] of replayLayers(rideLayers(day)).entries()) {
    if (relief && !street && layer.id === 'lake') continue;
    for (const [key, value] of Object.entries(layer.paint ?? {})) {
      if (JSON.stringify(value) !== JSON.stringify(previous[i].paint[key])) {
        map.setPaintProperty(layer.id, key, value);
      }
    }
  }
  if (street) streets.appearance(day);
  refreshBackground();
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
  ridePalettes = {light: options.light, dark: options.dark};
  setRideClub(day ? ridePalettes.light : ridePalettes.dark, $('ride'), day);
  eventView = options.event;
  if (!eventView) initControls();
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
  const style = rideStyle(day, pts);
  replayLayers(style.layers);
  if (!eventView) style.sources.route.lineMetrics = true;
  map = new maplibregl.Map({
    container: 'map',
    style,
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
  if (!eventView) {
    map.addControl(new maplibregl.ScaleControl({maxWidth: 80, unit: 'metric'}), 'top-right');
    streets = RideStreets.create(map, total, sample);
    locator = RideLocator.create();
  }
  ghost = addLayer();
  trail = addLayer();
  if (pts.length) {
    for (const [index, point] of [pts[0], pts.at(-1)].entries()) {
      const pin = routePin(index === 1);
      if (!eventView) {
        const marker = routePin(index === 1);
        pins.push(marker);
        $('replay').append(marker);
      }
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
  map.on('idle', () => {
    if (street && !playing) {
      lastPoint = onPlane(sample(fraction));
      rider();
    }
  });
  map.on('zoomend', () => {
    if (street && !following) streets.zoom(map.getZoom());
  });
  map.on('move', () => {
    if ((!relief || (street && !following)) && lastPoint) {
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
    if (street && e.sourceId === 'street-dem') streets.simplify();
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
    following = true;
    update(e.target.value / 10000);
  };
  $('overview').onclick = () => mode(false);
  $('mountain').onclick = () => {
    if (relief) return;
    if (previewing && !reduced) {
      cancelAnimationFrame(raf);
      update(0);
    }
    mode(true);
    if (previewing && relief && !reduced) start();
    previewing = false;
  };
  $('recenter').onclick = () => {
    pause();
    if (!relief) return fit();
    following = true;
    if (street) {
      streets.zoom(null);
      return update(fraction);
    }
    zoom = 1;
    follow();
    rider();
  };
  $('theme').onclick = () => changeTheme(!day);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) pause();
  });
  return true;
}
