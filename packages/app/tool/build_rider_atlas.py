"""Rebuild the offline atlas with Python 3 (no API keys or personal tracks).

Sources, retrieved 18 December 2026:
- Contours administratifs, 2025, Etalab / IGN, Licence Ouverte 2.0
  https://www.data.gouv.fr/datasets/contours-administratifs/
- Natural Earth 1:50m, public domain https://www.naturalearthdata.com/
- Wikidata mountain passes with a French label, CC0 https://www.wikidata.org/
"""
import gzip
import json
from pathlib import Path
import re
from urllib.parse import urlencode
from urllib.request import Request, urlopen

OUTPUT = Path(__file__).resolve().parents[1] / 'assets/ride_map/atlas.json.gz'
QUERY = '''SELECT ?item ?name ?loc WHERE { ?item wdt:P31 wd:Q133056 ; wdt:P625 ?loc ; rdfs:label ?name . FILTER(lang(?name)="fr") }'''
URLS = {
    'fr': 'https://etalab-datasets.geo.data.gouv.fr/contours-administratifs/2025/geojson/departements-100m.geojson',
    'world': 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson',
    'passes': 'https://query.wikidata.org/sparql?' + urlencode(dict(query=QUERY, format='json')),
}


def read(key):
    request = Request(URLS[key], headers={'User-Agent': 'HollyBike/1.0 (rider atlas)'})
    with urlopen(request, timeout=90) as response:
        return json.load(response)


def polygons(data, french):
    for feature in data['features']:
        p, g = feature['properties'], feature['geometry']
        if french and len(p['code']) > 2 and p['code'] not in ['971', '972', '973', '974', '976']:
            continue
        name = p['nom'] if french else p['NAME_FR']
        for polygon in ([g['coordinates']] if g['type'] == 'Polygon' else g['coordinates']):
            rings = []
            for ring in polygon:
                # Quantize to 1/10000 degree and delta-code each ring.
                line = []
                x = y = 0
                for lon, lat in ring:
                    a, b = round(lon * 10000), round(lat * 10000)
                    line.extend([a - x, b - y])
                    x, y = a, b
                rings.append(line)
            yield [name, rings]


def passes(data):
    for item in data['results']['bindings']:
        pair = re.fullmatch(r'Point\(([-.\d]+) ([-.\d]+)\)', item['loc']['value'])
        if pair:
            name = item['name']['value']
            yield [item['item']['value'].split('/')[-1], name[0].upper() + name[1:],
                   round(float(pair[1]), 5), round(float(pair[2]), 5)]


def build(read_data=read):
    data = dict(departments=list(polygons(read_data('fr'), True)),
                countries=list(polygons(read_data('world'), False)),
                passes=sorted(passes(read_data('passes'))))
    raw = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode()
    OUTPUT.write_bytes(gzip.compress(raw, mtime=0))


if __name__ == '__main__':
    build()
