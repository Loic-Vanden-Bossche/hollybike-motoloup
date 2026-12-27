"""Film the results of agenda, reservation, room assignment and closing gestures.

From repository root, with the same SDK as marketing/presentation/mobile:
    python3 packages/app/tool/presentation/followup.py
The instrumentation lives in a temporary directory. No source test is edited.
"""
from pathlib import Path
import tempfile
import json
import base64
import re
import sys
import subprocess

film = Path(__file__).resolve().parent
app = film.parents[1]
root = app.parents[1]
camera = root / 'marketing/presentation/mobile'
sys.path.insert(0,str(camera))
from record import prepare

marks = {
    'directions': ('12-01-depart','checklist','Comment rejoindre le départ ?','Camille peut choisir le guidage du club ou copier les coordonnées du rendez-vous.'),
    'sky': ('13-h03','guide-weather','Choisir les prévisions','À l’arrêt, Camille autorise le calcul météo pour ce trajet.'),
    'forecast': ('13-xsky','guide-weather','Les prévisions sur le parcours','Les rafales et les orages sont associés à leurs heures de passage.'),
    'radar': ('13-xforecast','guide-weather','Activer le radar','La carte peut superposer les dernières précipitations observées.'),
    'ticket': ('21-a07', 'proof','Vérifier le montant','Le justificatif du café indique bien 10,01 €. Camille le joint à la dépense.'),
    'joined': ('21-xticket','proof','Le justificatif est joint','La pièce figure maintenant sous le montant du café.'),
    'depart': ('03-a01', 'departure','Les préparatifs du Galibier','Camille retrouve les vérifications à faire avant le départ du club.'),
    'fiche': ('03-xdepart', 'departure','La fiche de la sortie','Depuis la préparation, Camille retrouve le rendez-vous du Galibier.'),
    'finish': ('06-d03', 'status','La sortie est terminée','Après confirmation, la fiche passe au bilan de la sortie.'),
    'note': ('09-b04', 'booking','Préciser l’arrivée','La réception de l’hôtel attend le groupe à 17 h 30. Les motos disposent d’un garage.'),
    'room': ('09-xnote', 'rooms','Une place par personne','Pour la deuxième chambre, Léa et Jules sont déjà attribués.'),
    'hotel': ('09-xroom', 'booking rooms','Rendez-vous à l’hôtel','L’heure d’arrivée et le garage réservé apparaissent dans le programme.'),
}


def common(folder):
    source = (film / 'capture.dart').read_text()
    source=source.replace("rows.sort((a, b) => a['file'].compareTo(b['file']));","""rows.sort((a,b)=>anchor.keys.toList().indexOf(a['file'].split('-')[1].split('.')[0]).compareTo(anchor.keys.toList().indexOf(b['file'].split('-')[1].split('.')[0])));""")
    source=source.replace('index.json','extras.json').replace('index.next','extras.tmp')
    source=source.replace("'file': '$stem.png',", """'file': '$stem.png',
      'after': anchor[slug]! + '.png',""")
    source+="\nconst anchor = {"+','.join(f"'x{k}':'{v[0]}'" for k,v in marks.items())+"};\n"
    (folder/'capture.dart').write_text(source)
    toolkit = (film/'stills.dart').read_text().replace('../../test/','../../../test/')
    start = toolkit.index('final _marks = ')
    end = toolkit.index('Future<void> capture(')
    table="final _marks = {"+','.join(f""""extra-{k}":["x{k}","{ids}","{title}","{caption}"]""" for k,(_,ids,title,caption) in marks.items())+"};\n"
    (folder/'stills.dart').write_text(toolkit[:start]+table+toolkit[end:])


