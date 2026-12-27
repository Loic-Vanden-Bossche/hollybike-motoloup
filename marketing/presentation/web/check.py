"""Contrôle du lot Web, sans navigateur et sans requêtes réseau."""
from pathlib import Path
import json
import re
import struct
import sys
from collections import Counter

here = Path(__file__).resolve().parent
extra = '--complement' in sys.argv
raw = here.parents[1] / 'output/presentation-client/raw' / ('complement' if extra else 'web')
items = json.loads((raw / 'index.json').read_text(encoding='utf-8'))
audit = {s['id']: s for s in json.loads((here / 'audit.json').read_text(encoding='utf-8'))}
limits = json.loads((here / 'limits.json').read_text(encoding='utf-8'))
assert set(limits) <= audit.keys()
required = set(audit)
if extra:
    supplement = json.loads((here / 'complement.json').read_text(encoding='utf-8'))
    required = {row['id'] for row in supplement}
    assert not (required & audit.keys()) and len(required) == len(supplement)
    audit.update({row['id']: row for row in supplement})
    limits = {}
    if (raw / 'extras.json').exists():
        extras = json.loads((raw / 'extras.json').read_text(encoding='utf-8'))
        assert len(extras) <= 6 and sum(plan['seconds'] for plan in extras) <= 25
        anchors = {item['file'] for item in items}
        assert all(plan['after'] in anchors for plan in extras)
        assert {'web.clone', 'web.kick'} <= {key for plan in extras for key in plan['ids']}
        items.extend(extras)
    assert all(item['chapter'] == 23 and item['file'].startswith('23') for item in items)
    assert [item['file'] for item in items] == sorted(p.name for p in raw.glob('*.jpg'))
seen = set()
proofs = Counter()
for item in items:
    filename = item['file']
    assert filename not in seen and re.fullmatch(r'[0-9]{4}[a-z]?-[a-z0-9-]+\.jpg', filename), filename
    seen.add(filename)
    jpg = (raw / filename).read_bytes()
    frame = re.search(b'\xff[\xc0-\xc2]..\x08(.{4})', jpg, re.DOTALL)
    assert frame and struct.unpack('>HH', frame[1]) == (900, 1600), filename
    assert jpg[:2] == b'\xff\xd8' and jpg[-2:] == b'\xff\xd9', filename
    if 'tap' in item:
        x, y = item['tap']
        assert 0 < x < 1600 and 0 < y < 900, filename
    assert item['title'].strip() and item['caption'].strip() and item['role'].strip()
    assert 2 <= item['chapter'] <= 23 and item['seconds'] > 0
    assert set(item['ids']) <= audit.keys(), filename
    proofs.update(item['ids'])
for id in required - proofs.keys():
    assert limits.get(id), id
print(f"{len(items)} plans · {len(proofs)} entrées associées · {sum('tap' in i for i in items)} points d’action")
print(f"{len(limits)} limites de preuve")

exports = raw / 'exports'
if exports.exists():
    import xml.etree.ElementTree as ET
    for name in ('galibier', 'troisvallees'):
        tracks = ET.parse(exports / f'{name}.gpx').findall('.//{*}trkpt')
        assert len(tracks) > 4000
        print(f'{name} · {len(tracks)} points GPX')
    assert 'BEGIN:VEVENT' in (exports / 'sortie.ics').read_text()
    assert (exports / 'invitation.png').read_bytes().startswith(b'\x89PNG')
    invoice = (exports / 'invoice.pdf').read_bytes()
    assert invoice.startswith(b'%PDF') and b'16 260 km' in invoice
    for name in ('galibier', 'juillet'):
        rows = (exports / f'{name}.csv').read_text().splitlines()[1:]
        assert rows and all(line.startswith('2026-07-') for line in rows)
