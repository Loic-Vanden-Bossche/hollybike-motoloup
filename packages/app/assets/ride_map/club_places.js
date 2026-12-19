// Route proximity stays on the device. Only explicit contributions reach the club.
const ClubPlaces = (() => {
  const geo = typeof module === 'undefined' ? FuelPlan : require('./fuel_plan.js');
  const categories = {
    food: { label: 'Restaurant de groupe', kind: 'food', pause: 60, color: 'orange' },
    parking: { label: 'Parking moto', kind: 'pause', pause: 5, color: 'blue' },
    view: { label: 'Point de vue', kind: 'view', pause: 10, color: 'mint' },
    picnic: { label: 'Aire de pique-nique', kind: 'pause', pause: 30, color: 'mint' },
    stay: { label: 'Hébergement avec garage', kind: 'pause', pause: 0, color: 'blue' },
    workshop: { label: 'Atelier', kind: 'pause', pause: 15, color: 'orange' },
    fuel: { label: 'Station-service', kind: 'fuel', pause: 10, color: 'orange' },
    road: { label: 'Belle route', kind: 'via', pause: 0, color: 'mint' },
  };
  const normalize = (value) =>
    value
      .trim()
      .toLowerCase()
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '');

  async function load(fetchPage) {
    const pins = [];
    for (let after = 0; ; ) {
      const page = await fetchPage(after);
      if (!Array.isArray(page)) throw new Error('Liste indisponible.');
      for (const pin of page) {
        if (!Number.isInteger(pin.id) || pin.id <= after) throw new Error('Liste incomplète.');
        after = pin.id;
        if (Object.hasOwn(categories, pin.category)) pins.push(pin);
      }
      if (page.length < 200) return pins;
    }
  }

  function along(items, route) {
    return items.map((item) => ({
      item,
      match: route ? geo.project(route.track, item.point, 0, null, 5000) : null,
    }));
  }
  function filter(entries, category, query, nearby) {
    const key = normalize(query);
    return entries
      .filter(
        ({ item, match }) =>
          (!category || category === item.category) &&
          (!nearby || match) &&
          normalize(item.name).includes(key),
      )
      .sort(
        (a, b) =>
          (a.match?.meters ?? Infinity) - (b.match?.meters ?? Infinity) ||
          a.item.name.localeCompare(b.item.name, 'fr'),
      );
  }
  function visit(item, stops, route) {
    if (stops.some((s) => geo.distance(s.point, item.point) < 20)) return null;
    const { kind, pause } = categories[item.category];
    const stop = { name: item.name, point: item.point, kind, pause };
    let position = stops.length < 2 ? stops.length : stops.length - 1;
    if (route) {
      const projection = geo.project(route.track, item.point);
      const section = route.sections.findIndex((s) => route.track[s.end][2] >= projection?.meters);
      if (section >= 0) position = section + 1;
    }
    return { stop, position };
  }

  // Group screen neighbours, including pins at the exact same location.
  function clusters(entries, project, width, height) {
    const groups = new Map();
    for (const entry of entries) {
      const { x, y } = project(entry.item.point);
      if (x < -30 || y < -30 || x > width + 30 || y > height + 30) continue;
      const key = Math.floor(x / 48) + ':' + Math.floor(y / 48);
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(entry);
    }
    return groups.values();
  }
  return { categories, load, along, filter, visit, clusters };
})();
if (typeof module !== 'undefined') module.exports = ClubPlaces;