def booking():
    src=(app/'test/trip_test.dart').read_text()
    src=src.replace('event/visual_helpers.dart','stills.dart')
    src=src.replace("..['days'] = <Map>[];","..['days'] = <Map>[]; (data['members'] as Map)['c']='Noémie';")
    src=src.replace('theme: HollyTheme.dark,','''theme: HollyTheme.dark,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('fr', 'FR')],
            locale: const Locale('fr','FR'),''')
    return src.replace("      await tap('Supprimer la journée');","""
      await tap('Hôtel des Cimes');
      await tap('Ajouter une heure');
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final hours=find.descendant(of:find.byType(TimePickerDialog),matching:find.byType(TextField));
      await tester.enterText(hours.first,'17');
      await tester.enterText(hours.last,'30');
      await tap('OK');
      await tester.enterText(fields.last,'Garage réservé pour les motos.');
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog),findsNothing);await capture(tester,key,'extra-note');
      await tap('Valider');
      await tap('Ajouter une chambre');
      expect(find.text('Déjà attribué'),findsNWidgets(2));
      await capture(tester,key,'extra-room');
      await tap('Annuler');
      await tap('Enregistrer la journée');
      final edited=TripDay.fromJson((data['days'] as List).single);
      expect(edited.bookings.single.at!.hour,17);
      expect(edited.bookings.single.at!.minute,30);
      expect(edited.bookings.single.note,'Garage réservé pour les motos.');
      await tester.ensureVisible(find.text('17:30 · Hôtel des Cimes'));
      await tester.pumpAndSettle();
      await capture(tester,key,'extra-hotel');
      await tap('Modifier la journée');
      await tap('Supprimer la journée');""",1)


def status(folder):
    src=prepare('event/details_spacing',folder).read_text().replace('../stills.dart','stills.dart')
    src="""import 'package:hollybike/event/services/participation/event_participation_repository.dart';
    """+src
    src=src.replace('class _LiveApi extends Fake implements EventApi {',"""
    class _Participation extends Fake implements EventParticipationRepository {}
    class _LiveApi extends Fake implements EventApi {
      late EventDetails original;
      bool done=false;
      @override Future<EventDetails> getEventDetails(int id) async => original;
      @override Future<void> finishEvent(int id) async {
        if (original.event.id!=id) throw StateError('Mauvais identifiant');
        done=true;
        original=original.copyWith(event:original.event.copyWith(status:EventStatusState.finished));
      }
    """)
    src=src.replace("final top=GlobalKey();","""await tester.pumpWidget(const MaterialApp(home:Scaffold()));
    final ctx=tester.element(find.byType(Scaffold));
    await tester.runAsync(() => precacheImage(details.event.imageProvider,ctx));
    final service=_LiveApi()..original=details;
    final repo=EventRepository(eventApi:service);
    await repo.fetchEventDetails(event.id);
    expect(repo.eventApi,same(service));final bloc=EventDetailsBloc(eventRepository:repo,eventParticipationRepository:_Participation(),eventId:event.id)..add(SubscribeToEvent());
    addTearDown(() {bloc.close();});
    await tester.pump();
    final top=GlobalKey();""",1)
    src=src.replace('value: EventRepository(eventApi: _LiveApi())','value: repo')
    src=src.replace('value: _Details(details)),\n              BlocProvider<MyPositionBloc>.value(value: _Position(gps))','value: bloc),\n              BlocProvider<MyPositionBloc>.value(value: _Position(gps))')
    src=src.replace("await capture(tester,top,'finish');\n         await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();","""
          await tester.tap(find.text('Terminer').last);
          await tester.pump(const Duration(milliseconds:500));
          await tester.pump(const Duration(milliseconds:500));
          await tester.pumpAndSettle();
          expect(service.done,isTrue,reason:bloc.state.toString());
          expect(bloc.state.eventDetails?.event.status,EventStatusState.finished);
          await tester.pump(const Duration(milliseconds:540));
          await capture(tester,top,'extra-finish');""")
    return src


