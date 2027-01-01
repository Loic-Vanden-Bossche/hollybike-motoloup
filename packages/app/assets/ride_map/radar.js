'use strict';

let radarMap, radarOverlay, radarPosition, radarBounds, radarCenter;
let radarReduced, radarAutoFit = true, radarFailed = false;
let radarNotify = (event, time) => console.info('radar:' + event + (time == null ? '' : ':' + time));
const radarPoint = p => Array.isArray(p) && Number.isFinite(p[0]) && Number.isFinite(p[1]) &&
  Math.abs(p[0]) <= 180 && Math.abs(p[1]) <= 85.051129;

function radarError() {
  if (radarFailed) return;
  radarFailed = true;
  radarNotify('error');
  radarOverlay?.dispose();
}

function radarFit(instant = false) {
  if (!radarMap || radarFailed) return;
  radarAutoFit = true;
  const duration = instant || radarReduced ? 0 : 400;
  if (radarCenter) {
    radarMap.easeTo({center: radarCenter, zoom: 8, duration});
    return;
  }
  const canvas = radarMap.getCanvas();
  const padding = Math.min(56, canvas.clientWidth * .19, canvas.clientHeight * .24);
  radarMap.fitBounds(radarBounds, {padding, duration, maxZoom: 9});
}

function radarPin(point, kind, description) {
  const element = document.createElement('span');
  element.className = 'pin ' + kind;
  element.setAttribute('role', 'img');
  element.setAttribute('aria-label', description);
  return new maplibregl.Marker({element}).setLngLat(point).addTo(radarMap);
}

function radarLocate(point) {
  if (!radarMap || radarFailed || !radarPoint(point)) return false;
  radarAutoFit = false;
  if (radarPosition) radarPosition.setLngLat(point);
  else radarPosition = radarPin(point, 'rider', 'Votre position');
  radarMap.easeTo({center: point, zoom: 8, duration: radarReduced ? 0 : 400});
  return true;
}

// Unlike street guidance, the radar opens as far out as an entire country.
// Draw a fine coastline and country boundaries above the echoes. Keep the
// route, towns and road labels at their original precedence.
function radarStyle(day) {
  const style = rideStyle(day, []);
  const layer = id => style.layers.find(l => l.id === id);
  layer('base').paint['background-color'] = rideClub?.base ?? (day ? '#e5eee3' : '#2d494b');
  layer('lake').paint['fill-color'] = rideClub?.water ?? (day ? '#82c6dc' : '#0b293f');
  layer('altitude').paint['color-relief-opacity'] = byZoom(4, .18, 7, .45, 10, .78, 14, .25);
  layer('shadows').paint['hillshade-exaggeration'] = byZoom(4, .1, 7, .22, 10, .29, 14, .18);
  layer('path').paint['line-color'] = rideClub?.accent ?? (day ? '#006d5c' : '#56f4ce');
  layer('cities').minzoom = 3;
  layer('cities').layout['text-size'] = byZoom(3, 11, 6, 13, 9, 14, 14, 17);
  layer('town-centres').minzoom = 5;
  layer('town-centres').paint['circle-radius'] = byZoom(5, 1, 8, 2.2);
  const border = layer('frontiers');
  style.layers.splice(style.layers.indexOf(border), 1);
  border.paint['line-color'] = rideClub?.action ?? (day ? '#735079' : '#e1cce8');
  border.paint['line-width'] = byZoom(3, 1, 8, 1.4, 14, 2.4);
  style.layers.splice(style.layers.indexOf(layer('street-labels')), 0,
    {
      ...layer('shore'), id: 'radar-coast', minzoom: 0, maxzoom: 8,
      paint: {'line-color': rideClub?.coast ?? (day ? '#286979' : '#8bd0d5'), 'line-width': 1.15, 'line-opacity': .8},
    },
    border,
    {
      ...layer('cities'), id: 'countries', minzoom: 1, maxzoom: 5.3, filter: isClass('country'),
      layout: {
        'text-font': ['Noto Sans Bold'], 'text-field': ['upcase', named],
        'text-size': byZoom(1, 10, 5, 13), 'text-letter-spacing': .1, 'text-padding': 10,
      },
    },
  );
  return style;
}

// Add stages independently of the precipitation layer. Never move a camera
// the rider has already panned, or lose an explicitly selected forecast point.
const radarStages = new Map();
let radarFocus, radarStart, radarFinish;
function radarStage(index, total, line) {
  if (!radarMap || radarFailed || !Array.isArray(line) || line.length < 2 || !line.every(radarPoint)) return false;
  radarStages.set(index, line);
  const paths = [...radarStages.keys()].sort((a,b) => a-b).map(i => radarStages.get(i));
  radarMap.getSource('route').setData({type:'MultiLineString', coordinates:paths});
  radarBounds = new maplibregl.LngLatBounds();
  for (const path of paths) for (const point of path) radarBounds.extend(point);
  radarCenter = radarFocus;
  if (!radarFocus && (index === 0 || index === total-1)) {
    const start = radarStages.get(0)?.[0], finish = radarStages.get(total-1)?.at(-1);
    radarStart?.remove();
    radarFinish?.remove();
    const loop = start && finish &&
      maplibregl.LngLat.convert(start).distanceTo(maplibregl.LngLat.convert(finish)) < 150;
    radarStart = start && (loop ? radarPin(start, 'loop', 'Départ et arrivée') : radarPin(start, 'start', 'Départ'));
    radarFinish = finish && !loop ? radarPin(finish, 'finish', 'Arrivée') : null;
  }
  if (radarAutoFit && !radarFocus && (paths.length === 1 || paths.length === total)) radarFit();
  return true;
}

