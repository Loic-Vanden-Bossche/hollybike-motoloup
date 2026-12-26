// The same inputs drive the map, the comparison and the Ride dashboard.
const planning = (() => {
  let key, stepId, group, lastTint, recommendation, lastRead = 0, pending = false;
  let previousFuel, previousConsumption, origin = 0;
  const form = $('motor').elements;
  const end = () => tour.at(-1)?.[2] || 0;
  const range = () => FuelAssistant.range(prefs, key, progress, group, Date.now());
  const euros = n => n.toFixed(2).replace('.', ',') + ' €';
  const full = () => FuelAssistant.capacity(form.tank.valueAsNumber, form.average.valueAsNumber);

  function tint(reach) {
    if (!mapReady || lastTint === reach) return;
    lastTint = reach;
    const source = map.getSource('reserve');
    source.setData(reach == null ? empty : FuelAssistant.beyond(tour, reach) || empty);
  }

  function hint() {
    const maximum = full();
    $('maximum').textContent = Number.isFinite(maximum) ? maximum + ' km' : '–';
    form.available.max = Number.isFinite(maximum) ? Math.min(2000, maximum) : 2000;
    form.reserve.max = Number.isFinite(maximum) ? Math.min(500, maximum - 1) : 500;
  }

  function edit(refill = false) {
    const state = range();
    form.model.value = prefs.bike?.name || '';
    const profile = FuelAssistant.profile(prefs);
    form.tank.value = profile.tank;
    form.average.value = profile.average;
    form.grade.value = profile.grade;
    form.reserve.value = prefs.bike?.reserve ?? 25;
    hint();
    form.available.value = refill ? full() : state ? Math.floor(state.remaining / 1000) : '';
    $('motorcycle-title').textContent = refill ? 'Confirmer mon plein' : 'Ma moto';
    $('reading-help').textContent = (tour.length < 2 ? 'Estimation locale.' :
      live && !offTrack ? 'Estimation depuis votre position sur le tracé.' : 'Simulation depuis le départ.') +
      ' Entrez les kilomètres indiqués au compteur. Cette estimation reste valable 24 h sur cette étape.' +
      (group?.sharing ? ' Votre déclaration de groupe sera mise à jour.' : '');
    $('motor-error').textContent = '';
    $('motorcycle').showModal();
  }

  async function share(action) {
    if (!stepId || pending) return;
    const state = range();
    const data = { action };
    if (action === 'share') {
      if (!state || offTrack || !live) {
        $('group-error').textContent = 'Rejoignez le tracé avec le GPS actif pour partager.';
        return;
      }
      Object.assign(data, { reach: Math.floor(state.own), full: state.ownFull, fuel: prefs.fuel });
    }
    pending = true;
    $('share-range').disabled = true;
    const result = await call('groupRange', data);
    pending = false;
    lastRead = Date.now();
    $('share-range').disabled = false;
    if (result) {
      group = result;
      $('group-error').textContent = '';
    } else {
      group = null;
      $('group-error').textContent = action === 'read'
        ? 'Groupe indisponible. Calcul individuel.'
        : 'Modification non confirmée. Réessayez avec une connexion.';
    }
    if (along && !focused) render(false);
    else update();
  }

  function showGroup() {
    $('group-options').hidden = !stepId;
    if (!stepId) return;
    const active = group?.sharing;
    $('share-range').textContent = !group ? 'Actualiser' : active ? 'Arrêter le partage' : 'Participer';
    $('group-note').textContent = active
      ? (group.others ? (group.others + 1) + ' motos · ' +
        [...new Set([prefs.fuel, ...group.fuels])].join(' / ') +
        '. Marge calculée sur la moto la plus limitée.' : 'En attente des autres déclarations.') +
        ' Partage limité à 4 h et à cette étape.'
      : 'En participant, vous partagez pendant 4 h votre limite sur cette étape, votre autonomie après plein et le carburant requis. Aucune position GPS.';
  }

  function offer(stop, i, count) {
    const s = stop.s;
    const row = element('button', 'proposal');
    const head = element('span', 'title');
    head.append(brandIcon(s.identity), element('strong', '', s.identity?.name || short(s.ville)),
      element('b', '', km(stop.distance - (progress - origin))));
    const duration = s.route.extraSeconds;
    const detail = count > 1 ? 'Arrêt ' + (i + 1) + ' · ' : '';
    row.append(head,
      element('span', 'fine', detail + money(s) + ' €/L · Détour ' + plus(duration) + minutes(duration) +
        ' · ' + plus(s.route.extraMeters) + km(s.route.extraMeters)),
      element('span', 'fine', stop.fill + ' L + carburant du détour · ' + euros(stop.total)));
    if (stop.saving >= .01) {
      const other = stop.alternative;
      row.append(element('span', 'fine benefit', euros(stop.saving) + ' de moins que chez ' +
        (other.identity?.name || short(other.ville))));
    }
    if (!i) {
      const following = results.filter(r => r.at > s.at + 100 && FuelAssistant.compatible(r, range()))
        .sort((a,b) => a.at - b.at)[0];
      if (following) row.append(element('span', 'fine', 'Station suivante ' +
        km(following.at - s.at) + ' plus loin sur le tracé'));
    }
    row.append(element('span', 'fine benefit', 'Voir la station  ›'));
    row.onclick = () => {
      $('planning').close();
      select(s);
    };
    return row;
  }

  function resetOrigin() {
    // All candidates in this render were routed from the same progress fix.
    origin = progress;
  }

  function update() {
    const state = range();
    const active = state && along && !offTrack;
    const label = $('range-label'), action = $('range-action');
    $('assistant').classList.toggle('reached', !!state && state.usable <= 0);
    tint(active ? state.reach : null);
    recommendation = null;
    if (!state) {
      const missing = prefs.bike && Object.values(FuelAssistant.profile(prefs)).includes('');
      label.textContent = missing ? 'Renseigner l’autonomie' : prefs.bike ? 'Actualiser mon autonomie' : 'Configurer ma moto';
      action.textContent = prefs.bike ? 'Ma moto' : 'Autonomie';
      if ($('planning').open) $('planning').close();
      return;
    }
    const plan = active && !offline && snapshot
      ? FuelAssistant.plan(results.filter(s => s.at >= progress && s.entry + s.route?.toPumpMeters >= progress),
          state, origin, end(), prefs) : null;
    const first = plan?.stops[0];
    recommendation = first?.s;
    const current = Math.floor(state.remaining / 1000);
    label.textContent = current + ' km · ' + (state.others ? 'Groupe' : 'Autonomie');
    action.textContent = state.usable <= 0 ? 'Marge atteinte'
      : first ? 'Arrêt à ' + km(first.access - progress)
        : plan?.complete ? 'Sans arrêt' : 'Mes arrêts';
    if (!$('planning').open) return;
    $('model').textContent = prefs.bike.name || 'Ma moto';
    $('fuel-grade').textContent = prefs.fuel;
    $('autonomy').textContent = current + ' km';
    $('usable').style.width = 100 * state.usable / (state.maximum * 1000) + '%';
    $('margin').style.width = 100 * (state.remaining - state.usable) / (state.maximum * 1000) + '%';
    $('buffer').textContent = km(state.usable) + ' avant la marge' + (state.others ? ' du groupe' : '') +
      ' · ' + prefs.bike.reserve + ' km de réserve';
    $('see-route').hidden = along || tour.length < 2;
    $('advice').textContent =
      tour.length < 2 ? 'Ouvrez une étape avec tracé pour planifier les arrêts.' :
      offTrack ? 'Hors du tracé. Rejoignez le parcours pour recalculer.' :
      !along ? 'Utilisez le tracé de la balade pour planifier les arrêts.' :
      offline ? 'Hors ligne · Impossible de vérifier les détours.' :
      !snapshot ? 'Catalogue indisponible.' :
      plan.complete && !first ? 'Autonomie suffisante pour terminer cette étape.' :
      plan.complete ? (plan.stops.length === 1 ? 'Arrêt conseillé' : plan.stops.length + ' arrêts conseillés') :
      calculating ? 'Vérification des accès routiers…' :
      first ? 'Parcours partiel · aucun arrêt vérifié pour la suite.' :
      'Aucun arrêt vérifié avant la marge. Vérifiez le niveau ou adaptez le trajet.';
    if (!live && along && !offTrack) {
      $('advice').textContent += progress > 0 ? ' Depuis la dernière position sur le trajet.' : ' Depuis le départ.';
    }
    $('recommendations').replaceChildren(...(plan?.stops || []).map((p,i) => offer(p, i, plan.stops.length)));
    showGroup();
  }

  function init(options) {
    stepId = options.stepId;
    rememberBike();
    key = FuelAssistant.scope(tour, stepId);
    for (const o of $('options').elements.fuel.options) form.grade.add(o.cloneNode(true));
    $('motor').oninput = hint;
    $('motor').onsubmit = async (e) => {
      e.preventDefault();
      if (!$('motor').reportValidity()) return;
      const updated = {
        ...prefs,
        consumption: form.average.valueAsNumber,
        fuel: form.grade.value,
        bike: { name: form.model.value.trim(), tank: form.tank.valueAsNumber, reserve: form.reserve.valueAsNumber },
        reading: { key, time: Date.now(), limit: Math.round(progress + form.available.valueAsNumber * 1000) },
      };
      if (!await call('preferences', updated)) {
        $('motor-error').textContent = 'Enregistrement indisponible. Réessayez.';
        return;
      }
      prefs = updated;
      rememberBike();
      $('motorcycle').close();
      if (!$('planning').open) $('planning').showModal();
      if (tour.length > 1) setMode(true);
      else render();
      if (group?.sharing) share('share');
    };
    $('assistant').onclick = () => {
      if (!range()) return edit();
      $('planning').showModal();
      update();
      if (stepId && Date.now() - lastRead > 30000) share('read');
    };
    $('edit-bike').onclick = () => edit();
    $('refill').onclick = () => edit(true);
    $('see-route').onclick = () => setMode(true);
    $('share-range').onclick = () => share(!group ? 'read' : group.sharing ? 'clear' : 'share');
    if (stepId) share('read');
    setInterval(() => {
      if (document.hidden) return;
      if (stepId && (group?.sharing || $('planning').open)) share('read');
      else update();
    }, 60000);
  }
  function queue() {
    const state = range();
    const priority = along && state ? FuelAssistant.shortlist(results, state, progress, end()) : [];
    return [...new Set([...priority, ...results])].slice(0, maxAutomaticRoutes);
  }
  function rememberBike() {
    previousFuel = prefs.fuel;
    previousConsumption = prefs.consumption;
  }
  function syncBike() {
    const changed = previousFuel !== prefs.fuel || previousConsumption !== prefs.consumption;
    rememberBike();
    if (changed && group?.sharing) share('share');
  }
  return { init, update, resetOrigin, queue, range, syncBike, recommended: s => s === recommendation };
})();