def agenda():
    src=(app/'test/presentation/agenda.dart').read_text().replace("import '../../tool/presentation/","import '")
    src=src.replace("visual_helpers.dart';","visual_helpers.dart' show loadVisualFonts;")
    src=re.sub(r"import '(\.\./[^']+)'",r"import '../\1'",src)
    src=src.replace("import 'media.dart'","import '../media.dart'")
    src=src.replace("import 'capture.dart';","""import 'capture.dart';
    import 'stills.dart' show capture;
    import '../../../test/waitlist_test.dart' show fixture;
    import 'package:cached_network_image/cached_network_image.dart';
    import 'package:hollybike/event/types/event_details.dart';
    import 'package:hollybike/app/app_router.gr.dart';
    import 'package:hollybike/event/screens/event_details_screen.dart';
    import 'package:hollybike/journey/service/journey_repository.dart';
    import 'package:hollybike/event/services/participation/event_participation_repository.dart';
""")
    src=src.replace('  late final past = [',"""  @override
    Future<EventDetails> getEventDetails(int id) async {
       final old = await super.getEventDetails(id);
       final participants=(await pass.getParticipations(1,0,6)).items;
       return old.copyWith(event:old.event.copyWith(status:EventStatusState.scheduled),
          previewParticipantsCount:6,previewParticipants:participants);
    }
    late Pass pass;
    late final past = [""")
    src=src.replace("  final gallery = Pass(raw);", "  final gallery = Pass(raw);\n    club.pass=gallery;\n    for (var i=0;i<6;i++) {\n      final image=ResizeImage(CachedNetworkImageProvider(gallery.user(i).profilePicture!),width:36);\n      await cacheCampaign(t,image,'photos/portraits/${i+1}.jpg',width:180);\n    }\n    ")
    src=src.replace("'/ride-polls' => await polls.load(),","'/ride-polls' => await polls.load(),\n      '/events/1/waitlist' => {...fixture(),'people':null,'bikes':null,'registered':6,'motorcycles':6,\n        'joined':true,'waiting':0,'now':DateTime.now().millisecondsSinceEpoch,\n        'start':club.events.first.startDate.millisecondsSinceEpoch},\n    ")
    src=src.replace('class _Auth extends','class _Journeys extends Fake implements JourneyRepository {}\nclass _Auth extends')
    src=src.replace('    routes: [','''    routes: [
      NamedRouteDef(name:EventDetailsRoute.name,path:'/event-details',
        builder:(ctx,data){
          final args=data.argsAs<EventDetailsRouteArgs>();
          return EventDetailsScreen(event:args.event,animate:args.animate,landing:args.landing).wrappedRoute(ctx);
        }),
    ''')
    src=src.replace('RepositoryProvider<ImageRepository>.value(', '''
      RepositoryProvider<JourneyRepository>.value(value:_Journeys()),
      RepositoryProvider<EventParticipationRepository>.value(value:EventParticipationRepository(eventParticipationsApi:gallery)),
      RepositoryProvider<ImageRepository>.value(
    ''')
    return src[:src.index('  if (afterLogin)')]+"""
      await tap('Préparer mon départ');
      expect(find.text('Avant le départ'),findsOneWidget);
      await capture(t,key,'extra-depart');
      await tap('Voir la sortie');
      await wait();
      expect(find.byType(EventDetailsScreen),findsOneWidget);
      expect(find.text('Aperçu'),findsOneWidget);
      expect(find.textContaining('Liste indisponible'),findsNothing);
      await capture(t,key,'extra-fiche');
      await t.pumpWidget(const SizedBox.shrink());
      client.dio.close();
      library.dispose();
      router.dispose();
    }
    """


