// Only bundled assets are eligible. No directory value becomes a URL.
const FuelBrands = (() => {
  const key = (name) =>
    name
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .replace(/^station[- ](?:de )?(?:service|essence) (?:d[’'])?/, '')
      .replace(/[-. ]/g, '');
  const brands = new Map();
  function add(file, ...names) {
    for (const name of names) brands.set(key(name), { name, logo: 'fuel_brands/' + file });
  }
  add('totalenergies.svg', 'TotalEnergies', 'Total Access', 'TotalEnergies Access', 'Total Contact');
  add('intermarche.svg', 'Intermarché', 'Intermarché Contact', 'Intermarché Super', 'Intermarché PL');
  add('carrefour.png', 'Carrefour', 'Carrefour Market', 'Carrefour Contact', 'Carrefour City', 'Carrefour Express');
  add('leclerc.png', 'E.Leclerc', 'E.Leclerc Carburant');
  add('avia.png', 'AVIA', 'AVIA XPress');
  add('esso.svg', 'Esso', 'Esso Express');
  add('u.png', 'U', 'Station U', 'Super U', 'Hyper U', 'Système U', 'La Station U', 'U Express');
  add('auchan.png', 'Auchan');
  add('eni.png', 'Eni');
  add('netto.png', 'Netto');
  add('dyneff.svg', 'Dyneff');
  add('elan.svg', 'Élan');
  add('shell.png', 'Shell');
  add('vito.png', 'ViTO');
  add('match.svg', 'Match');
  add('spar.png', 'SPAR');
  add('fulli.jpg', 'Fulli');
  add('bp.png', 'BP');
  add('dats24.svg', 'DATS 24');
  add('gulf.png', 'Gulf');
  add('as24.png', 'AS 24');
  add('g20.jpg', 'G20');

  for (const [alias, network] of [
    ['Access - TotalEnergies', 'TotalEnergies Access'],
    ['Total Energie', 'TotalEnergies'],
    ['Station Intermarché', 'Intermarché'],
    ['Carrefour Contact Station', 'Carrefour Contact'],
  ]) brands.set(key(alias), brands.get(key(network)));

  return function identify(brand) {
    const name = typeof brand === 'string' ? brand.trim() : '';
    if (!name) return null;
    return brands.get(key(name)) || { name, logo: null };
  };
})();

// Keep the shapes and shading of the bundled station badges, even for opaque
// JPEGs. Use one live filter per document so a day/night switch updates all
// existing pins without reloading any images.
function setFuelTheme(palette, root, light) {
  setRideClub(palette, root, light);
  if (!palette) return;
  if (!root.querySelector('#fuel-inks')) {
    root.insertAdjacentHTML('beforeend', `<svg aria-hidden="true" style="position:absolute;width:0;height:0;pointer-events:none">
      <filter id="fuel-inks" color-interpolation-filters="sRGB">
        <feColorMatrix type="saturate" values="0"/>
        <feComponentTransfer>
          <feFuncR type="table"/><feFuncG type="table"/><feFuncB type="table"/>
        </feComponentTransfer>
      </filter>
    </svg>`);
  }
  const stops = [palette.ink, palette.accent, palette.base];
  root.querySelectorAll('#fuel-inks feComponentTransfer > *').forEach((fn, channel) => {
    const start = 1 + 2 * channel;
    const values = stops.map(hex => parseInt(hex.slice(start, start + 2), 16) / 255);
    fn.setAttribute('tableValues', values.join(' '));
  });
}
if (typeof module !== 'undefined') module.exports = FuelBrands;
