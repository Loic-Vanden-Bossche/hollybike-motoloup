"""Rejoue le planificateur à partir de deux routes réelles de la campagne."""
from extra import *
import math
roads=json.loads((base/'marketing/demo/data/roads.json').read_text())
def route(key):
 xyz=roads[key]['xyz']; x,y=0,0;pts=[]
 for i in range(0,len(xyz),3):
  x+=xyz[i];y+=xyz[i+1];pts.append([x/1e6,y/1e6])
 return pts
a=route('bourget'); b=route('revard')
L=[a[:819],a[818:]+b[1:1754],b[1753:]]
def meters(line):return round(sum(math.hypot((a[0]-b[0])*78000,(a[1]-b[1])*111000) for a,b in zip(line,line[1:])))
def loop_driver(d):
 src=app/'test/solo_test.dart'
 code=src.read_text().replace("import 'event/visual_helpers.dart';","import '../../../test/event/visual_helpers.dart';\nimport '../capture.dart';")
 code=code.replace('longitude: 5.9,',f'longitude: {a[0][0]},',1).replace('latitude: 45.55,',f'latitude: {a[0][1]},',1)
 code=code.replace('Size(390, 1400)','Size(390, 925)')
 start=code.index('            final total = [75000')
 end=code.index('            handler.resolve(',start)
 code=code[:start]+"""            final data=jsonDecode(File('"""+str(d/'legs.json')+"""').readAsStringSync());
            final segment=data[legs++];
            final meters=segment['meters'];
 """+code[end:]
 (d/'legs.json').write_text(json.dumps([{'shape':l,'meters':meters(l)} for l in L]))
 code=code.replace("'shape': [request.data['start'], request.data['end']]", "'shape': segment['shape']").replace("'seconds': 1800","'seconds': (meters / 11).round()")
 start=code.index('          final name = [',start)
 end=code.index('        },\n      );',start)
 code=code[:start]+"""          searches++;return {'stations':[{'point':"""+str(a[818])+""",'ville':'Bourdeau'},{'point':"""+str(b[1753])+""",'ville':'Les Déserts'}]};
"""+code[end:]
 start=code.index('      await tester.pumpWidget(',start)
 code=code[:start]+"""      final key=await mount(tester,RepositoryProvider.value(value:client,child:SoloPage(library:planner,owner:7,initialMode:SoloMode.loop)),day:true);
      await touch(tester,'Proposer une boucle');
      expect(find.byType(SoloTrace),findsOneWidget);
      await snap(tester,key,'04-tour','loop','Autour du Revard','Le calcul relie les rives du lac du Bourget aux hauteurs du Revard.');
      await touch(tester,'Modifier');
      await snap(tester,key,'05-revoir','loop-choice','Conserver la proposition','Le pilote retrouve le circuit proposé et son écart avec les 80 km demandés.');
      await touch(tester,'Garder cette boucle');
      expect(find.byType(SoloTrace),findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, variant:TargetPlatformVariant.only(TargetPlatform.linux));
}
"""
 path=d/'loop_test.dart';path.write_text(code)
 return path
if __name__=='__main__':
 with tempfile.TemporaryDirectory(dir=app/'tool/presentation',prefix='loop_') as folder:
  path=loop_driver(Path(folder))
  sys.exit(subprocess.run(['flutter','test','--no-pub','--concurrency=1','-r','expanded','--name','the loop shortcut',str(path.relative_to(app))],cwd=app).returncode)