def expense(folder):
    # Reuse the campaign's fictional proof template for this particular amount.
    record=dict(code='HB-CAFÉ', title='La route du Galibier', date='29/12/2026 · 09 h 15',
                amount=1001, name='Café',description='Trois cafés avant le départ')
    ticket=subprocess.check_output(['node','marketing/demo/extras_media.mjs'],
           input=json.dumps([record]).encode(),cwd=root)
    path=root/'marketing/output/presentation-client/raw/mobile/justificatif-cafe.jpg'
    path.write_bytes(base64.b64decode(json.loads(ticket)[0]))
    src=prepare('expense_sharing',folder).read_text().replace('../stills.dart','stills.dart')
    src="""import 'dart:io';
    import 'package:image_picker_platform_interface/image_picker_platform_interface.dart' as pick;
    import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
    """ + src
    src=src.replace('class _Api extends Fake implements EventApi {',"""
    final file=File('../../marketing/output/presentation-client/raw/mobile/justificatif-cafe.jpg').absolute;
    class _Picker extends pick.ImagePickerPlatform {
      @override Future<pick.XFile?> getImageFromSource({
        required pick.ImageSource source,
        pick.ImagePickerOptions options=const pick.ImagePickerOptions(),
      }) async => pick.XFile(file.path);
    }
    class _Api extends Fake implements EventApi {
      @override Future<EventExpense> uploadExpenseProof(int id,File photo) async {
        expect(photo.path,file.path);
        expect(expense!.id,id);
        return expense=expense!.copyWith(proof:'https://demo.invalid/justificatif.jpg');
      }
    """)
    return src.replace("await tester.tap(find.byTooltip('Fermer').last);await tester.pumpAndSettle();","""
      final old=pick.ImagePickerPlatform.instance;
      pick.ImagePickerPlatform.instance=_Picker();
      addTearDown((){pick.ImagePickerPlatform.instance=old;});
      final ctx=tester.element(find.byType(ImagePickerModal));
      await tester.runAsync(() => precacheImage(photoPreviewProvider(file,PhotoPurpose.receipt),ctx));
      await tester.tap(find.text('Galerie'));
      await tester.pumpAndSettle();
      final join=find.text('Joindre le justificatif');
      await tester.ensureVisible(join);
      await tester.pumpAndSettle();
      await capture(tester,key,'extra-ticket');
      await tester.tap(join);
      await tester.pumpAndSettle();
      expect(api.expense!.proof,isNotNull);
      final result=find.text('Justificatif joint');
      await tester.ensureVisible(result);
      await tester.pumpAndSettle();
      expect(result.hitTestable(),findsOneWidget);
      await capture(tester,key,'extra-joined');
    """)


def directions():
    src=(app/'test/event/home_test.dart').read_text()
    src=src.replace("import 'poll_fixture.dart';","import '../../../test/event/poll_fixture.dart';")
    src=src.replace("import 'visual_helpers.dart';","import 'stills.dart';")
    src=src.replace("DateTime.now()\n              .add(const Duration(days: 1))\n              .copyWith(hour: 14, minute: 5)","DateTime(2027,5,16,8,45)")
    src=src.replace("find.textContaining('14:05')","find.textContaining('08:45')")
    src=src.replace("'latitude': 45.57529,","'latitude': 45.56,")
    src=src.replace("'longitude': 5.91666,","'longitude': 5.92,'place_name':'Place des Éléphants',")
    src=src.replace("find.text('Chambéry'), findsOneWidget", "find.textContaining('Chambéry'), findsOneWidget")
    return src.replace("await capture(t, key, 'home-directions');", "await capture(t,key,'extra-directions');")


