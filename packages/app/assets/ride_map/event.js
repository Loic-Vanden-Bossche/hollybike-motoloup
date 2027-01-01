// Event overlays share the vector camera. Only live fixes are interpolated,
// never extrapolated along the planned route.
const riders = new Map();
let photoPoints = [],
  selectedPhoto,
  liveFrame;

function clearSelection() {
  document.querySelectorAll('.person.selected').forEach((el) => el.classList.remove('selected'));
}
function photoHeat() {
  return [
    'interpolate', ['linear'], ['heatmap-density'],
    0, 'rgba(0,0,0,0)',
    .25, rideClub?.accent ?? '#78dcc7',
    .65, rideClub?.ink ?? '#ffd250',
    1, rideClub?.action ?? '#ff8246',
  ];
}
function updatePhotoColors() {
  map.setPaintProperty('hotspots', 'heatmap-color', photoHeat());
  map.setPaintProperty('pictures', 'circle-color', rideClub?.accent ?? '#55e1c3');
  map.setPaintProperty('pictures', 'circle-stroke-color', rideClub?.base ?? '#10242e');
}
function initEvent() {
  map.on('click', clearSelection);
  map.on('zoom', () => $('ride').classList.toggle('near', map.getZoom() >= 13));
  map.addSource('photos', { type: 'geojson', data: { type: 'FeatureCollection', features: [] } });
  map.addLayer({
    id: 'hotspots',
    source: 'photos',
    type: 'heatmap',
    paint: {
      'heatmap-radius': zoomScale(15, 38),
      'heatmap-opacity': ['interpolate', ['linear'], ['zoom'], 8, 0.85, 14, 0.45, 16, 0],
      'heatmap-color': photoHeat(),
    },
  });
  map.addLayer({
    id: 'pictures',
    source: 'photos',
    type: 'circle',
    minzoom: 13,
    paint: {
      'circle-radius': 5,
      'circle-color': rideClub?.accent ?? '#55e1c3',
      'circle-stroke-width': 2,
      'circle-stroke-color': rideClub?.base ?? '#10242e',
    },
  });
}
function extendEventBounds(bounds) {
  for (const p of photoPoints) bounds.extend(p);
  for (const rider of riders.values()) bounds.extend(rider.to);
}
function moveRiders(now) {
  liveFrame = null;
  for (const item of riders.values()) {
    if (!item.duration) continue;
    const t = clamp((now - item.start) / item.duration);
    item.marker.setLngLat([mix(item.from.lng, item.to[0], t), mix(item.from.lat, item.to[1], t)]);
    if (t === 1) item.duration = 0;
    else liveFrame ??= requestAnimationFrame(moveRiders);
  }
}
function syncEvent({ positions, photos }) {
  if (photos) {
    photoPoints = photos;
    map
      .getSource('photos')
      .setData({
        type: 'FeatureCollection',
        features: photos.map((coordinates) => ({
          type: 'Feature',
          properties: {},
          geometry: { type: 'Point', coordinates },
        })),
      });
    if (!photos.length) showPhoto(null);
  }
  if (positions) {
    const active = new Set(positions.map((p) => p.id));
    for (const [id, item] of riders) {
      if (!active.has(id)) {
        item.marker.remove();
        riders.delete(id);
      }
    }
    for (const p of positions) {
      let item = riders.get(p.id);
      if (!item) {
        const el = document.createElement('button');
        el.className = 'person';
        el.onclick = (event) => {
          event.stopPropagation();
          const selected = el.classList.contains('selected');
          clearSelection();
          if (!selected) el.classList.add('selected');
        };
        const label = document.createElement('span');
        const badge = document.createElement('b');
        el.append(label, badge);
        const marker = new maplibregl.Marker({ element: el }).setLngLat(p.point).addTo(map);
        item = { marker, label, badge, time: p.time, to: p.point, duration: 0 };
        riders.set(p.id, item);
      }
      if (p.time < item.time) continue;
      item.label.textContent = p.name + '\n' + Math.round(p.speed * 3.6) + ' km/h';
      item.marker.getElement().setAttribute('aria-label', item.label.textContent);
      if (p.image) {
        const img = new Image();
        img.src = 'data:image/png;base64,' + p.image;
        item.badge.replaceWith(img);
        item.badge = img;
      } else if (!p.hasImage || item.badge.tagName === 'B') {
        const badge = document.createElement('b');
        badge.textContent = p.name.slice(0, 1).toUpperCase();
        item.badge.replaceWith(badge);
        item.badge = badge;
      }
      if (item.time === p.time) continue;
      const gap = p.time - item.time;
      item.time = p.time;
      item.start = time();
      item.from = item.marker.getLngLat();
      item.to = p.point;
      item.duration = reduced || gap > 10000 ? 0 : Math.min(1100, gap);
      if (!item.duration) item.marker.setLngLat(item.to);
      else liveFrame ??= requestAnimationFrame(moveRiders);
    }
  }
}
function showPhoto(photo) {
  selectedPhoto?.remove();
  selectedPhoto = null;
  if (!photo) return;
  const el = document.createElement('div');
  el.className = 'photo';
  const placeholder = document.createElement('b');
  placeholder.innerHTML = icon('photo');
  el.append(placeholder);
  if (photo.image) {
    const img = new Image();
    img.onload = () => placeholder.replaceWith(img);
    img.src = 'data:image/png;base64,' + photo.image;
  }
  selectedPhoto = new maplibregl.Marker({ element: el, anchor: 'bottom' }).setLngLat(photo.point).addTo(map);
}
function panPhoto(point) {
  // The marker is anchored at its tip. Keep the thumbnail below the top row.
  const offset = Math.min(48, Math.max(0, $('ride').clientHeight / 2 - 158));
  map.easeTo({ center: point, zoom: 14, offset: [0, -offset], duration: reduced ? 0 : 300 });
}
