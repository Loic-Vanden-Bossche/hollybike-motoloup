// The local player only asks Flutter for opaque keys from the current outing.
const memories = (() => {
  const people = new Map(), media = new Map();
  let enabled = false, requested = false, resume = false, timed = false;
  let bounds, photoBounds, slideTimer;
  let slideshow = false;
  let clock = [], album = [], scenes = [], selected = 0, current = null, shown = [];
  const palette = ['#56e2c4', '#b8a2ff', '#81c4ff', '#ffbc88', '#f9a5c4', '#e3da83'];
  const km = (stop) => dec(stop * total / 1000) + ' km';
  const ask = (key) => {
    if (!media.has(key)) {
      media.set(key, undefined);
      window.rideMemory ? window.rideMemory(key) : console.info('ride-media:' + key);
    }
  };

  let requestedPhoto;
  function focus(key) {
    requestedPhoto = key;
    if (album.length) {
      refreshScenes();
      focusIfAvailable();
    }
  }
  function refreshScenes() {
    scenes = ReplayTimeline.scenes(album, requestedPhoto);
    $('stops').replaceChildren();
    for (const s of scenes) {
      const tick = document.createElement('b');
      tick.style.left = s.stop * 100 + '%';
      $('stops').append(tick);
    }
  }
  function focusIfAvailable() {
    if (!requestedPhoto) return;
    const photo = album.find(p => p.key === requestedPhoto);
    requestedPhoto = null;
    // The server may have removed the location or revoked access since the tap.
    if (photo?.stop == null || !relief) return;
    pause();
    following = true;
    update(photo.stop);
  }
  function init(times) {
    enabled = true;
    timed = !!times;
    if (timed) clock = pts.map((p, i) => [times[i], 0, p[2]]);
  }

  // Measure only on resize or photo changes, never during the frame loop.
  function layout() {
    if (!enabled || !relief) return;
    const controls = $('controls');
    bounds = {
      top: Math.max($('theme').offsetHeight + $('theme').parentElement.offsetTop,
        $('locator') ? $('locator').offsetTop + $('locator').offsetHeight : 0),
      right: controls.offsetLeft + controls.offsetWidth + 12,
      bottom: controls.offsetTop,
    };
    const card = $('moment');
    photoBounds = card.classList.contains('visible') ? {
      left: card.offsetLeft, top: card.offsetTop,
      right: card.offsetLeft + card.offsetWidth, bottom: card.offsetTop + card.offsetHeight,
    } : null;
  }

  function mode(active) {
    if (!enabled) return;
    if (active && !requested) {
      requested = true;
      window.rideMemory ? window.rideMemory() : console.info('ride-immersion');
    }
    $('companions').hidden = $('stops').hidden = !active;
    $('memories').hidden = !active || (!people.size && !album.length && $('preparing').hidden);
    if (!active) {
      current = null;
      $('moment').hidden = true;
      $('moment').classList.remove('visible');
    }
  }

  function sync(data) {
    if (!enabled) return;
    if (data.key) {
      media.set(data.key, data.image ? 'data:image/jpeg;base64,' + data.image : null);
      if (data.key.startsWith('a')) {
        const person = people.get(Number(data.key.slice(1)));
        for (const badge of [person?.pin, person?.row]) {
          if (badge) face(badge, person);
        }
      } else {
        if (current && album[current.index].key === data.key) postcard();
        if ($('viewer').open && album[selected].key === data.key) showImage();
        // Keep only a small window of full-sized images.
        const recent = [...media.keys()].filter((k) => k.startsWith('p') && media.get(k) !== undefined);
        while (recent.length > 4) {
          const key = recent.shift();
          if (key !== album[selected]?.key && key !== album[current?.index]?.key) media.delete(key);
        }
      }
      return;
    }
    if (data.loaded || data.photos || data.people) $('preparing').hidden = true;
    if (data.photos) {
      album = data.photos.sort((a, b) => (a.stop ?? 2) - (b.stop ?? 2));
      refreshScenes();
      count('album', album.length, 'photo');
      focusIfAvailable();
    }
    if (data.people) {
      for (const person of data.people) {
        const slot = people.size % palette.length;
        person.color = `var(--companion-${slot}, ${palette[slot]})`;
        people.set(person.id, person);
      }
      count('group', people.size, 'participant');
    }
    if (data.path) {
      const person = people.get(data.id);
      person.loading = false;
      if (data.path.length) {
        person.path = data.path;
        if (!timed && !clock.length) clock = ReplayTimeline.match(pts, person.path);
        if (person.deferred || shown.length < 6) toggle(person);
      }
      person.deferred = false;
    }
    if ($('crew').open) roster();
    mode(relief);
    if (relief && lastPoint) rider();
  }

  function count(id, size, label) {
    const button = $(id);
    button.hidden = !size;
    button.querySelector('span').textContent = size;
    button.setAttribute('aria-label', size + ' ' + label + (size > 1 ? 's' : ''));
  }

  function face(node, person) {
    const image = media.get('a' + person.id);
    node.style.setProperty('--tone', person.color);
    node.textContent = image ? '' : Array.from(person.name.trim())[0]?.toUpperCase() || '•';
    if (image) node.style.backgroundImage = 'url(' + image + ')';
  }

  function hide(person) {
    shown = shown.filter((p) => p !== person);
    person.marker.remove();
    person.marker = person.pin = null;
  }

  function toggle(person) {
    if (person.marker) return hide(person);
    if (shown.length === 6) hide(shown[0]);
    const marker = document.createElement('div');
    marker.className = 'companion';
    marker.style.setProperty('--tone', person.color);
    person.marker = marker;
    person.angle = undefined;
    person.pin = document.createElement('b');
    person.pin.className = 'face';
    face(person.pin, person);
    if (person.avatar) ask('a' + person.id);
    marker.append(person.pin);
    $('companions').append(marker);
    shown.push(person);
  }

  function roster() {
    $('syncInfo').textContent = timed
      ? 'Positions enregistrées · jusqu’à 6 compagnons à l’écran'
      : clock.length
        ? 'Heures estimées depuis une trace du groupe · 6 compagnons maximum'
        : 'Les positions apparaissent si une trace datée correspond au parcours.';
    watch.disconnect();
    const list = $('roster');
    list.replaceChildren();
    const stamp = ReplayTimeline.timestamp(clock, fraction * total, total);
    for (const p of people.values()) {
      const row = document.createElement('button');
      row.disabled = !p.path && (!p.deferred || p.loading);
      const badge = document.createElement('b');
      badge.className = 'face';
      p.row = badge;
      face(badge, p);
      if (p.avatar && !media.has('a' + p.id)) watch.observe(badge);
      badge.dataset.id = p.id;
      const name = document.createElement('span');
      name.textContent = p.name;
      const note = document.createElement('small');
      note.textContent = p.main ? 'Trajet en lecture' : p.loading ? 'Chargement…' : p.deferred ? 'Afficher la trace' : !p.path
        ? 'Sans trace datée sur cette étape'
        : ReplayTimeline.position(p.path, stamp) ? 'Position disponible' : 'Hors de ce passage';
      name.append(note);
      row.append(badge, name);
      if (p.path || p.deferred) {
        const check = document.createElement('i');
        row.setAttribute('aria-pressed', !!p.marker);
        check.textContent = p.marker ? '✓' : '+';
        row.append(check);
        row.onclick = () => {
          if (p.deferred) {
            p.loading = true;
            window.rideMemory ? window.rideMemory('t' + p.id) : console.info('ride-media:t' + p.id);
          } else {
            toggle(p);
          }
          roster();
          rider();
          list.children[[...people.values()].indexOf(p)].focus({ preventScroll: true });
        };
      }
      list.append(row);
    }
  }

  const watch = new IntersectionObserver((items) => {
    for (const item of items) {
      if (item.isIntersecting) {
        ask('a' + item.target.dataset.id);
        watch.unobserve(item.target);
      }
    }
  });

  function paint(x, y) {
    if (!enabled || !bounds) return;
    const stamp = ReplayTimeline.timestamp(clock, fraction * total, total);
    // Keep an exact GPS dot with a leader line to each offset portrait.
    const occupied = [{ x, y }];
    for (const person of shown) {
      const pt = ReplayTimeline.position(person.path, stamp);
      person.marker.hidden = !pt;
      if (!pt) continue;
      const projected = onPlane(pt);
      if (view?.obscured(projected)) {
        person.marker.hidden = true;
        continue;
      }
      const point = screen(projected);
      const angle = ReplayTimeline.badgeAngle(point, person.angle ?? -Math.PI / 2, occupied, photoBounds, bounds);
      person.marker.style.transform = 'translate3d(' + point.x + 'px,' + point.y + 'px,0)';
      if (angle !== person.angle) {
        person.angle = angle;
        person.marker.classList.toggle('dotOnly', angle == null);
        if (angle != null) person.marker.style.setProperty('--angle', angle + 'rad');
      }
    }
    const scene = scenes.find((s) => fraction >= s.stop - 0.018 && fraction <= s.stop + 0.031);
    const upcoming = scenes.find((s) => s.stop > fraction + 0.018 && s.stop < fraction + 0.13);
    if (upcoming) ask(album[upcoming.index].key);
    if (scene !== current) {
      current = scene;
      if (scene) ask(album[scene.index].key);
      postcard();
    }
  }

  function postcard() {
    const src = current && media.get(album[current.index].key);
    const button = $('moment');
    if (!src) {
      button.classList.remove('visible');
      button.disabled = true;
      photoBounds = null;
      return;
    }
    const image = new Image();
    const scene = current;
    image.alt = '';
    image.onload = () => {
      if (scene !== current || !relief) return;
      $('momentImage').replaceChildren(image);
      $('momentLabel').textContent = km(scene.stop) + (scene.count > 1 ? '  ·  +' + (scene.count - 1) : '');
      button.hidden = button.disabled = false;
      button.classList.add('visible');
      layout();
      rider();
    };
    image.src = src;
  }

  function open(dialog) {
    resume = playing;
    pause();
    dialog.showModal();
    console.info('ride-viewer-open');
  }

  function close() {
    if ($('viewer').open) $('viewer').close();
    if ($('crew').open) $('crew').close();
  }

  for (const id of ['crew', 'viewer']) {
    $(id).onclose = () => {
      setSlideshow(false);
      console.info('ride-viewer-closed');
      watch.disconnect();
      $('frame').replaceChildren();
      if (resume && !document.hidden && fraction < 1) start();
      resume = false;
    };
  }
  function suspend() {
    resume = false;
    setSlideshow(false);
  }
  document.addEventListener('visibilitychange', () => { if (document.hidden) suspend(); });
  $('group').onclick = () => {
    open($('crew'));
    roster();
  };
  $('closeGroup').onclick = $('closePhoto').onclick = close;
  $('moment').onclick = () => show(current.index);
  $('album').onclick = () => show(current?.index ?? selected);

  function show(index) {
    if (!$('viewer').open) open($('viewer'));
    selected = (index + album.length) % album.length;
    const photo = album[selected];
    $('counter').textContent = (selected + 1) + ' / ' + album.length;
    $('passage').disabled = photo.stop == null;
    $('passage').textContent = photo.stop == null ? 'Album de la sortie' : 'Revivre à ' + km(photo.stop);
    $('prev').hidden = $('next').hidden = $('slideshow').hidden = album.length < 2;
    ask(photo.key);
    showImage();
    if (album.length > 1) ask(album[(selected + 1) % album.length].key);
  }

  function setSlideshow(active) {
    clearTimeout(slideTimer);
    $('slideProgress').getAnimations().forEach((a) => a.cancel());
    slideshow = active;
    $('slideshow').innerHTML = icon(active ? 'pause' : 'play');
    $('slideshow').setAttribute('aria-label', active ? 'Suspendre le diaporama' : 'Lire le diaporama');
    $('viewer').classList.toggle('sliding', active);
    if (active) scheduleSlide();
  }

  function scheduleSlide() {
    clearTimeout(slideTimer);
    if (!slideshow || !$('viewer').open || !$('frame').lastChild?.naturalWidth) return;
    if (!reduced) {
      $('slideProgress').animate([{transform: 'scaleX(0)'}, {transform: 'scaleX(1)'}], 4800);
    }
    slideTimer = setTimeout(() => {
      if (selected === album.length - 1) setSlideshow(false);
      else show(selected + 1);
    }, 4800);
  }

  $('slideshow').onclick = () => {
    if (!slideshow && selected === album.length - 1) show(0);
    setSlideshow(!slideshow);
  };

  function showImage() {
    clearTimeout(slideTimer);
    $('slideProgress').getAnimations().forEach((a) => a.cancel());
    const source = media.get(album[selected].key);
    $('frame').replaceChildren();
    $('retry').hidden = source !== null;
    $('frame').classList.toggle('pending', source === undefined);
    if (!source) {
      if (source === null) setSlideshow(false);
      return;
    }
    const image = new Image();
    image.alt = 'Photo ' + (selected + 1) + ' de la sortie';
    image.onload = scheduleSlide;
    image.src = source;
    const backdrop = image.cloneNode();
    backdrop.alt = '';
    $('frame').append(backdrop, image);
  }

  $('retry').onclick = () => {
    media.delete(album[selected].key);
    show(selected);
  };
  $('passage').onclick = () => {
    following = true;
    update(album[selected].stop);
    resume = !reduced;
    close();
  };
  $('prev').onclick = () => show(selected - 1);
  $('next').onclick = () => show(selected + 1);
  $('viewer').onkeydown = (e) => {
    if (e.key === 'ArrowRight') show(selected + 1);
    if (e.key === 'ArrowLeft') show(selected - 1);
  };
  let touch;
  $('frame').onpointerdown = (e) => { touch = e.clientX; };
  $('frame').onpointerup = (e) => {
    if (touch != null && Math.abs(e.clientX - touch) > 42) show(selected + (touch > e.clientX ? 1 : -1));
    touch = null;
  };
  return { init, focus, mode, layout, paint, sync, close, suspend, duration: () => (current && !reduced ? 78000 : 44000) };
})();
function replayPhoto(key) {
  interacted = true;
  mode(true);
  memories.focus(key);
}
function syncMemories(data) { memories.sync(data); }
function closeViewer() { memories.close(); }
function suspendRide() {
  pause();
  memories.suspend();
}
