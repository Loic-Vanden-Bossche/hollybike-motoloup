"""Supply the Annecy road geometries to the local campaign services."""
from encode import *
from math import hypot
route=repo/'marketing/output/club/20261227-022140-cartes/media/galibier-20261227-022140/roadbooks'
legs=[]
for stem in ['annecy','arly','aravis']:
    j=json.loads((route/(stem+'.geojson')).read_text())
    points=[p[:2]for p in j['geometry']['coordinates']]
    if stem=='aravis':
        points.reverse()
        stop=j['properties']['roadbook']['doc']['stops'][1]['point']
        i=min(range(len(points)),key=lambda i:hypot(points[i][0]-stop[0],points[i][1]-stop[1]))
        legs[-1]+=points[1:i+1]
        points=points[i:]
    legs.append(points)
assert legs[0][-1]==legs[1][0] and legs[1][-1]==legs[2][0] and legs[2][-1]==legs[0][0]
(out/'loop.json').write_text(json.dumps(legs,separators=(',',':')))
