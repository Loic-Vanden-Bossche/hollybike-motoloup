"""Contrôler la présence, la structure et les limites des vues Flutter locales."""
from pathlib import Path
import collections
import hashlib
import json
import struct
import zlib

here = Path(__file__).resolve().parent
raw = here.parents[1] / 'output/presentation-client/raw/mobile'
catalog = {x['id']: x for x in json.loads((here / 'audit.json').read_text())}
rows = json.loads((raw / 'index.json').read_text())
limits = json.loads((here / 'limits.json').read_text())
partial = json.loads((here / 'review.json').read_text())
assert not (limits.keys() | partial.keys()) - catalog.keys()

files = {}
features = set()
duplicates = collections.defaultdict(list)
for row in rows:
    file = row['file']
    assert file not in files and file == Path(file).name, file
    for key in row['ids']:
        assert row['chapter'] == catalog[key]['chapter'], file
        features.add(key)
    data = (raw / file).read_bytes()
    assert data.startswith(b'\x89PNG\r\n\x1a\n') and data[-8:-4] == b'IEND', file
    width, height = struct.unpack_from('>II', data, 16)
    assert width == 936 and .4 <= width / height <= .6, file
    pos = 8
    while pos < len(data):
        length, = struct.unpack_from('>I', data, pos)
        end = pos + 8 + length
        expected, = struct.unpack_from('>I', data, end)
        assert zlib.crc32(data[pos + 4:end]) == expected, file
        pos = end + 4
    assert pos == len(data), file
    files[file] = row
    duplicates[hashlib.sha256(data).digest()].append(file)

markers = set()
for line in [line for name in ('shots.txt', 'pickups.txt') for line in (here / name).read_text().splitlines()]:
    if not line or line.startswith('#'):
        continue
    label, slug, ids, title, caption = line.split('|')
    keys = ['app.' + key for key in ids.split()]
    chapter = catalog[keys[0]]['chapter']
    name = f'{chapter:02d}-{slug}.png'
    assert name not in markers and name in files, name
    markers.add(name)
    shot = files[name]
    assert (shot['ids'], shot['title'], shot['caption']) == (keys, title, caption), name

missing = catalog.keys() - features
assert not missing - limits.keys(), missing
print(f'{len(files)} PNG vérifiés, {len(markers)} repères nommés')
print(f'{len(features)} objectifs illustrés sur {len(catalog)} avant montage')
print('Preuves partielles ou absentes', len(missing | partial.keys()))
print('Plans réutilisés', [names for names in duplicates.values() if len(names) > 1])
