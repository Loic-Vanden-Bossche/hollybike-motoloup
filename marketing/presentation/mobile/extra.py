"""Film the working forms with local fixture drivers from the Flutter suites."""
from pathlib import Path
import tempfile,os,sys,subprocess,re,json
base=Path(__file__).resolve().parents[3]
app=base/'packages/app'
suites={'theme':'Connexion compacte|Connexion, choix persistant|Inscription par invitation et consentement · night','offline':'Préparation → fiche → stations → groupe · night|Retrouver une chambre depuis','solo':'start, record, pause, name, save','departure_access':'Intercom · voix facultative'}
def staged(name,d):
 f=app/'test'/(name+'_test.dart')
 s=f.read_text()
 def relative(m):
  return m[0] if ':' in m[1] else "import '"+os.path.relpath(f.parent/m[1],d)+"'"
 s="import '../capture.dart';\n"+re.sub("import '([^']+)'",relative,s)
 def edit(a,b):
  nonlocal s
  assert a in s,a
  s=s.replace(a,b,1)
 def shot(tag,ids,title,desc,t='tester'):
  return f"await snap({t},key,'{tag}','{ids}',{json.dumps(title,ensure_ascii=False)},{json.dumps(desc,ensure_ascii=False)});"
 def replace(name,*args):
  edit(f"await capture(tester, key, '{name}');",shot(*args))
 if name=='theme':
  s=s.replace('ancien@exemple.invalid','camille.roche@club.example').replace('exemple.invalid','club.example').replace('example.invalid','club.example').replace('membre@club.invalid','camille.roche@club.example').replace('club.invalid','alpes.example').replace('Size(320, 680)','Size(390, 844)')
  replace('login-day','01-clair','theme','Une première connexion','Le sélecteur au bas de l’écran permet aussi de suivre le thème du téléphone.')
  replace('login-night','02-nuit','theme','Passer en mode sombre','L’application conserve le choix de Camille.')
  edit('await tester.ensureVisible(invite);',"await tester.ensureVisible(invite);"+shot('03-choix','invitation','L’invitation du club','Camille ouvre les options pour rejoindre le club.'))
  replace('invitation-qr','04-qr','invitation','Un lien ou un code à scanner','Le club peut transmettre son invitation sur papier ou par message.')
  replace('signup-$name','05-form','signup','Créer son compte','Le formulaire réunit le profil, les accès et le consentement du membre.')
  edit("expect(fields, findsNWidgets(3));","expect(fields, findsNWidgets(3));"+shot('06-serveur','host','Choisir un serveur','Le champ du serveur devient modifiable depuis la connexion.'))
  replace('recuperation-serveur','07-recuperer','host reset','Vérifier le compte','Avant l’envoi, l’application rappelle l’adresse et le serveur concernés.')
 if name=='offline':
  edit("expect(log['points'], hasLength(2));","expect(log['points'], hasLength(36));")
  s="import 'package:hollybike/event/home/departure.dart';\n"+s
  replace('prep-$name','10-copie','offline','Préparer la sortie hors connexion','Avant de partir, Camille consulte le contenu disponible sur son téléphone.')
  replace('offline-$name','11-dossier','offline saved','Le dossier de la sortie','Les informations sont maintenant consultables sans réseau.')
  replace('stations-$name','12-stations','saved','Retrouver les stations','Les prix enregistrés restent disponibles en cours de route.')
  replace('people-$name','13-groupe','saved','Retrouver son groupe','Les rôles de chacun restent accessibles sur le téléphone.')
  anchor="expect(find.text('Télécharger la sortie'), findsNothing);\n    await tester.pumpWidget(\n      MaterialApp(\n        theme: HollyTheme.dark,\n        home: DownloadsPage(library: library),\n      ),\n    );"
  edit(anchor,"final key=await mount(tester,DownloadsPage(library: library));"+shot('14-jours','downloads','Emporter une seule journée','La deuxième journée du séjour est prête à être ouverte hors connexion.'))
  edit("expect(find.text('Auberge 1'), findsOneWidget);\n  });","expect(find.text('Auberge 1'), findsOneWidget);"+shot('15-chambre','downloads saved','À l’étape','Jules retrouve sa chambre et les informations de l’auberge.')+"\n  });")
  s=s.replace('Auberge 1','Auberge du Granier').replace('Auberge $i',"Auberge ${i == 1 ? 'du Granier' : 'de Savoie'}")
  s=s[:-2]+"""  testWidgets('Préparation → fiche → stations → groupe · night départ',(tester)async{
    final key=await mount(tester,Scaffold(body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
     DeparturePanel(details:_event(),onMap:(_){},onArrival:(){})]))));
  """+shot('01-depart','checklist','Le point de rendez-vous','Avant le départ, Camille vérifie le lieu et l’heure du rendez-vous.')+"await touch(tester,'Points à vérifier');"+shot('02-prep','checklist','Derniers contrôles','La liste s’ouvre sur les vérifications disponibles pour cette sortie.')+"});\n}\n"
  edit("await tester.scrollUntilVisible(\n      find.text('Chambre 1 · Jules'),","await tester.scrollUntilVisible(\n      find.text('Auberge du Granier'),")
  s=s[:-2]+"""testWidgets('Préparation → fiche → stations → groupe · night reprise',(tester)async{
    fake.network=false;
    final r=(await tester.runAsync(()async{
      final r=await Recording.begin(dir,4,19,71,'Route du col du Granier');
      for(int i=0;i<36;i++){await r.append(fix(i*5));}
      library.recordings.add(r);return r;
    }))!;
    final key=await mount(tester,OfflinePage(library:library,event:19));
    Future<void> wait(String label)async{
      for(var i=0;i<60&&find.text(label).evaluate().isEmpty;i++){
        await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:35)));
        await tester.pump(const Duration(milliseconds:50));
      }
      expect(find.text(label),findsWidgets);await tester.pumpAndSettle();
    }
    """+shot('01-reprise','resume','Reprendre après une interruption','Le dernier point et le nombre de positions restent sur le téléphone.')+"""
    await touch(tester,'Reprendre le GPS sans partage');await wait('GPS en cours');
    """+shot('02-repris','resume','Le GPS repart','Le pilote reprend le même enregistrement sans diffuser sa position.')+"""
    expect(library.active,same(r));
    await touch(tester,'Terminer le trajet');await touch(tester,'Terminer');
    await wait('À synchroniser');
    """+shot('03-attente','sync','Le tracé attend le réseau','La sortie terminée reste en attente sur le téléphone.')+"""
    fake.network=true;await touch(tester,'Synchroniser');await wait('Trajet synchronisé');
    """+shot('04-sync','sync','Le trajet rejoint le carnet','La confirmation apparaît quand la copie est reçue.')+"""
    expect(library.recordings,isEmpty);
    });}
    """
 if name=='departure_access':
  edit("await t.tap(find.text('Tester la voix'));",shot('03-son','audio','Dans le casque','À l’arrêt, le pilote peut tester la diffusion des consignes dans son intercom.','t')+"await t.tap(find.text('Tester la voix'));")
  edit("await capture(t, key, 'intercom');",shot('04-intercom','audio','Le test vocal est envoyé','Le pilote vérifie lui-même qu’il entend la consigne dans son casque.','t'))
 if name=='solo':
  edit('i < 120 && !done()', 'i < 1600 && !done()')
  edit('expect(done(), isTrue);', 'expect(done(), isTrue, reason: library.personal?.count.toString());')
  # Dérouler les kilomètres de Chartreuse avec des relevés espacés de 5 s.
  raw=json.loads((base/'marketing/demo/data/roads.json').read_text())['granier']['xyz']
  import math
  fixes=[];x=y=z=0
  for i in range(0,len(raw),3):
   x+=raw[i];y+=raw[i+1];z+=raw[i+2]
   if not fixes or math.hypot((fixes[-1][0]-x/1e6)*78000,(fixes[-1][1]-y/1e6)*111000)>=48:
    fixes.append([x/1e6,y/1e6,z/10])
   if len(fixes)==120:break
  edit('void fix(int offset,',f'const traceData={json.dumps(fixes)};\n  void fix(int offset,')
  edit('5.93 + offset / 10000','traceData[offset~/5][0]')
  edit('45.55 + (offset % 8) / 20000','traceData[offset~/5][1]')
  edit('speed: 13,','speed: offset >= 115 ? 0 : 13,')
  edit('315 + offset.toDouble()','traceData[offset~/5][2]')
  edit('for (final i in [0, 5, 10, 15, 20, 25, 30, 35]) {','start=DateTime.now().subtract(const Duration(seconds:115)); for (var i=0;i<115;i+=5) {')
  s=s.replace('library.personal?.count == 8','(library.personal?.count ?? 0) >= 23')

  edit("expect(find.text('Radar des précipitations'), findsOneWidget);\n    await tap('Enregistrer uniquement');","""await tester.pumpAndSettle();"""+shot('01-libre','solo','Partir sans rendez-vous','Une balade libre peut commencer sans itinéraire préparé.')+"""
    await tap('Destination');
    """+shot('02-destination','destination','Viser une destination','Le pilote peut aussi choisir le lieu qu’il veut rejoindre.')+"""
    await tap('Boucle');
    """+shot('03-boucle','loop','Revenir à son point de départ','Le mode boucle propose une distance à ajuster.')+"""
    await tap('Libre');
    await tap('Enregistrer uniquement');""")
  edit("await waitFor(tester, () => (library.personal?.count ?? 0) >= 23);\n    await tap('Mettre en pause');","await waitFor(tester, () => (library.personal?.count ?? 0) >= 23);"+shot('06-journal','solo solo-ride','Enregistrement en cours','En mouvement, les commandes restent verrouillées.')+"fix(115);await waitFor(tester, () => find.text('Mettre en pause').evaluate().isNotEmpty);"+shot('06-stop','pause','À l’arrêt','Dès l’arrêt, Camille retrouve les commandes de sa balade.')+"await tap('Mettre en pause');")
  edit("await tap('Terminer la balade');\n    await tester.enterText",shot('07-pause','pause','Faire une pause','Le pilote peut reprendre son enregistrement ou terminer ici.')+"await tap('Terminer la balade');\n    await tester.enterText")
  edit("await tap('Enregistrer');\n    await waitFor(",shot('08-nommer','save','Nommer la balade','Un nom suffit pour retrouver le parcours dans l’historique personnel.')+"await tap('Enregistrer');\n    await waitFor(")
  replace('saved-night','09-sauver','save','Un trajet conservé sur le téléphone','La balade reste personnelle tant que Camille ne décide pas de la partager.')
  edit("await waitFor(tester, () => find.text('Continuer').evaluate().isNotEmpty);\n    await tap('Annuler');","await waitFor(tester, () => find.text('Continuer').evaluate().isNotEmpty);"+shot('10-copie','copy','Proposer la balade au club','Camille consulte les options de copie avant de décider quoi partager.')+"await tap('Annuler');")
 path=d/f.name;path.write_text(s);return str(path.relative_to(app))
if __name__=='__main__':
 selected=sys.argv[1:] or list(suites)
 with tempfile.TemporaryDirectory(dir=app/'tool/presentation',prefix='takes_') as folder:
  d=Path(folder); scripts=[staged(n,d) for n in selected]
  roads=json.loads((base/'marketing/demo/data/roads.json').read_text())
  def track(key):
   raw=roads[key]['xyz']; x,y=0,0;res=[]
   for i in range(0,len(raw),3):
    x+=raw[i];y+=raw[i+1];res.append([x/1e6,y/1e6])
   return res
  path=d/'route.json';path.write_text(json.dumps([track('granier'),track('bauges')]))
  sys.exit(subprocess.run(['flutter','test','--no-pub','--concurrency=1','-r','expanded','--name','|'.join(suites[n] for n in selected),*scripts],cwd=app,env=dict(os.environ,RIDER_TRACK_DEMO=str(path))).returncode)