function openRadar({day, palette, reduced, lines = [], focus, fallback, focusLabel, marker, onStatus}) {
  if (radarMap || radarFailed) return false;
  if (onStatus) radarNotify = onStatus;
  try {
    radarReduced = reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
    setRideClub(palette, document.body, day);
    document.body.classList.toggle('day', day);
    const style = radarStyle(day);
    // Drop whole malformed sections rather than drawing a shortcut across
    // missing points. Each stage is its own line, including on loop rides.
    const paths = lines.filter(l => Array.isArray(l) && l.length >= 2 && l.every(radarPoint))
      .map(line => line.map(p => p.slice(0, 2)));
    radarFocus = radarPoint(focus) ? focus : null;
    if (paths.length) {
      style.sources.route.data = {type: 'MultiLineString', coordinates: paths};
      radarBounds = new maplibregl.LngLatBounds();
      for (const line of paths) for (const p of line) radarBounds.extend(p);
      if (radarPoint(focus)) radarCenter = focus;
    } else if (radarFocus || radarPoint(marker) || radarPoint(fallback)) {
      radarCenter = radarFocus || (radarPoint(marker) ? marker : fallback);
    } else {
      radarBounds = new maplibregl.LngLatBounds([-5.3, 41.3], [9.7, 51.2]);
    }
    radarMap = new maplibregl.Map({
      container: 'map', style, center: radarCenter || radarBounds.getCenter(),
      attributionControl: false, pixelRatio: Math.min(devicePixelRatio, 2),
      zoom: 8, minZoom: 1, maxZoom: 14, maxPitch: 0,
      dragRotate: false, touchPitch: false, maxTileCacheSize: 24,
    });
    radarMap.touchZoomRotate.disableRotation();
    radarFit(true);
    const pins = [];
    if (paths.length) {
      const start = paths[0][0], finish = paths.at(-1).at(-1);
      if (maplibregl.LngLat.convert(start).distanceTo(maplibregl.LngLat.convert(finish)) < 150) {
        pins.push(radarPin(start, 'loop', 'Départ et arrivée'));
      } else {
        pins.push(radarPin(start, 'start', 'Départ'), radarPin(finish, 'finish', 'Arrivée'));
      }
    }
    if (radarPoint(focus)) {
      const pin = pins.find(p => p.getLngLat().distanceTo(maplibregl.LngLat.convert(focus)) < 1)
        || radarPin(focus, 'place', 'Lieu sélectionné');
      if (focusLabel) {
        const label = document.createElement('b');
        label.textContent = focusLabel;
        pin.getElement().append(label);
        pin.getElement().setAttribute('aria-label', focusLabel);
        // A departure often sits at the very edge of the fitted route.
        // Keep its name inside the map without reading label layout on pan.
        function placeLabel() {
          const {x, y} = radarMap.project(pin.getLngLat());
          const width = Math.max(1, radarMap.getCanvas().clientWidth);
          label.style.transform = 'translateX(-' + Math.min(100, Math.max(0, x / width * 100)) + '%)';
          label.style.bottom = y < 48 ? '-39px' : '';
        }
        placeLabel();
        radarMap.on('move', placeLabel);
      }
    }
    if (radarPoint(marker)) radarPosition = radarPin(marker, 'rider', 'Votre position');
    radarMap.on('style.load', () => {
      try {
        radarMap.addImage('ripples', ripples(), {pixelRatio: 2});
        radarMap.addImage('clearance', new ImageData(16, 16));
        radarOverlay = window.RideRadar.create(radarMap, {
          beforeId: 'radar-coast',
          loaded: time => radarNotify('loaded', time),
          failed: time => radarNotify('failed', time),
          busy: loading => { document.getElementById('busy').hidden = !loading; },
        });
        radarNotify('ready');
      } catch { radarError(); }
    });
    radarMap.on('movestart', e => { if (e.originalEvent) radarAutoFit = false; });
    radarMap.on('resize', () => { if (radarAutoFit) radarFit(true); });
    radarMap.on('webglcontextlost', radarError);
    radarMap.on('error', e => {
      if (e.sourceId === 'route' && !radarStages.size) radarError();
      if (e.sourceId === 'land') document.getElementById('land').hidden = false;
    });
    radarMap.on('sourcedata', e => {
      if (e.sourceId === 'land' && e.tile?.state === 'loaded' && e.isSourceLoaded) {
        document.getElementById('land').hidden = true;
      }
    });
    // The host refreshes the manifest before resuming.
    window.addEventListener('pagehide', () => radarOverlay?.dispose());
    return true;
  } catch {
    radarError();
    return false;
  }
}

function radarFrame(time, opacity, path) { radarOverlay?.frame(time, opacity, path); }
function radarOpacity(value) { radarOverlay?.opacity(value); }
function radarPause() { radarOverlay?.pause(); }