def weather(folder):
    src=prepare('guide_dashboard',folder).read_text().replace('../stills.dart','stills.dart')
    i=src.index('      t.binding.handleAppLifecycleStateChanged',src.index('weather requires consent'))
    j=src.index('    },\n  );',i)
    return src[:i]+"""
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      t.view.devicePixelRatio=1;
      t.view.physicalSize=const Size(390,815);
      addTearDown(t.view.reset);
      final key=GlobalKey();
      final stream=StreamController<gps.Position>.broadcast();
      final requests=<Pending>[];
      await t.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(
        debugShowCheckedModeBanner:false,
        theme:HollyTheme.dark,
        home:GuidancePage(
          title:'Traversée de la Chartreuse',
          route:route,
          clock:()=>DateTime.fromMillisecondsSinceEpoch(feed.now),
          positions:stream.stream,
          onlineMap:true,
          conditions:(){
            final source=Pending();
            requests.add(source);
            return source;
          },
        ),
      )));
      await t.pump();
      expect(requests.single.weatherRequested,isFalse);
      stream.add(gps.Position(
        longitude:6,latitude:45+60/111195,accuracy:4,speed:0,speedAccuracy:.2,heading:0,headingAccuracy:1,
        altitude:100,altitudeAccuracy:1,timestamp:DateTime.fromMillisecondsSinceEpoch(feed.now-1000),
      ));
      await t.pump();
      final traffic=GuideConditionsService(feed.TestBulletin([]),client:MockClient((r) async=>feed.weatherResponse(r)));
      final report=await t.runAsync(() => traffic.load(approach(60),feed.now,weather:false));
      requests.single.response.complete(report!);
      traffic.close();
      await t.pump();
      await t.tap(find.text('Météo +'));
      await t.pump();
      await t.pump(const Duration(milliseconds:400));
      GuideDetails details()=>t.widget<GuideDetails>(find.byType(GuideDetails));
      expect(details().scene.weatherEnabled,isFalse);
      await capture(t,key,'extra-sky');
      await t.tap(find.text('Météo sur le trajet'));
      await t.pump();
      expect(requests.last.weatherRequested,isTrue);
      requests.last.response.complete(conditions);
      await t.pump();
      await t.pump(const Duration(milliseconds:350));
      expect(details().scene.weatherEnabled,isTrue);
      expect(details().scene.weather,isNotNull);
      expect(find.textContaining('passage estimé'),findsWidgets);
      await capture(t,key,'extra-forecast');
      await t.ensureVisible(find.text('Radar des précipitations'));
      await t.pump();
      await t.tap(find.text('Radar des précipitations'));
      await t.pump();
      await t.pump(const Duration(milliseconds:350));
      expect(details().radar,isTrue);
      await capture(t,key,'extra-radar');
      await t.tap(find.byTooltip('Retour au guidage'));
      await t.pump();
      expect(t.widget<GuidePanel>(find.byType(GuidePanel)).radar,isTrue);
      await t.pumpWidget(const SizedBox());
      await stream.close();
    """+src[j:].replace("    },\n  );","    },variant:TargetPlatformVariant.only(TargetPlatform.linux),\n  );",1)


def main():
    suites={'directions':'Accueil de la sortie Préparatifs','weather':'weather requires consent','expense':'Sortie → créer une dépense','trip':'Création, réservation','status':'Suivi de la sortie et état GPS à 411','agenda':'Agenda et recherche'}
    names=sys.argv[1:] or list(suites)
    with tempfile.TemporaryDirectory(dir=film,prefix='followup_') as path:
        folder=Path(path)
        common(folder)
        for name in names:
            code={'directions':directions,'weather':lambda:weather(folder),'expense':lambda:expense(folder),'trip':booking,'status':lambda:status(folder),'agenda':agenda}[name]()
            (folder/f'{name}.dart').write_text(code)
        driver=folder/'session.dart'
        driver.write_text("import 'package:flutter_test/flutter_test.dart';\n"
          + "".join(f"import '{name}.dart' as s{i};\n" for i,name in enumerate(names))
          + "void main(){TestWidgetsFlutterBinding.ensureInitialized();\n"
          + "".join(f"group('suite{i}',s{i}.main);\n" for i in range(len(names)))
          + "}\n")
        subprocess.run(["flock",str(root/"marketing/.cache/app.lock"),"nice","flutter","test","--no-pub","--concurrency=1","-r","expanded","--name","|".join(f'^suite{i} (?:{suites[name]})' for i,name in enumerate(names)),str(driver.relative_to(app))],cwd=app,check=True)
if __name__=='__main__':main()
