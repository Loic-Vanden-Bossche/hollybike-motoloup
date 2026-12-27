"""List independently checked supplemental shots without touching the initial index."""
from encode import *
existing={v['file'] for v in json.load(open(out/'index.json'))}
keys={v['id'] for v in json.load(open(src/'audit.json'))}
for module in ('mobile','web'):
    keys.update(v['id'] for v in json.load(open(src.parent/module/'audit.json')))
extra=[]
for row in (src/'complements.txt').read_text().splitlines():
    after,file,chapter,role,title,caption,ids,duration=row.split('|')
    if not (out/file).exists():continue
    ids=[k if '.' in k else 'map.'+k for k in ids.split()]
    assert not set(ids)-keys
    assert (out/file).stat().st_size>10000 and file not in existing and after in existing
    existing.add(file)
    if file.endswith('.mp4'):assert abs(float(check(out/file)['duration'])-float(duration))<.04
    extra.append(dict(after=after,file=file,chapter=int(chapter),role=role,title=title,caption=caption,ids=ids,seconds=float(duration)))
temporary=out/'extras.tmp'
temporary.write_text(json.dumps(extra,ensure_ascii=False,indent=2)+'\n')
temporary.replace(out/'extras.json')
print(len(extra),sum(r['seconds'] for r in extra))
