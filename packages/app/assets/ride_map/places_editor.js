'use strict';

Object.assign(paths, {
  water: 'M12 2C7 9 5 11 5 15a7 7 0 1 0 14 0C19 11 17 9 12 2Z',
  pump: 'M6 3H18M12 3V8M9 8H15V20H9ZM5 21H19M15 17C21 17 21 9 20 7',
  shelter: 'M2 12 12 3 22 12M5 10V21H19V10',
  charging: 'M14 2 4 14H11L10 22 20 10H13Z',
  parking: 'M8 21V3h5a5 5 0 0 1 0 10H8',
  picnic: 'M5 8h14M3 15h18M10 8l-5 13m9-13 5 13',
  stay: 'M3 21V9l9-7 9 7v12ZM7 21V11h10v10M7 15h10m-10 3h10',
  workshop: 'M13 11a6 6 0 0 1 7-8l-4 4 2 2 4-4a6 6 0 0 1-7 8l-8 8a3 3 0 0 1-4-4Z',
  road: 'M4 21 9 3h6l5 18M12 5v2m0 4v2m0 4v4',
  photo: 'M3 6h4l2-3h6l2 3h4v14H3ZM16 13a4 4 0 1 1-8 0 4 4 0 1 1 8 0Z',
});

function createClubPlaces(standalone) {
  const { categories } = ClubPlaces;
  const date = (value) =>
    new Date(value).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short', year: 'numeric' });
  const checked = (item) => (item.verified ? 'Vérifiée le ' + date(item.verified) : 'À vérifier');
  const markers = new Map();
  let items = [],
    entries = [],
    indexedPlan,
    indexedItems,
    category = '',
    query = '',
    nearby = true,
    picking = null;
  let loading = false,
    failure = '',
    listVersion = 0,
    observer,
    pending;
  const isHere = (node) => $('sheet').open && node.isConnected;
  const locations = createClubLocations({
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
    sites: () => items.filter((item) => item.category === 'club'),
    refresh: () => (pending = refresh()),
  });
  const addressButton = $('addresses');
  $('book').classList.add('with-club');
  $('clubTools').hidden = false;
  addressButton.onclick = () => list();
  $('newPlace').hidden = !standalone;
  $('newPlace').onclick = () => locations.add(() => locate());
  $('cancelPick').onclick = cancel;
  if (standalone) {
    $('book').classList.add('places-only', 'large');
    $('title').querySelector('small').textContent = 'MON CLUB';
    $('title').querySelector('span').textContent = 'Lieux et adresses';
    $('title').onclick = fitPlaces;
    $('title').setAttribute('aria-label', 'Recentrer sur les bonnes adresses');
    $('search').onclick = () => list(true);
    $('search').setAttribute('aria-label', 'Rechercher une bonne adresse');
    $('noMap').textContent = 'Fond de carte indisponible. Les adresses restent accessibles dans la liste.';
  }
  $('sheet').addEventListener('close', () => {
    if ($('sheet').open) return;
    observer?.disconnect();
    refreshList = null;
  });
  async function request(op, data = {}) {
    const value = await action('places', { op, ...data });
    if (!value || value.error) throw new Error(value?.error || 'Service indisponible. Réessayez.');
    return value;
  }

  async function refresh() {
    const version = ++listVersion;
    loading = true;
    failure = '';
    try {
      const [spots, sites] = await Promise.allSettled([
        ClubPlaces.load((after) => request('list', { after })),
        request('locations'),
      ]);
      if (version !== listVersion) return;
      if (spots.status === 'rejected') failure = spots.reason.message;
      const directory =
        sites.status === 'fulfilled' && Array.isArray(sites.value.locations) ? sites.value : null;
      items = [...(directory?.locations || []), ...(spots.status === 'fulfilled' ? spots.value : [])];
      locations.update(directory);
      if (standalone && !picking && !$('sheet').open) {
        fitPlaces();
      }
    } catch (error) {
      failure = error.message;
    } finally {
      if (version === listVersion) {
        loading = false;
        render(true);
      }
    }
  }

  function fitPlaces() {
    if (!loaded || !items.length || picking) return;
    const margin = Math.min(100, $('scene').clientHeight * 0.32);
    map.fitBounds(
      items.reduce((bounds, item) => bounds.extend(item.point), new maplibregl.LngLatBounds()),
      {
        padding: {
          left: 42,
          right: 42,
          top: margin,
          bottom: locations.primary() ? Math.min(210, $('scene').clientHeight * 0.42) : margin,
        },
        maxZoom: 14,
        duration: animate(520),
      },
    );
  }
  function focus(point) {
    if (loaded) map.easeTo({ center: point, zoom: Math.max(map.getZoom(), 14), duration: animate(480) });
  }
  function badge(category) {
    const node = el('span', 'place-badge');
    node.style.setProperty('--tone', 'var(--' + categories[category].color + ')');
    node.append(icon(category));
    return node;
  }
  function resultRow({ item, match }) {
    const row = button('', () => read(item.id), 'place-result');
    const text = el('span');
    text.append(el('b', '', item.name), el('small', '', categories[item.category].label));
    if (item.category === 'club') {
      text.lastElementChild.textContent = item.primary ? 'Lieu principal' : 'Lieu du club';
      if (item.address) text.append(el('small', '', item.address));
      row.append(badge(item.category), text, icon('next'));
      return row;
    }
    const extra = el('small', item.verified ? 'confirmed' : '', checked(item));
    if (match) extra.append(' · ' + km(match.d) + ' du tracé');
    text.append(extra);
    row.append(badge(item.category), text, icon('next'));
    return row;
  }

  let visible = [],
    refreshList;
  // Re-project onto the road only when it changes, never during a camera animation.
  function render(force = false) {
    if (flight) return;
    const changedRoute = indexedPlan !== plan;
    const changed = changedRoute || indexedItems !== items;
    if (changed) {
      entries = ClubPlaces.along(items, plan);
      indexedPlan = plan;
      indexedItems = items;
    }
    if (changed || force) {
      visible = ClubPlaces.filter(entries, category, query, plan && nearby)
        .filter(({item}) => !isCycle() || item.category !== 'fuel');
      const hint = $('clubHint');
      hint.hidden = !standalone || loading || visible.length > 0 || locations.hasCard();
      hint.textContent =
        failure ||
        (!items.length
          ? 'Partagez la première adresse de votre club.'
          : 'Aucun résultat. Modifiez les filtres dans la liste.');
      const label = standalone ? 'Liste' : 'Club';
      addressButton.replaceChildren(icon('via'), label + (visible.length ? ' · ' + visible.length : ''));
      addressButton.classList.toggle('filtered', !!(category || query));
    }
    if (changedRoute && !force) refreshList?.();
    const keys = new Set();
    if (loaded && !picking) {
      const scene = $('scene');
      // Itinerary pins take priority. Nearby suggestions remain in the club list
      // and become visible on the map when zoomed in far enough.
      const stops = standalone ? [] : doc.stops.map((stop) => map.project(stop.point));
      for (const group of ClubPlaces.clusters(
        visible,
        (p) => map.project(p),
        scene.clientWidth,
        scene.clientHeight,
      )) {
        const { item } = group[0];
        const point = map.project(item.point);
        if (stops.some((stop) => point.dist(stop) < 44)) continue;
        const key = group.map((e) => e.item.id).join(',');
        keys.add(key);
        if (markers.has(key) && !changed) continue;
        markers.get(key)?.remove();
        const node = button(
          '',
          (event) => {
            event.stopPropagation();
            if (working || flight) return;
            if (group.length === 1) return read(item.id);
            const form = sheet(group.length + ' adresses ici');
            for (const entry of group) form.append(resultRow(entry));
          },
          'club-marker',
        );
        if (group.some((entry) => entry.item.primary)) node.classList.add('main-site');
        node.setAttribute('aria-label', group.length > 1 ? group.length + ' adresses' : item.name);
        node.append(group.length > 1 ? el('span', 'place-badge', group.length) : badge(item.category));
        markers.set(key, new maplibregl.Marker({ element: node }).setLngLat(item.point).addTo(map));
      }
    }
    for (const [key, marker] of markers)
      if (!keys.has(key)) {
        marker.remove();
        markers.delete(key);
      }
  }

  function selectCategory(initial, all = false) {
    const select = el('select');
    select.setAttribute('aria-label', 'Catégorie');
    if (all) select.add(new Option('Toutes les catégories', ''));
    for (const [key, info] of Object.entries(categories))
      if ((key !== 'club' || all) && !(isCycle() && key === 'fuel')) select.add(new Option(info.label, key));
    select.value = initial;
    return select;
  }

  function list(focusSearch = false) {
    if (working) return;
    observer?.disconnect();
    const form = sheet('Adresses du club');
    locations.tabs(form, false);
    const tools = el('div', 'place-tools');
    const searchBox = el('input');
    searchBox.type = 'search';
    searchBox.placeholder = 'Nom ou adresse';
    searchBox.setAttribute('aria-label', searchBox.placeholder);
    searchBox.value = query;
    const select = selectCategory(category, true);
    const add = button('Ajouter', () => locations.add(() => locate()), 'copper');
    add.prepend(icon('plus'));
    tools.append(searchBox, add);
    form.append(tools, select);
    const filters = el('div');
    form.append(filters);
    choices(filters, { near: 'À moins de 5 km', all: 'Tout le club' }, nearby ? 'near' : 'all', (key) => {
      nearby = key === 'near';
      update();
    });
    filters.hidden = !plan;
    const output = el('div', 'place-results');
    form.append(output);
    function update() {
      category = select.value;
      query = searchBox.value;
      render(true);
      output.replaceChildren();
      if (loading) {
        output.append(el('p', 'note', 'Chargement des adresses…'));
        return;
      }
      if (category || query)
        output.append(
          button(
            'Effacer les filtres',
            () => {
              select.value = searchBox.value = '';
              update();
            },
            'soft place-reset',
          ),
        );
      if (failure) output.append(el('p', 'danger', failure));
      if (!visible.length && !failure) {
        output.append(
          el(
            'p',
            'note',
            !items.length
              ? 'Votre club n’a pas encore partagé d’adresse.'
              : 'Aucune adresse avec ces filtres.',
          ),
        );
      }
      if (visible.length && plan)
        output.append(el('p', 'note', 'Écart au tracé à vol d’oiseau. Le trajet est recalculé après ajout.'));
      const results = visible;
      let offset = 0;
      function more() {
        const slice = results.slice(offset, offset + 30);
        for (const entry of slice) output.append(resultRow(entry));
        offset += slice.length;
        if (offset < results.length) {
          const next = button('Voir plus', () => {
            next.remove();
            more();
          });
          output.append(next);
        }
      }
      more();
      const reload = button(failure ? 'Réessayer' : 'Actualiser', async () => {
        pending = refresh();
        update();
        await pending;
        if (isHere(output)) update();
      });
      output.append(reload);
    }
    refreshList = () => {
      if (!isHere(output)) return;
      filters.hidden = !plan;
      update();
    };
    searchBox.oninput = select.onchange = update;
    update();
    if (loading)
      pending.then(() => {
        if (isHere(output)) update();
      });
    if (focusSearch) searchBox.focus();
  }

  function cancel() {
    if (!picking) return false;
    picking = null;
    $('cancelPick').hidden = true;
    $('book').classList.remove('picking');
    render();
    return true;
  }
  function pick(point) {
    if (!picking && !standalone) return false;
    const callback = picking;
    cancel();
    if (callback) callback({ point });
    else locations.add(() => editor({ point }), { point });
    return true;
  }
  function locate(onPick = editor) {
    search(onPick);
    if (loaded) {
      const onMap = button('Placer sur la carte', () => {
        $('sheet').close();
        picking = onPick;
        $('cancelPick').hidden = false;
        $('book').classList.add('picking');
        render();
      });
      onMap.prepend(icon('via'));
      $('form').prepend(onMap);
    }
  }

  function area(form, label, value = '') {
    const wrap = el('label', '', label);
    const field = el('textarea', 'place-note');
    field.maxLength = 600;
    field.rows = 3;
    field.value = value;
    wrap.append(field);
    form.append(wrap);
    return field;
  }

  function editor(value, detail) {
    observer?.disconnect();
    const form = sheet(detail ? 'Modifier l’adresse' : 'Nouvelle adresse');
    const name = input(form, 'Nom', value.name || '');
    name.placeholder = 'Ex. Belvédère du Revard';
    const category = selectCategory(value.category || 'view');
    const label = el('label', '', 'Catégorie');
    const tip = el('small', '', 'Placez le repère sur la route à emprunter. Il servira de point de passage.');
    category.onchange = () => (tip.hidden = category.value !== 'road');
    category.onchange();
    label.append(category, tip);
    form.append(label);
    const note = area(form, 'Conseil pour le club (facultatif)', value.note);
    note.placeholder = 'Accès, capacité d’accueil, réservation…';
    const position = el(
      'p',
      'note',
      value.point
        .slice()
        .reverse()
        .map((v) => v.toFixed(5) + '°')
        .join(' · '),
    );
    const fields = () => ({
      name: name.value.trim(),
      category: category.value,
      point: value.point,
      note: note.value.trim(),
    });
    const relocate = button('Déplacer', () => locate(({ point }) => editor({ ...fields(), point }, detail)));
    const row = el('div', 'place-tools');
    row.append(position, relocate);
    form.append(
      row,
      el(
        'p',
        'note',
        detail
          ? 'Une modification remet la fiche à vérifier.'
          : 'Votre nom et le lieu seront visibles par les membres du club.',
      ),
    );
    submit(detail ? 'Enregistrer' : 'Partager au club', () => {
      if (!name.value.trim()) {
        name.focus();
        return;
      }
      write(detail, { action: detail ? 'update' : 'create', place: fields() });
    });
    if (detail) form.append(button('Supprimer l’adresse', () => confirmAction(detail, 'delete'), 'danger'));
  }

  function alertIn(node, message) {
    const warning = el('p', 'note place-error', message);
    warning.setAttribute('role', 'alert');
    node.querySelector('.place-error')?.remove();
    node.prepend(warning);
    warning.scrollIntoView({ block: 'nearest' });
  }
  async function write(detail, change) {
    const form = $('form');
    if (form.querySelector('[aria-busy]')) return;
    if (detail) Object.assign(change, { id: detail.item.id, revision: detail.revision });
    const status = el('p', 'note', 'Enregistrement…');
    status.setAttribute('aria-busy', 'true');
    form.append(status);
    const controls = form.querySelectorAll('button:enabled,input:enabled,textarea:enabled,select:enabled');
    controls.forEach((n) => (n.disabled = true));
    try {
      const updated = await request('write', { change });
      ++listVersion;
      loading = false;
      items = ClubPlaces.replace(items, change.id, updated.deleted ? null : updated.item);
      const site = (detail?.item || updated.item)?.category === 'club';
      if (site) locations.card();
      if (change.action === 'create' || change.action === 'update') {
        category = query = '';
        if (plan && !ClubPlaces.along([updated.item], plan)[0].match) nearby = false;
        focus(updated.item.point);
      }
      render(true);
      if (!isHere(status)) return;
      if (updated.deleted) {
        if (site) locations.directory();
        else list();
      } else show(updated);
    } catch (error) {
      if (isHere(status)) alertIn(form, error.message);
    } finally {
      status.remove();
      controls.forEach((n) => (n.disabled = false));
    }
  }

  function confirmAction(detail, type, post) {
    observer?.disconnect();
    const verify = type === 'verify';
    const site = detail.item.category === 'club';
    const form = sheet(
      site
        ? post
          ? 'Retirer la photo ?'
          : 'Supprimer le lieu ?'
        : verify
          ? 'Adresse vérifiée ?'
          : post
            ? 'Retirer cette contribution ?'
            : 'Supprimer cette adresse ?',
    );
    form.append(
      el('strong', 'place-text', detail.item.name),
      el(
        'p',
        'note',
        verify
          ? 'Confirmez après votre passage. Votre nom et la date seront visibles sur la fiche.'
          : post
            ? site
              ? 'Cette photo et sa légende seront supprimées pour le club.'
              : 'Le commentaire et sa photo seront retirés.'
            : 'Les commentaires et les photos seront aussi supprimés.',
      ),
    );
    submit(verify ? 'Je confirme mon passage' : 'Supprimer', () => write(detail, { action: type, post }));
    form.append(button('Annuler', () => show(detail)));
  }

  async function read(id) {
    observer?.disconnect();
    const form = sheet('Bonne adresse');
    const status = el('p', 'note', 'Ouverture de la fiche…');
    form.append(status);
    try {
      const detail = await request('read', { id });
      if (isHere(status)) show(detail);
    } catch (error) {
      if (isHere(status))
        form.replaceChildren(
          el('p', 'note', error.message),
          button('Réessayer', () => read(id)),
          button('Retour à la liste', () => list()),
        );
    }
  }

  function contribute(detail) {
    observer?.disconnect();
    const form = sheet('Partager un avis');
    form.append(el('strong', 'place-text', detail.item.name));
    const text = area(form, 'Commentaire');
    text.placeholder = 'Votre conseil après le passage…';
    const photo = locations.picker(form, 'Photo (facultatif)');
    form.append(el('p', 'note', 'Votre avis et votre photo seront visibles par le club.'));
    submit('Publier', () => {
      if (!photo() && !text.value.trim()) {
        alertIn(form, 'Ajoutez un commentaire ou une photo.');
        text.focus();
        return;
      }
      write(detail, { action: 'post', comment: text.value.trim(), photo: photo() });
    });
    form.append(button('Retour à la fiche', () => show(detail)));
  }

  function show(detail) {
    if (detail.item.category === 'club') return locations.show(detail);
    const { item, posts } = detail;
    const form = sheet(categories[item.category].label);
    const hero = el('div', 'place-hero');
    const description = el('div');
    description.append(
      el('strong', 'place-text', item.name),
      el('small', '', detail.author ? 'Proposée par ' + detail.author : 'Proposée par le club'),
    );
    hero.append(badge(item.category), description);
    form.append(hero);
    if (detail.note) form.append(el('p', 'place-text', detail.note));
    if (!standalone) {
      const visit = ClubPlaces.visit(item, doc.stops, plan);
      const full = doc.stops.length >= Roadbook.limits.stops;
      const add = button(
        !visit ? 'Déjà dans le roadbook' : full ? 'Limite de 24 points atteinte' : 'Ajouter au roadbook',
        () => {
          observer?.disconnect();
          pointEditor(visit.stop, -1, visit.position);
        },
        'copper',
      );
      add.disabled = !visit || full;
      if (!add.disabled) add.prepend(icon('plus'));
      form.append(add);
    }
    const row = el('div', 'row');
    const directions = button('Y aller', async () => {
      try {
        await request('directions', { point: item.point, name: item.name });
      } catch {
        if (isHere(row)) alertIn(form, 'Itinéraire indisponible sur cet appareil.');
      }
    });
    directions.prepend(icon('directions'));
    row.append(directions);
    if (typeof window.onAddToCollection === 'function') {
      row.append(button('Ajouter à une collection', () => window.onAddToCollection(item)));
    }
    if (loaded) {
      const locate = button('Voir sur la carte', () => {
        $('sheet').close();
        focus(item.point);
      });
      locate.prepend(icon('via'));
      row.append(locate);
    }
    if (detail.editable) row.append(button('Modifier', () => editor({ ...item, note: detail.note }, detail)));
    if (row.children.length) form.append(row);
    const verify = button('', () => confirmAction(detail, 'verify'), 'place-check');
    const status = el('span');
    status.append(
      el('b', item.verified ? 'confirmed' : '', checked(item)),
      el(
        'small',
        '',
        detail.verifier ? 'Par ' + detail.verifier + ' · Confirmer mon passage' : 'Confirmer mon passage',
      ),
    );
    verify.classList.toggle('pending', !item.verified);
    verify.append(icon(item.verified ? 'check' : 'via'), status, icon('next'));
    form.append(verify);
    const actions = el('div', 'place-tools');
    const reply = button('Contribuer', () => contribute(detail), 'soft confirmed');
    reply.prepend(icon('photo'));
    actions.append(el('strong', '', 'Avis du club · ' + posts.length), reply);
    form.append(actions);
    if (!posts.length) form.append(el('p', 'note', 'Partagez le premier conseil ou une photo de ce lieu.'));
    observer?.disconnect();
    observer = new IntersectionObserver(
      (changes, watch) => {
        for (const entry of changes) {
          if (!entry.isIntersecting) continue;
          watch.unobserve(entry.target);
          loadPhoto(entry.target);
        }
      },
      { root: $('sheet') },
    );
    async function loadPhoto(image) {
      if (!isHere(image)) return;
      try {
        const data = await request('photo', { id: item.id, post: +image.dataset.post });
        if (isHere(image)) image.src = 'data:image/jpeg;base64,' + data;
      } catch {
        const retry = button('Recharger la photo', () => {
          retry.replaceWith(image);
          loadPhoto(image);
        });
        image.replaceWith(retry);
      }
    }
    for (const post of posts) {
      const article = el('article', 'place-post');
      const info = el('div', 'place-tools');
      info.append(el('small', '', (post.author || 'Membre du club') + ' · ' + date(post.created)));
      if (post.removable)
        info.append(button('Retirer', () => confirmAction(detail, 'removePost', post.id), 'danger'));
      article.append(info);
      if (post.comment) article.append(el('p', 'place-text', post.comment));
      if (post.photo) {
        const image = el('img', 'place-photo');
        image.alt = 'Photo de ' + item.name;
        image.dataset.post = post.id;
        article.append(image);
        observer.observe(image);
      }
      form.append(article);
    }
    form.append(button('Retour à la liste', () => list()));
  }

  pending = refresh();
  return {
    standalone,
    supplies: async () => {
      const source = plan;
      $('sheet').close();
      await pending;
      if (source && plan === source) showSupplies(items, failure, renderItinerary);
      function renderItinerary() { window.render(); }
    },
    shortcut: (host, choose) =>
      pending.then(() => {
        if (isHere(host)) locations.shortcut(host, choose);
      }),
    render,
    cancel,
    pick,
    ready: () => {
      if (standalone) fitPlaces();
    },
  };
}
