'use strict';

// Official sites share the club's private place and image transport.
// A location is never sent to an external map until the member asks for directions.
Object.assign(paths, {
  club: 'M3 10 12 3l9 7v11H3ZM7 21V11h10v10M7 15h10m-10 3h10',
  star: 'm12 2 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1Z',
  directions: 'm12 2 10 10-10 10L2 12ZM9 15v-4h7m-3-3 3 3-3 3',
  prev: 'm15 6-6 6 6 6',
});

function createClubLocations({
  standalone,
  request,
  alertIn,
  read,
  write,
  locate,
  area,
  focus,
  list,
  confirmAction,
  isHere,
  sites,
  refresh,
}) {
  let canManage = false,
    unavailable = false;
  const primary = () => sites().find((s) => s.primary);
  const home = el('div', 'site-home');
  if (standalone) $('scene').append(home);

  function update(directory) {
    canManage = directory?.canManage === true;
    unavailable = !directory;
    card();
  }

  // Load bytes only for the cover in view, or the selected photo in the gallery.
  function picture(box, item, post = item.cover) {
    box.replaceChildren(icon('club'));
    if (!post) return;
    const image = el('img');
    image.alt = item.name;
    function failed() {
      image.remove();
      if (box.classList.contains('site-image')) {
        const retry = button('Recharger la photo', () => picture(box, item, post));
        box.replaceChildren(retry);
      }
    }
    const watch = new IntersectionObserver((entries, observer) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      observer.disconnect();
      request('photo', { id: item.id, post })
        .then((data) => {
          if (image.isConnected) image.src = 'data:image/jpeg;base64,' + data;
        })
        .catch(failed);
    });
    image.onload = () => {
      box.style.setProperty('--ratio', image.naturalWidth + '/' + image.naturalHeight);
      box.classList.add('has-photo');
    };
    image.onerror = failed;
    box.classList.remove('has-photo');
    box.append(image);
    watch.observe(box);
  }

  function tile(item, summary = false) {
    const row = button('', () => read(item.id), 'site-tile');
    const visual = el('span', 'site-thumb');
    const text = el('span', 'site-name');
    if (item.primary) text.append(el('small', 'site-label', 'Lieu principal'));
    text.append(el('b', '', item.name));
    if (item.address || !summary) text.append(el('small', '', item.address || 'Repère sur la carte'));
    row.append(visual, text, icon('next'));
    picture(visual, item);
    return row;
  }

  function card() {
    if (!standalone) return;
    const main = primary();
    home.replaceChildren();
    if (main) home.append(tile(main, true));
    else if (canManage) home.append(routeButton('Ajouter le lieu principal', 'club', () => create()));
  }
  function shortcut(host, choose) {
    const main = primary();
    if (!main) return;
    const button = routeButton('', 'club', () => choose({ name: main.name, point: main.point }));
    const text = el('span');
    text.append(el('small', '', 'Départ du club'), el('b', '', main.name));
    button.append(text, icon('next'));
    host.append(button);
  }

  function tabs(form, official) {
    const nav = el('div', 'site-tabs');
    for (const [label, selected, go] of [
      ['Lieux du club', official, directory],
      ['Tout voir', !official, () => list()],
    ]) {
      const tab = button(label, go, 'chip');
      tab.setAttribute('aria-pressed', String(selected));
      nav.append(tab);
    }
    form.append(nav);
  }

  function directory() {
    const form = sheet('Adresses du club');
    tabs(form, true);
    const all = sites().sort(
      (a, b) => Number(!!b.primary) - Number(!!a.primary) || a.name.localeCompare(b.name, 'fr'),
    );
    if (unavailable) form.append(el('p', 'note', 'Les lieux du club sont indisponibles pour le moment.'));
    else if (!all.length)
      form.append(
        el(
          'p',
          'note',
          canManage
            ? 'Ajoutez le local ou le rendez-vous habituel. Le premier lieu sera proposé comme départ de vos balades.'
            : 'Votre club n’a pas encore indiqué de lieu de rendez-vous.',
        ),
      );
    for (const item of all) form.append(tile(item));
    if (canManage)
      form.append(
        routeButton(
          all.length ? 'Ajouter un lieu' : 'Ajouter le lieu principal',
          'plus',
          () => create(),
          'copper',
        ),
      );
    const reload = button(unavailable ? 'Réessayer' : 'Actualiser', async () => {
      reload.disabled = true;
      await refresh();
      if (isHere(reload)) directory();
    });
    form.append(reload);
  }

  function add(spot, position) {
    if (!canManage) return spot();
    const form = sheet('Quel type de lieu ?');
    for (const [title, subtitle, glyph, go] of [
      ['Lieu du club', 'Local, atelier ou rendez-vous officiel', 'club', () => create(position)],
      ['Bonne adresse', 'Restaurant, pause ou route à recommander', 'via', spot],
    ]) {
      const choice = routeButton('', glyph, go, 'site-tile');
      const text = el('span', 'site-name');
      text.append(el('b', '', title), el('small', '', subtitle));
      choice.append(text, icon('next'));
      form.append(choice);
    }
  }

  function create(position) {
    if (position) edit(position);
    else locate((place) => edit(place));
  }

  function picker(form, label) {
    const preview = el('img', 'site-preview');
    preview.hidden = true;
    preview.alt = label;
    const tools = el('div', 'row site-pick');
    const select = routeButton('Ajouter une photo', 'photo', choose);
    const remove = button(
      'Retirer la photo',
      () => {
        photo = null;
        remove.hidden = preview.hidden = true;
        preview.removeAttribute('src');
        select.replaceChildren(icon('photo'), 'Ajouter une photo');
      },
      'danger',
    );
    remove.hidden = true;
    tools.append(select);
    form.append(el('b', 'caption', label), preview, tools, remove);
    let photo = null;
    async function choose() {
      const submit = form.querySelector('button[type=submit]');
      select.disabled = remove.disabled = submit.disabled = true;
      try {
        const chosen = await request('pick');
        if (!isHere(preview) || chosen.cancelled) return;
        photo = chosen.photo;
        preview.src = 'data:image/jpeg;base64,' + photo;
        remove.hidden = preview.hidden = false;
        select.replaceChildren(icon('photo'), 'Changer la photo');
      } catch (error) {
        if (isHere(preview)) alertIn(form, error.message);
      } finally {
        select.disabled = remove.disabled = submit.disabled = false;
      }
    }
    return () => photo;
  }

  function edit(value, detail) {
    const form = sheet(detail ? 'Modifier le lieu' : 'Nouveau lieu du club');
    const first = !detail && !primary();
    if (first)
      form.append(
        el(
          'p',
          'site-callout',
          'Ce lieu deviendra le lieu principal du club et un départ rapide pour vos balades.',
        ),
      );
    let point = value.point;
    const name = input(form, 'Nom du lieu', value.address && !detail ? '' : value.name || '');
    name.placeholder = 'Ex. Local des Bauges';
    const addressRow = el('div', 'location-row');
    const address = input(addressRow, 'Adresse', value.address || '');
    address.maxLength = 240;
    address.required = false;
    address.placeholder = 'Facultatif si le repère suffit';
    const results = el('div', 'locations');
    results.setAttribute('aria-live', 'polite');
    const lookup = addressLookup(
      address,
      results,
      (place) => {
        address.value = [place.name, place.area].filter(Boolean).join(' ');
        point = place.point;
        results.replaceChildren();
        update();
      },
      false,
    );
    const find = routeButton('', 'search', lookup);
    find.setAttribute('aria-label', 'Rechercher pour déplacer le repère');
    address.onkeydown = (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        lookup();
      }
    };
    addressRow.append(find);
    form.append(addressRow, results);
    const place = el('div', 'place-tools');
    const coords = el('small');
    const update = () =>
      (coords.textContent = point
        .slice()
        .reverse()
        .map((v) => v.toFixed(5) + '°')
        .join(' · '));
    update();
    address.addEventListener('input', () => {
      coords.textContent = 'Repère inchangé. Lancez une recherche pour le déplacer.';
    });
    const move = routeButton('Déplacer', 'map', () => {
      results.replaceChildren();
      const y = $('sheet').scrollTop;
      pickOnMap((next) => {
        if (next) {
          point = next;
          update();
        }
        $('sheet').showModal();
        $('sheet').scrollTop = y;
      }, point);
    });
    place.append(coords);
    if (loaded) place.append(move);
    form.append(place);
    const hours = input(form, 'Horaires ou rendez-vous (facultatif)', value.hours || '');
    hours.maxLength = 240;
    hours.required = false;
    hours.placeholder = 'Ex. Chaque samedi à 9 h';
    const note = area(form, 'Accès et informations pratiques', detail?.note);
    note.placeholder = 'Entrée, parking moto, point de rassemblement…';
    const photo = detail ? null : picker(form, 'Photo de couverture (facultatif)');
    form.append(el('p', 'note', 'Seuls les membres du club ont accès à ces informations et aux photos.'));
    submit(detail ? 'Enregistrer' : 'Ajouter au club', () => {
      if (!name.value.trim()) {
        name.focus();
        return;
      }
      write(detail, {
        action: detail ? 'update' : 'create',
        place: {
          category: 'club',
          point,
          name: name.value.trim(),
          address: address.value.trim(),
          hours: hours.value.trim(),
          note: note.value.trim(),
        },
        photo: photo?.() || null,
      });
    });
    if (detail) {
      if (value.primary && sites().length > 1)
        form.append(el('p', 'note', 'Pour supprimer ce lieu, choisissez d’abord un autre lieu principal.'));
      else form.append(button('Supprimer ce lieu', () => confirmAction(detail, 'delete'), 'danger'));
      form.append(button('Annuler', () => show(detail)));
    }
  }

  function addPhoto(detail) {
    const form = sheet('Ajouter une photo');
    form.append(el('strong', 'place-text', detail.item.name));
    const photo = picker(form, 'Photo du lieu');
    const caption = area(form, 'Légende (facultatif)');
    form.append(el('p', 'note', 'La photo sera visible par les membres du club.'));
    submit('Ajouter à la galerie', () => {
      if (!photo()) return alertIn(form, 'Choisissez une photo.');
      write(detail, { action: 'post', photo: photo(), comment: caption.value.trim() });
    });
    form.append(button('Annuler', () => show(detail)));
  }

  function promote(detail) {
    const current = primary();
    const form = sheet('Changer le lieu principal ?');
    form.append(
      el('strong', 'place-text', detail.item.name),
      el(
        'p',
        'note',
        'Ce lieu sera proposé au départ des prochaines balades. ' +
          (current ? current.name + ' restera dans les lieux du club. ' : '') +
          'Les parcours existants seront conservés.',
      ),
    );
    submit('Définir comme lieu principal', () =>
      write(detail, { action: 'primary', previousPrimary: current?.id ?? null }),
    );
    form.append(button('Annuler', () => show(detail)));
  }

  function gallery(detail, photos, index = 0) {
    const post = photos[index];
    const form = sheet('Photo ' + (index + 1) + ' sur ' + photos.length);
    const stage = el('div', 'site-image');
    form.append(stage);
    picture(stage, detail.item, post.id);
    const nav = el('div', 'place-tools');
    const step = (delta) => gallery(detail, photos, (index + delta + photos.length) % photos.length);
    if (photos.length > 1) {
      const prev = routeButton('', 'prev', () => step(-1));
      const next = routeButton('', 'next', () => step(1));
      prev.setAttribute('aria-label', 'Photo précédente');
      next.setAttribute('aria-label', 'Photo suivante');
      nav.append(prev, el('b', '', detail.item.cover === post.id ? 'Couverture' : 'Galerie'), next);
      form.append(nav);
      let start;
      stage.ontouchstart = (e) => (start = e.touches[0].clientX);
      stage.ontouchend = (e) => {
        const delta = e.changedTouches[0].clientX - start;
        if (Math.abs(delta) > 50) step(delta < 0 ? 1 : -1);
      };
    }
    if (post.comment) form.append(el('p', 'place-text', post.comment));
    if (detail.editable && detail.item.cover !== post.id)
      form.append(
        routeButton('Choisir comme couverture', 'star', () =>
          write(detail, { action: 'cover', post: post.id }),
        ),
      );
    if (detail.editable)
      form.append(button('Supprimer la photo', () => confirmAction(detail, 'removePost', post.id), 'danger'));
    form.append(button('Retour à la fiche', () => show(detail)));
  }

  function show(detail) {
    const { item, editable } = detail;
    const form = sheet(item.primary ? 'Lieu principal' : 'Lieu du club');
    const photos = detail.posts
      .filter((p) => p.photo)
      .sort((a, b) => Number(b.id === item.cover) - Number(a.id === item.cover));
    if (photos.length) {
      const cover = button('', () => gallery(detail, photos), 'site-cover');
      picture(cover, item);
      const n = el('span', '', photos.length + ' photo' + (photos.length > 1 ? 's' : ''));
      n.prepend(icon('photo'));
      cover.append(n);
      form.append(cover);
    }
    form.append(el('strong', 'site-title', item.name));
    for (const [glyph, text] of [
      ['via', item.address],
      ['clock', item.hours],
    ]) {
      if (!text) continue;
      const line = el('div', 'site-info');
      line.append(icon(glyph), el('span', '', text));
      form.append(line);
    }
    if (detail.note) form.append(el('p', 'place-text site-callout', detail.note));
    if (!standalone) {
      const visit = ClubPlaces.visit(item, doc.stops, plan);
      const full = doc.stops.length >= Roadbook.limits.stops;
      const add = routeButton(
        !visit
          ? 'Déjà dans le roadbook'
          : full
            ? 'Limite de 24 points atteinte'
            : doc.stops.length
              ? 'Ajouter au roadbook'
              : 'Partir de ce lieu',
        'plus',
        () => pointEditor(visit.stop, -1, visit.position),
        'copper',
      );
      add.disabled = !visit || full;
      form.append(add);
    }
    const row = el('div', 'row site-pick');
    const directions = routeButton(
      'Y aller',
      'directions',
      async () => {
        try {
          await request('directions', { point: item.point, name: item.name });
        } catch {
          if (isHere(row)) alertIn(form, 'Itinéraire indisponible sur cet appareil.');
        }
      },
      standalone ? 'copper' : 'soft',
    );
    directions.setAttribute('aria-label', 'Choisir le guidage vers ce lieu');
    directions.title = 'Choisir le guidage';
    row.append(directions);
    if (loaded)
      row.append(
        routeButton('Sur la carte', 'map', () => {
          $('sheet').close();
          focus(item.point);
        }),
      );
    form.append(row);
    if (editable) {
      const manage = el('div', 'row site-pick');
      manage.append(
        routeButton('Modifier', 'edit', () => edit(item, detail)),
        routeButton('Ajouter une photo', 'photo', () => addPhoto(detail)),
      );
      form.append(manage);
      if (!item.primary)
        form.append(routeButton('Définir comme lieu principal', 'star', () => promote(detail)));
    }
    form.append(button('Tous les lieux du club', directory));
  }
  return {
    update,
    primary,
    card,
    shortcut,
    add,
    tabs,
    directory,
    show,
    picker,
    hasCard: () => !!home.childElementCount,
  };
}
