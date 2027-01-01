import { clubPalette, finishMatrix, tint } from './club_palette.js';
import { styles, paint } from './club_effects.js';

export { tint };
export const { colorsFor, normalize, changedImages, changes, material } = (() => {
  'use strict';
  const $ = (selector) => document.querySelector(selector);
  const call = (action, data) => window.flutter_inappwebview.callHandler('clubBrand', action, data);
  const slots = {
    logo: ['Logo principal', 'Carré · PNG transparent conseillé', 1],
    darkLogo: ['Logo sombre', 'Variante sur fond sombre', 1],
    compactLogo: ['Logo compact', 'Petit symbole pour l’agenda et les profils · sur les deux fonds', 1],
    cover: ['Bannière du club', 'Accueil et fiche du club · 2:1', 2],
    eventCover: ['Photo des sorties', 'Si aucune photo n’est choisie · 16:9', 16 / 9],
  };
  const paths = {
    back: 'M19 12H5m7-7-7 7 7 7',
    moon: 'M20 14A9 9 0 0 1 10 3a9 9 0 1 0 10 11Z',
    sun: 'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0M12 1v2m0 18v2M1 12h2m18 0h2M4 4l1.5 1.5m13 13L20 20M4 20l1.5-1.5m13-13L20 4',
    photo: 'M3 5h18v14H3ZM3 16l5-5 4 4 4-5 5 6M8 8h.1',
    plus: 'M12 5v14M5 12h14',
    remove: 'M4 7h16M9 4h6M6 7l1 14h10l1-14M10 10v7m4-7v7',
    pen: 'M4 16 17 3l4 4L8 20l-5 1ZM14 6l4 4',
  };
  const fields = ['tagline', 'about', 'website', 'email', 'clubLabel', 'membersLabel', 'meetup'];
  const defaults = { accent: ['#00695f', '#55e1c3'], action: ['#b04416', '#ff9456'] };
  const make = (name, text, cls) => {
    const node = document.createElement(name);
    if (text) node.textContent = text;
    if (cls) node.className = cls;
    return node;
  };
  function icon(name) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    const path = document.createElementNS(svg.namespaceURI, 'path');
    path.setAttribute('d', paths[name]);
    svg.append(path);
    return svg;
  }
  function photo(src) {
    const img = make('img');
    img.alt = '';
    img.src = src;
    return img;
  }
  let club,
    day,
    mobile,
    editing,
    original,
    draft,
    busy = false,
    slot,
    saved = false,
    eventPreview = false;
  function message(text = '', error = false) {
    $('#status').textContent = text;
    $('#status').classList.toggle('error', error);
    if (text) window.scrollTo(0, 0);
  }
  function tones(brand, day) {
    return clubPalette({ accent: tint(brand.accent, day), action: tint(brand.action, day) }, day);
  }
  function colorsFor(brand, day) {
    const { accent, action } = tones(brand, day) || {
      accent: defaults.accent[day ? 0 : 1],
      action: defaults.action[day ? 0 : 1],
    };
    return { accent, action };
  }
  function palette() {
    const root = document.documentElement;
    root.classList.toggle('day', day);
    const colors = tones(draft || {}, day);
    root.classList.toggle('custom', !!colors);
    for (const role of ['accent', 'action', 'base', 'panel', 'ink', 'muted', 'on']) {
      const fallback = defaults[role]?.[day ? 0 : 1];
      root.style.setProperty('--' + role, colors?.[role] || fallback || '');
    }
    for (const mode of ['day', 'night']) {
      const variant = tones(draft || {}, mode === 'day');
      for (const role of ['base', 'accent']) {
        root.style.setProperty('--' + mode + '-' + role, variant?.[role] || '');
      }
    }
    $('#theme').replaceChildren(icon(day ? 'moon' : 'sun'));
    $('#theme').setAttribute('aria-label', day ? 'Aperçu sombre' : 'Aperçu clair');
  }
  function changedImages(before, after) {
    const images = {};
    for (const key of Object.keys(slots)) {
      if (before[key] !== after[key]) images[key] = after[key] || '';
    }
    return images;
  }
  function changes(before, after) {
    const data = { ...after, images: changedImages(before.images, after.images) };
    // Older servers reject unrecognized keys. Omit unchanged settings, but
    // keep the explicit "none" and 0 required to remove or disable an effect.
    if (before.effect === after.effect && before.effectIntensity === after.effectIntensity) {
      delete data.effect;
      delete data.effectIntensity;
    }
    return data;
  }
  function material(brand, day) {
    if (brand.effect === 'none' || brand.effectIntensity === 0) return null;
    const { action } = colorsFor(brand, day);
    return {
      effect: brand.effect,
      intensity: brand.effectIntensity,
      action,
      day,
      custom: !!(brand.accent || brand.action),
    };
  }
  let animation;
  function preview(origin) {
    cancelAnimationFrame(animation);
    const button = editing ? $('#preview-effect') : $('#places');
    if (editing ? $('#colors').hidden : button.hidden) return;
    const canvas = button.querySelector('canvas');
    const design = material(draft, day);
    const animate = !!design && !reducedMotion.matches;
    const chrome = design?.effect === 'chrome';
    const tinted = design && (design.custom || chrome);
    button.classList.toggle('tinted', !!tinted);
    if (tinted) {
      const on = design.custom ? tones(draft, day)?.on : undefined;
      $('#club-tint feColorMatrix').setAttribute('values', finishMatrix(design.action, day, chrome, on));
      canvas.style.opacity = design.intensity / 100;
    } else {
      canvas.style.opacity = '';
    }
    if (editing) {
      $('#effect').value = draft.effect;
      $('#strength').hidden = draft.effect === 'none';
      $('#effectIntensity').value = draft.effectIntensity;
      const percent = draft.effectIntensity + ' %';
      $('#effectIntensity').setAttribute('aria-valuetext', percent);
      $('#strength output').value = percent;
      $('#effect-hint').hidden = !animate;
      button.disabled = !animate;
    }
    canvas.hidden = !design;
    if (!design) return;
    const ctx = canvas.getContext('2d');
    if (!animate || origin === undefined) {
      paint(ctx, design);
      return;
    }
    const start = performance.now();
    const duration = styles[design.effect].duration;
    function tick(now) {
      const t = Math.max(0, now - start) / duration;
      paint(ctx, design, t >= 1 ? 0 : t, origin);
      if (t < 1) animation = requestAnimationFrame(tick);
    }
    animation = requestAnimationFrame(tick);
  }
  function dirty() {
    return (
      !!draft &&
      (Object.keys(draft).some((k) => k !== 'images' && draft[k] !== original[k]) ||
        Object.keys(slots).some((k) => draft.images[k] !== original.images[k]))
    );
  }
  let shownMark, shownBanner, shownCompact;
  function update() {
    palette();
    preview();
    $('#save').disabled = busy || !dirty();
    $('#badge').textContent = editing
      ? eventPreview
        ? 'Photo des sorties'
        : day
          ? 'Aperçu clair'
          : 'Aperçu sombre'
      : draft.clubLabel || 'Mon club';
    const file = draft.images[eventPreview ? 'eventCover' : 'cover'];
    if (shownBanner !== file) {
      $('#banner').style.backgroundImage = file ? 'url("' + file + '")' : '';
      shownBanner = file;
    }
    const mark =
      (!day && draft.images.darkLogo) || draft.images.logo || draft.images.darkLogo || draft.images.compactLogo;
    if (shownMark !== mark || !$('#mark').hasChildNodes()) {
      shownMark = mark;
      $('#mark').replaceChildren(
        mark
          ? photo(mark)
          : club.name
              .split(/\s+/)
              .slice(0, 2)
              .map((w) => w.charAt(0))
              .join('')
              .toUpperCase(),
      );
    }
    const compact = draft.images.compactLogo || mark;
    if (shownCompact !== compact || !$('#compact').hasChildNodes()) {
      $('#compact').replaceChildren(compact ? photo(compact) : '●');
      shownCompact = compact;
    }
    $('#sample-label').textContent = draft.clubLabel || 'Mon club';
    $('h2').textContent = club.name;
    $('#appointment').textContent = draft.meetup;
    $('#appointment').hidden = !draft.meetup;
    $('#motto').textContent = draft.tagline;
    $('#bio').textContent = draft.about;
    $('#details').hidden = !(draft.about || draft.website || draft.email);
    $('#links').replaceChildren();
    for (const key of ['website', 'email']) {
      if (!draft[key]) continue;
      const link = make('button', key === 'email' ? 'Écrire au club' : 'Site du club ↗');
      link.disabled = editing;
      link.onclick = () => call('contact', key);
      $('#links').append(link);
    }
  }
  function confirmAction(title, text, label, action) {
    const dialog = $('#confirm');
    $('#confirm h2').textContent = title;
    $('#confirm p').textContent = text;
    $('#accept').textContent = label;
    $('#accept').onclick = () => {
      dialog.close();
      action();
    };
    dialog.showModal();
  }
  function renderSlots() {
    $('#images').replaceChildren();
    for (const [key, [title, hint]] of Object.entries(slots)) {
      const src = draft.images[key];
      const row = make('div', null, 'slot');
      const pick = make('button');
      const thumb = make('span', null, 'thumb ' + key);
      thumb.append(src ? photo(src) : icon('photo'));
      const caption = make('span', title);
      caption.append(make('small', hint));
      pick.append(thumb, caption, icon(src ? 'pen' : 'plus'));
      pick.setAttribute('aria-label', (src ? 'Modifier ' : 'Ajouter ') + title);
      pick.onclick = () => choose(key);
      row.append(pick);
      if (src) {
        const remove = make('button', null, 'icon');
        remove.append(icon('remove'));
        remove.setAttribute('aria-label', 'Retirer ' + title);
        remove.onclick = () => {
          delete draft.images[key];
          eventPreview = false;
          renderSlots();
          update();
        };
        row.append(remove);
      }
      $('#images').append(row);
    }
    $('#images').append(
      make(
        'p',
        'JPG, PNG ou WebP · 10 Mo max. Les images sont recadrées et optimisées avant l’envoi.',
        'hint',
      ),
    );
  }
  function renderColors() {
    $('#presets').replaceChildren();
    for (const { label, accent, action } of Object.values(styles)) {
      const button = make('button');
      for (const color of Object.values(colorsFor({ accent, action }, day))) {
        const dot = make('i');
        dot.style.backgroundColor = color;
        button.append(dot);
      }
      button.append(make('br'), label);
      button.setAttribute('aria-pressed', String(draft.accent === accent && draft.action === action));
      button.onclick = () => {
        draft.accent = accent;
        draft.action = action;
        renderColors();
        update();
        $('#presets button[aria-pressed="true"]').focus({ preventScroll: true });
      };
      $('#presets').append(button);
    }
    $('#inks').replaceChildren();
    for (const [key, name] of [
      ['accent', 'Accent'],
      ['action', 'Boutons'],
    ]) {
      const row = make('div', null, 'ink');
      const color = make('input'),
        hex = make('input'),
        label = make('label', name);
      color.type = 'color';
      color.id = key;
      label.htmlFor = key;
      hex.type = 'text';
      hex.maxLength = 7;
      hex.setAttribute('aria-label', name + ' en hexadécimal');
      color.value = hex.value = draft[key] || draft.accent || draft.action || defaults[key][day ? 0 : 1];
      function apply(value) {
        draft[key] = value;
        const other = key === 'accent' ? 'action' : 'accent';
        if (!draft[other]) {
          const field = $('#' + other);
          field.value = field.parentNode.querySelector('input[type="text"]').value = value;
        }
        update();
        for (const b of $('#presets').children) b.setAttribute('aria-pressed', 'false');
      }
      color.oninput = () => {
        hex.value = color.value;
        apply(color.value);
      };
      hex.oninput = () => {
        if (/^#[a-f0-9]{6}$/i.test(hex.value)) {
          color.value = hex.value;
          apply(color.value);
        }
      };
      hex.onchange = () => {
        if (!/^#[a-f0-9]{6}$/i.test(hex.value)) hex.value = color.value;
      };
      row.append(color, label, hex);
      $('#inks').append(row);
    }
  }
  function tab(i) {
    const panels = ['#images', '#colors', '#copy'];
    panels.forEach((s, j) => {
      $(s).hidden = i !== j;
      $('nav').children[j].setAttribute('aria-pressed', String(i === j));
    });
    eventPreview = false;
    update();
  }
  function display(edit) {
    editing = edit && club.editable;
    $('h1').textContent = editing ? 'Identité du club' : draft.clubLabel || 'Mon club';
    $('main').hidden = false;
    $('main').classList.toggle('editing', editing);
    $('#places').hidden = editing || !mobile;
    $('#edit').hidden = editing || !club.editable;
    $('#studio').hidden = $('footer').hidden = !editing;
    if (editing) {
      for (const key of fields) {
        const input = $('#' + key);
        input.value = draft[key];
        input.oninput = () => {
          draft[key] = input.value;
          update();
        };
      }
      renderColors();
      renderSlots();
    }
    tab(0);
    window.scrollTo(0, 0);
  }
  function normalize(brand) {
    return {
      revision: brand.revision || 0,
      style: '', // Clear the former style when saving to a 2.9.1 server.
      effect: Object.keys(styles).includes(brand.effect) ? brand.effect : 'none',
      effectIntensity:
        Number.isInteger(brand.effectIntensity) && brand.effectIntensity >= 0 && brand.effectIntensity <= 100
          ? brand.effectIntensity
          : 100,
      ...Object.fromEntries([...fields, 'accent', 'action'].map((k) => [k, brand[k] || ''])),
      images: { ...brand.images },
    };
  }
  const errors = {
    400: 'Vérifiez les champs et le format des images.',
    403: 'Vous n’avez plus accès à ce club.',
    409: 'Une autre personne a modifié le club. Rechargez sa version avant de continuer.',
    413: 'Les fichiers sont trop volumineux.',
  };
  function failure(status) {
    message(errors[status] || 'Impossible de joindre le club. Réessayez.', true);
    $('#reload').hidden = !!draft && status !== 409;
  }
  async function load(edit) {
    if (busy) return;
    busy = true;
    $('#reload').hidden = true;
    message('Ouverture du club…');
    try {
      const result = await call('read');
      if (!result?.brand) {
        failure(result?.status);
        $('#reload').hidden = false;
        return;
      }
      club = result;
      original = normalize(club.brand);
      draft = normalize(original);
      message();
      display(edit);
    } catch {
      failure();
    } finally {
      busy = false;
    }
  }
  async function save() {
    if (busy || !dirty()) return;
    if (
      draft.website.trim() &&
      (!$('#website').validity.valid || !draft.website.trim().startsWith('https://'))
    ) {
      tab(2);
      message('Le site doit commencer par https://', true);
      $('#website').focus();
      return;
    }
    if (!$('#email').validity.valid) {
      tab(2);
      message('Vérifiez l’adresse de contact.', true);
      $('#email').focus();
      return;
    }
    const data = changes(original, draft);
    busy = true;
    $('main').inert = $('footer').inert = true;
    $('#save').textContent = 'Envoi…';
    try {
      const result = await call('save', data);
      if (!Number.isInteger(result?.revision)) {
        failure(result?.status);
        return;
      }
      for (const key of fields) draft[key] = draft[key].trim();
      draft.revision = result.revision;
      original = normalize(draft);
      saved = true;
      $('#reload').hidden = true;
      display(false);
      message('Identité du club enregistrée.');
    } catch {
      failure();
    } finally {
      busy = false;
      $('main').inert = $('footer').inert = false;
      $('#save').textContent = 'Enregistrer';
      update();
    }
  }
  async function choose(key) {
    if (busy) return;
    slot = key;
    if (!mobile) {
      $('#file').value = '';
      $('#file').click();
      return;
    }
    try {
      const src = await call('pick');
      if (src?.error) throw Error();
      if (src) await crop(src);
    } catch {
      message('Image illisible ou trop volumineuse.', true);
    }
  }
  const helpers = { colorsFor, normalize, changedImages, changes, material };
  if (typeof document === 'undefined') return helpers;
  $('#file').onchange = async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    if (file.size > 10485760 || !['image/png', 'image/jpeg', 'image/webp'].includes(file.type)) {
      message('Sélectionnez un JPG, PNG ou WebP de moins de 10 Mo.', true);
      return;
    }
    const url = URL.createObjectURL(file);
    try {
      await crop(url);
    } catch {
      message('Impossible de lire cette image.', true);
    } finally {
      URL.revokeObjectURL(url);
    }
  };
  async function crop(src) {
    const source = photo(src);
    await source.decode();
    const [title, , ratio] = slots[slot],
      canvas = $('#crop canvas'),
      ctx = canvas.getContext('2d');
    const logo = ratio === 1;
    const x = $('#x'),
      y = $('#y'),
      zoom = $('#zoom');
    zoom.value = 1;
    x.value = y.value = 0.5;
    canvas.width = logo ? 512 : 1440;
    canvas.height = canvas.width / ratio;
    let roomX, roomY;
    function draw() {
      const w = source.naturalWidth,
        h = source.naturalHeight;
      const scale = (logo ? Math.min : Math.max)(canvas.width / w, canvas.height / h) * zoom.value;
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      roomX = canvas.width - w * scale;
      roomY = canvas.height - h * scale;
      x.disabled = Math.abs(roomX) < 1;
      y.disabled = Math.abs(roomY) < 1;
      ctx.drawImage(source, roomX * x.value, roomY * y.value, w * scale, h * scale);
    }
    for (const field of [x, y, zoom]) field.oninput = draw;
    draw();
    let drag;
    canvas.onpointerdown = (e) => {
      canvas.setPointerCapture(e.pointerId);
      drag = [e.clientX, e.clientY, +x.value, +y.value];
    };
    canvas.onpointermove = (e) => {
      if (!canvas.hasPointerCapture(e.pointerId)) return;
      const scale = Math.min(canvas.clientWidth / canvas.width, canvas.clientHeight / canvas.height);
      if (!x.disabled) x.value = drag[2] + (e.clientX - drag[0]) / (roomX * scale);
      if (!y.disabled) y.value = drag[3] + (e.clientY - drag[1]) / (roomY * scale);
      draw();
    };
    $('#crop h2').textContent = title;
    $('#apply').onclick = () => {
      let file;
      for (let i = 0; i < 5; i++) {
        file = logo ? canvas.toDataURL('image/png') : canvas.toDataURL('image/jpeg', 0.9 - 0.11 * i);
        if (file.length < 233300) break;
        canvas.width = Math.floor(canvas.width * 0.78);
        canvas.height = Math.round(canvas.width / ratio);
        draw();
      }
      $('#crop').close();
      if (file.length >= 233300) {
        message('Image trop complexe. Choisissez une image plus petite.', true);
        return;
      }
      draft.images[slot] = file;
      eventPreview = slot === 'eventCover';
      if (slot === 'darkLogo') day = false;
      if (slot === 'logo' && draft.images.darkLogo) day = true;
      message();
      renderSlots();
      renderColors();
      update();
    };
    $('#crop').onclose = () => {
      source.removeAttribute('src');
      $('#apply').onclick =
        canvas.onpointerdown =
        canvas.onpointermove =
        x.oninput =
        y.oninput =
        zoom.oninput =
          null;
    };
    $('#crop').showModal();
  }
  function back() {
    if (busy && draft) return;
    const dialog = $('dialog[open]');
    if (dialog) {
      dialog.close();
      return;
    }
    const exit = () => call('close', saved);
    if (dirty())
      confirmAction('Quitter sans enregistrer ?', 'Vos modifications seront perdues.', 'Quitter', exit);
    else exit();
  }
  $('#back').append(icon('back'));
  $('#back').onclick = back;
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  reducedMotion.addEventListener('change', () => {
    if (draft) preview();
  });
  for (const [key, { label, motif }] of Object.entries(styles)) {
    const option = make('option', label + ' · ' + motif);
    option.value = key;
    $('#effect').append(option);
  }
  $('#effect').onchange = (event) => {
    draft.effect = event.target.value;
    $('#save').disabled = busy || !dirty();
    preview(0.5);
  };
  $('#effectIntensity').oninput = (event) => {
    draft.effectIntensity = event.target.valueAsNumber;
    $('#save').disabled = busy || !dirty();
    preview();
  };
  function playEffect(event) {
    const rect = event.currentTarget.getBoundingClientRect();
    const origin = Math.max(0, Math.min(1, (event.clientX - rect.left) / rect.width));
    preview(event.type === 'click' && !event.detail ? 0.5 : origin);
  }
  $('#preview-effect').onclick = playEffect;
  $('#places').onpointerdown = playEffect;
  $('#theme').onclick = () => {
    day = !day;
    palette();
    if (draft) {
      renderColors();
      update();
    }
  };
  $('#cancel').onclick = () => $('#confirm').close();
  $('#discard').onclick = () => $('#crop').close();
  $('#edit').onclick = () => {
    message();
    display(true);
  };
  $('#reload').onclick = () =>
    dirty()
      ? confirmAction(
          'Recharger le club ?',
          'Le brouillon sera remplacé par la dernière version enregistrée.',
          'Recharger',
          () => load(editing),
        )
      : load(editing);
  $('#places').onclick = () => call('places');
  $('#save').onclick = save;
  $('#reset').onclick = () =>
    confirmAction(
      'Revenir à HollyBike ?',
      'Les images, couleurs, effets et textes personnalisés seront retirés après enregistrement. Le nom et les sorties du club seront conservés.',
      'Réinitialiser',
      () => {
        draft = normalize({ revision: original.revision });
        display(true);
        message('Réinitialisation en attente d’enregistrement.');
      },
    );
  Array.from($('nav').children).forEach((button, i) => (button.onclick = () => tab(i)));
  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      back();
    }
  });
  window.clubBack = back;
  window.openClubStudio = (options) => {
    day = options.day;
    mobile = options.mobile;
    editing = options.edit;
    palette();
    load(editing);
    return true;
  };
  return helpers;
})();
