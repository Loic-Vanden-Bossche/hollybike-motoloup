'use strict';

// Dashboard overlays use one observation at a time. The native owner decides
// when to request a fresh manifest. No position or account data is needed.
function bindDriveRadar(map, resize) {
  const box = document.getElementById('radarStatus');
  const label = box.querySelector('b');
  const local = new Intl.DateTimeFormat('fr-FR', {hour:'2-digit', minute:'2-digit'});
  let layer, requested, path;
  function failed(time) {
    if (time !== requested) return;
    requested = null;
    label.textContent = 'Radar indisponible';
    try { layer?.pause(); } catch { /* The map may be closing. */ }
  }
  function loaded(time) {
    if (time !== requested) return;
    label.textContent = 'Radar ' + local.format(time * 1000);
  }
  function busy(value) {
    if (requested == null) return;
    if (value) label.textContent = 'Radar…';
    else loaded(requested);
  }
  window.syncDriveRadar = data => {
    const hidden = data == null;
    const changed = hidden !== box.hidden;
    box.hidden = hidden;
    if (hidden) {
      requested = null;
      layer?.pause();
    } else if (data.failed) {
      failed(requested);
    } else if (data.loading) {
      label.textContent = 'Radar…';
    } else if (requested !== data.time || path !== data.path) {
      requested = data.time;
      path = data.path;
      label.textContent = 'Radar…';
      try {
        layer ??= window.RideRadar.create(map, {loaded, failed, busy});
        // Keep road labels, turn hints and all rider markers above the image.
        layer.frame(requested, .44, path);
      } catch {
        failed(requested);
      }
    }
    if (changed) resize();
  };
}
