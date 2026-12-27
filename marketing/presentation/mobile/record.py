"""Replay selected UI tests with camera marks. No test or app code is edited."""
from pathlib import Path
import tempfile, sys, re, subprocess, os
base = Path(__file__).resolve().parent
app = base.parents[2] / "packages/app"
film = app / "tool/presentation"
suites = {
 "theme":"Connexion unique pendant la requête|Connexion compacte",
 "auth/session_recovery":"a locked phone only offers|reconnect requires explicit confirmation",
 "film_import":"Film vide depuis l’accueil",
 "ride_poll":"start a new club poll|club member votes|owner compares results and confirms a different option · night",
 "waitlist":"Choisir une selle disponible|Liste, proposition automatique et confirmation · dark|Organisateur, quotas et exceptions|Décliner nécessite confirmation",
 "trip":"Voyage, horaires et édition · night|Création, réservation, répartition",
 "group_board_actions":"roster centers attendance|the embedded board",
 "road_check":"a marker, its forecast|road check, alternative and retry in dark",
 "route_weather_screen":"Sans WebView, les passages",
 "guide_dashboard":"group guidance with traffic and weather · nuit",
 "guide_detour":"fuel confirmation leaves GPS controls usable at Size\\(393",
 "radar":"Commandes du radar, lecture, légende et textes agrandis · false",
 "crew_watch":"regrouping and marshal alerts · night",
 "guide_lifecycle":"a pending return is cancelled on pause",
 "guide_exit":"back and close ask the same question",
 "ride_group":"group overview distinguishes|assignment identifies|personal ETA is|five live options",
 "weather_forecast":"Départ, rafales|Voyage de deux jours",
 "expense_sharing":"Bilan et répartition · night|Sortie → créer une dépense",
 "notification_center":"Inbox, reading, filters and settings · dark",
 "ride_settings":"Aperçu et réglages lisibles · dark",
 "profile_modal":"Un seul compte, thème|Le premier compte enregistré|Déconnexion ciblée",
 "edit_profile_screen":"Édition et changement de mot de passe · nuit|Le choix de la photo conserve",
 "photo_import":"Le cadrage circulaire|Profil · aperçu|Souvenirs · sélection multiple et retrait individuel · nuit|Aperçu unique et abandon · (cover|ride)",
 "event/participants_screen":"registered members use the full count|only available club",
 "ride_debrief":"recorded ride → inspect turns → group → individual · night",
 "maintenance":"Carnet, correction et formulaire · night",
 "rider":"Carnet, garage et badges · night|Badges · niveaux, filtres|Historique → sélectionner|Départements · tri|Pays · carte et sources|Cols · le lieu|Modifier une fiche, annuler|Le filtre privé isole",
 "solo_history":"Private history · jour",
 "profile_journeys":"Trajets du profil · nuit|Recherche différée, tri sur le serveur|Exporter lance le GPX uniquement",
 "agenda":"Agenda et recherche",
 "event/gallery_layout":"Galerie · 16 photos · 390",
 "event/gallery_layout_mine":"Galerie · 16 photos · 390",
 "event/draft_creation":"Sonder le club reprend|Les places, le budget",
 "event/photo_details":"Fiche photo · nuit|Erreur, nouvel essai, puis photo personnelle",
 "event/details_spacing":"Fiche dark 411|Bilan et étapes dark 411|Les nouvelles participations partagent|Préparation groupée d’un voyage · 390|Groupe après la sortie · light · 390|Suivi de la sortie et état GPS à 411",
}
# Use the same widget actions and expectations as CI. A missing mark fails
# during preparation if the underlying test changes, never during the edit.
def prepare(name, target):
    src = app / "test" / (name + "_test.dart")
    code = src.with_name('gallery_layout_test.dart').read_text() if name.endswith('_mine') else src.read_text()
    def replace(x,y, count=-1):
        nonlocal code
        if x not in code: raise ValueError(f"{name} · missing {x}")
        code = code.replace(x,y,count)
    def mark(x,label,fixture="t, key",before=False):
        camera = f"await capture({fixture}, '{label}');"
        replace(x, (camera+"\n"+x) if before else (x+"\n"+camera),1)
    def imp(m):
        path=m[1]
        if ':' in path: return m.group(0)
        ref = film / 'stills.dart' if path.endswith('visual_helpers.dart') else src.parent / path
        return f"import '{os.path.relpath(ref,target)}'"
    code=re.sub(r"import '([^']+)'",imp,code)
    if name=="ride_poll":
        mark("await tap(t, find.text('Nouveau sondage'));","new-poll")
        mark("await tap(t, find.text('Ajouter une date'));","poll-calendar")
        mark("await tap(t, find.text('Valider la destination'));","poll-place",before=True)
        mark("expect(club.spec['title'], 'Couleurs du Vercors');","published")
        replace("await show(\n        t,\n        PollPage(", "final key = await show(\n        t,\n        PollPage(")
        mark("await tap(t, find.text('La traversée des Bauges'));","poll-list",before=True)
        mark("await tap(t, find.text('La traversée des Bauges'));","poll-member")
        mark("await tap(t, find.text('Je viens avec un passager'));","picks")
        mark("await tap(t, find.text('Modifier ma réponse'));","answer",before=True)
        mark("expect(find.text('Au-dessus de mon plafond'), findsOneWidget);","ceiling")
        mark("await tap(t, find.text('Aucune disponibilité'));","absence")
        mark("await tap(t, find.text('Retirer ma réponse'));","undo-vote")
        mark("expect(club.opened, 51);","draft")
        needle="await capture(t, key, 'results-$mode');"
        replace(needle,needle+"""final scroll=find.byType(Scrollable).first;
          await t.scrollUntilVisible(find.text('Clore sans créer de sortie'),250,scrollable:scroll);
          await tap(t,find.text('Clore sans créer de sortie'));await capture(t,key,'stop-poll');
          await t.binding.handlePopRoute();await t.pumpAndSettle();
          await t.scrollUntilVisible(find.text('Modifier ma réponse'),-250,scrollable:scroll);""")
    elif name=="waitlist":
        replace("case 'limits':", """case 'first': (data['queue'] as List).first['priority']=true; case 'extend': (data['queue'] as List).last['deadline']=now + 7200000 + 90*60000; case 'limits':""")
        replace("data['joined'] = true;", """data['joined']=true; data['registered']+=1; data['held']=0; data['heldBikes']=0; if(pilot==null) data['motorcycles']+=1;""",1)
        replace("await _mount(tester, source, day: true);","final key=await _mount(tester, source, day: true);",1)
        mark("await tap(tester, '1 selle disponible');","option","tester, key")
        mark("await tap(tester, 'Avec Anouk');","passenger","tester, key")
        mark("expect(source.accepted, 52);","joined","tester, key")
        mark("await tap(tester, 'Proposer ma selle');","seat","tester, key")
        mark("expect(source.changes.last, {\n      'action': 'limits',","saved-capacity","tester, key",before=True)
        mark("await tap(tester, 'Donner la priorité');","priority","tester, key")
        mark("await tap(tester, 'Prolonger');","extended","tester, key")
        replace("await _mount(tester, source);\n      await tap(tester, 'Décliner');","final key=await _mount(tester, source); await tap(tester,'Décliner');await capture(tester,key,'decline');")
        needle="expect(source.changes.last, {'action': 'extend', 'request': 53});"
        replace(needle,needle+"""await tap(tester,'Retirer');await capture(tester,key,'remove-wait');await tap(tester,'Annuler');""")
    elif name=="trip":
        mark("await tap('Ajouter une réservation');","trip-types","tester,key")
        mark("await tap('Réservation confirmée');","trip-hotel","tester,key")
        mark("await tap('Enregistrer la journée');","trip-saved","tester,key")
        mark("await tap('Supprimer la journée');","trip-confirm","tester,key")

        replace("expect(changes.single['revision'], 2);", """await tester.ensureVisible(find.text('Briançon par le Galibier')); await tester.pumpAndSettle();await capture(tester,key,'day-saved');expect(changes.single['revision'],2);""")
        replace("Nouvelle étape","Briançon par le Galibier")
    elif name=="ride_group":
        needle="await capture(tester, key, 'groupe-live');"
        replace(needle,needle+"""await tester.tap(find.text('Mon rythme')); await tester.pumpAndSettle(); await capture(tester,key,'pace'); await tester.tap(find.text('Mon rythme')); await tester.pumpAndSettle();""")
        mark("expect(find.text('Marine'), findsNothing);","help","tester, key")
        mark("expect(find.text('Nina'), findsNothing);","late","tester, key")
        mark("await tester.tap(find.text('Remplacer Camille'));","replace","tester, key",before=True)
    elif name=="weather_forecast":
        mark("expect(reading('4°C'), findsOneWidget);","arrival")
    elif name=="expense_sharing":
        mark("await tester.scrollUntilVisible(\n        find.text('Part de Julie'),","expense-main","tester, key",before=True)
        mark("expect(find.textContaining('Reste à répartir'), findsOneWidget);","expense-check","tester, key")
        code="import 'package:hollybike/event/widgets/expenses/expense_actions.dart';\n"+code
        mark("await tester.tap(find.text('Enregistrer'));","equal","tester,key",True)
        needle="expect(find.text('Café'), findsOneWidget);"
        replace(needle,needle+"""
          await tester.ensureVisible(find.byType(ExpenseActions).first);await tester.pumpAndSettle();await capture(tester,key,'expense-list');
          await tester.tap(find.byType(ExpenseActions).first);await tester.pumpAndSettle();await capture(tester,key,'expense-menu');
          await tester.tap(find.text('Ajouter un justificatif'));await tester.pumpAndSettle();await capture(tester,key,'expense-proof');
          await tester.tap(find.byTooltip('Fermer').last);await tester.pumpAndSettle();
        """)
    elif name=="notification_center":
        mark("await t.tap(find.text('Enregistrer'));\n      await t.pumpAndSettle();\n      expect(demo.actions.single['settings']['quiet'], true);","quiet",before=True)
        mark("expect(find.text('Tout est lu'), findsOneWidget);","all-read")
        mark("expect(find.text('À lire · 1'), findsOneWidget);","unread")
    elif name=="ride_settings":
        mark("await capture(t, device.imageKey, 'ride-settings-$theme');","cockpit","t, device.imageKey")
        replace("await capture(t, device.imageKey, 'cockpit');", """await _tap(t, find.text('Guidage'));
        await capture(t,device.imageKey,'cockpit');
        await _tap(t,find.byTooltip('Voir sur écran verrouillé'));
        await capture(t,device.imageKey,'lock');
        await _tap(t,find.byTooltip('Voir l’aperçu complet'));""")
        mark("await _tap(t, find.text('Présentation'));\n      expect(t.takeException(), isNull);","modes","t, device.imageKey")
        replace("await t.scrollUntilVisible(\n        find.text('Voix et intercom').hitTestable(),","""await t.scrollUntilVisible(find.text('Métriques du suivi GPS'),220,scrollable:find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await capture(t,device.imageKey,'metrics');
        await t.scrollUntilVisible(
        find.text('Voix et intercom').hitTestable(),""")
        replace("""expect(t.takeException(), isNull);
      expect(device.calls, ['read']);
    });""","""expect(t.takeException(), isNull);
      await capture(t,device.imageKey,'phone');
      await _tap(t,find.text('Voix et intercom'));
      await capture(t,device.imageKey,'headset');
      expect(device.calls, ['read']);
    });""")
    elif name=="profile_modal":
        replace("camille.martin","camille.roche")
        mark("expect(find.text('E10'), findsOneWidget);","fuel-selected")
        code="import 'package:hollybike/profile/widgets/profile_bottom_bar_button.dart';\n"+code
        replace("              home: Scaffold(\n                body: Builder(","""              home: Scaffold(
            bottomNavigationBar:const SafeArea(child:SizedBox(height:58,child:Center(child:ProfileBottomBarButton(size:32,color:Colors.teal)))),
                body: Builder(""",1)
        replace("await t.tap(find.byIcon(Icons.settings_rounded));","await t.longPress(find.byType(ProfileBottomBarButton));",1)
    elif name=="edit_profile_screen":
        replace('Camille V.', 'Camille Roche')
    elif name=="photo_import":
        replace("assets/images/placeholder_profile_picture.jpg","tool/studio/data/rider0.jpg")
        replace("'spring', 'autumn', 'winter'","'galibier', 'grave', 'alpages'")
        replace("assets/images/placeholder_event_image_$season.jpg","tool/studio/data/$season.jpg")
        mark("expect(await t.runAsync(state.png), orderedEquals(original));","portrait-centered")
        mark("expect(t.widget<PhotoImportOptions>(audience).isImagesPublic, !public);","private")
        mark("expect(find.textContaining('retirées avant l’envoi'), findsOneWidget);","location")
    elif name=="event/participants_screen":
        replace("La table des huit · Démo","La traversée des Bauges")
        mark("expect(find.text('Camille Roche'), findsNothing);","member","tester, key")
        code="""import '../media.dart' show cacheCampaign;
import 'package:cached_network_image/cached_network_image.dart';
"""+code
        replace("final base = EventDetails.empty();","""final base = EventDetails.empty();
        final lens=GlobalKey();
        for(var i=1;i<=16;i++) {
          final p=ResizeImage(CachedNetworkImageProvider('https://demo.invalid/portrait/$i.jpg'),width:42);
          await cacheCampaign(tester,p,'photos/portraits/$i.jpg',width:180);
        }""",1)
        replace("username: name),","username:name,profilePicture:'https://demo.invalid/portrait/${index+1}.jpg'),",1)
        replace("        child: MaterialApp(\n          theme: HollyTheme.dark,","        child: RepaintBoundary(key:lens,child:MaterialApp(debugShowCheckedModeBanner:false,\n          theme: HollyTheme.dark,",1)
        replace("    );\n    await tester.pumpAndSettle();\n    await tester.runAsync(","    ));\n    await tester.pumpAndSettle();\n    await tester.runAsync(",1)
        needle="await capture(tester, key, 'inscrits');"
        replace(needle,needle+"""
          await tester.tap(find.byTooltip('Actions participant').hitTestable().first); await tester.pumpAndSettle();
          await capture(tester,lens,'participant-menu');
          await tester.tap(find.text('Nommer organisateur de la sortie'));
          await tester.pumpAndSettle();await capture(tester,lens,'promote');
          await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Actions participant').hitTestable().first); await tester.pumpAndSettle();
          await tester.tap(find.text('Retirer de la sortie'));await tester.pumpAndSettle();
          await capture(tester,lens,'remove-member');
          await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();
        """)
    elif name=="profile_journeys":
        replace("Les quais en habits de fête · Démo","Les quais en habits de fête")
        replace("Charlie","Camille")
        replace("export: true, width: 320","export: true, width: 390")
        mark("expect(find.text('Col du Granier'), findsOneWidget);","found-col","t,demo.key")
    elif name=="ride_debrief":
        mark("expect(find.text('Portion 1 sur 12'), findsOneWidget);","sector")
    elif name=="maintenance":
        mark("expect(source.last?['reading'], 18860);","odometer","tester, key")
        mark("await tap(find.text('Confirmer'));\n      expect(source.last?['reading'], 18860);","odometer-edit","tester, key",before=True)
    elif name=="rider":
        replace("await render(tester, source);\n    await tester.tap(find.byType(Tab).at(1));","final key=await render(tester, source);\n    await tester.tap(find.byType(Tab).at(1));",1)
        mark("await tap(find.text('Archiver la moto'));","archive-bike","tester, key")
        mark("await tap(find.text('Modifier la fiche'));","bike-sheet","tester, key")
        mark("await tap(find.text('Utiliser cette moto'));","switch-bike","tester, key")
        mark("expect(find.text('1 résultat'), findsOneWidget);","department")
        mark("expect(find.text('Carnet de légende'), findsOneWidget);","series")
        mark("await tap(find.text('À gagner'));","future")

        # No stock landscape photo in the bike thumbnail.
        replace("final source = _Fake(_data(cover: photo));","final source = _Fake(_data());")
        code=re.sub(r"      final bike = tester.widget<Garage>\(find.byType\(Garage\)\).book.active!;.*?await tester.pumpAndSettle\(\);\n      await capture", "      await capture",code,flags=re.S)
    elif name=="event/draft_creation":
        replace("await tester.pageBack();","await tester.binding.handlePopRoute();")
        replace("DateTime.now().add(Duration(days: past ? -5 : 10))","DateUtils.dateOnly(DateTime.now()).add(Duration(days: past ? -5 : 10,hours:9,minutes:30))")

        replace("await _tap(tester, 'Ajouter');","await capture(tester,lens,'budget-value'); await _tap(tester, 'Ajouter');",1)
        code="import '../stills.dart';\n"+code
        replace("void main() {","late GlobalKey lens; void main() { TestWidgetsFlutterBinding.ensureInitialized(); loadVisualFonts();")
        replace("await tester.pumpWidget(\n    MultiRepositoryProvider(","lens=GlobalKey(); await tester.pumpWidget(\n    RepaintBoundary(key:lens,child:MultiRepositoryProvider(")
        replace("  );\n  await tester.pumpAndSettle();","  ));\n  await tester.pumpAndSettle();",1)
        replace("MaterialApp.router(","MaterialApp.router(debugShowCheckedModeBanner:false,localizationsDelegates: GlobalMaterialLocalizations.delegates,supportedLocales:const[Locale('fr','FR')], locale:const Locale('fr','FR'),")
        for label,marker in [('Récapitulatif','before-launch'),('Places','limits'),('Rendez-vous','edit-ride'),('Budget','plan'),('Ajouter','plan-saved'),('Parcours','steps'),('Ajouter une étape','routes')]:
            mark("await _tap(tester, '"+label+"');",marker,"tester,lens")

        mark("await _tap(tester, 'Publier');","publish","tester,lens",True)
        needle="expect(find.text('Réutiliser'), findsOneWidget);"
        replace(needle,needle+""" for(final (choice,mark) in [('Créer','build'),('Réutiliser','library'),('Importer','import')]){await _tap(tester,choice);await capture(tester,lens,mark);await _tap(tester,'Changer de source');}""")
    elif name=="event/photo_details":
        code="import 'dart:io';\n"+code
        replace("final data = await rootBundle.load(\n      'assets/images/placeholder_event_image_summer.jpg',\n    );","final data=ByteData.sublistView(File('tool/studio/data/galibier.jpg').readAsBytesSync());")
        if "import 'dart:typed_data';" not in code: code="import 'dart:typed_data';\n"+code
        replace("Les balcons du lac d’Annecy","Au-dessus de Valloire")
        replace("Col de la Forclaz","Col du Galibier")
        for a,b in [("Talloires-Montmin","Valloire"),("Haute-Savoie","Savoie"),("1150.0","2642.0"),("45.8081","45.064"),("6.2445","6.407")]:replace(a,b)
        replace("expect(repo.ids, isEmpty);","expect(repo.ids,isEmpty); if(index==0){await capture(tester,key,'gallery-portrait');}")
        mark("await capture(tester, key, 'details-$name');","passage-entry","tester, key")
        mark("expect(images.downloads, [1]);","downloaded","tester, key")
        mark("await tester.tap(find.text('Supprimer'));","delete-photo","tester, key")
        replace("await capture(tester, key, 'delete-photo');","await tester.pumpAndSettle(); await capture(tester, key,'delete-photo');")
    elif name=="event/details_spacing":
        code="""import '../media.dart' show cacheCampaign;
import 'package:cached_network_image/cached_network_image.dart';
"""+code
        replace("La dernière balade de l’année","Les rives du Bourget")
        replace("Le brunch des vignobles · Démo","Le brunch des vignobles")
        replace("Camille Martin","Camille Roche")
        replace("MinimalUser.empty().copyWith(id: i + 1),","MinimalUser.empty().copyWith(id: i + 1,username:const ['Camille Roche','Léa Martin','Jules Perrin','Noémie Roy'][i]),")
        code="import 'package:hollybike/app/holly_link.dart';\n"+code
        code="import 'package:hollybike/auth/types/auth_session.dart';\n"+code
        replace("startDate: DateTime.now().add(const Duration(days: 9)),","startDate: DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 9,hours:10)),")
        replace("exerciseDetails(event);","""const photo='https://demo.invalid/preview.png';
        Future<void> cachePreview(WidgetTester t) async => cacheCampaign(t,const CachedNetworkImageProvider(photo),'previews/lac.png');
        exerciseDetails(event,prepare:cachePreview,previewImage:photo);""")
        replace("exerciseFinishedDetails();","exerciseFinishedDetails(prepare:cachePreview,previewImage:photo);")
        replace("final key = await _renderDetails(\n        tester,\n        details,\n        _Events(),\n        mode,\n        width,\n        scale,\n      );","final lens=GlobalKey(); final key=await _renderDetails(tester,details,_Events(),mode,width,scale,overlayKey:lens,auth:_Account(PollAccount()..user=AuthSession(token:'',refreshToken:'',deviceId:'studio',email:'camille.roche@example.invalid',host:HollyLink.api)));")
        mark("expect(find.text('Signaler cette sortie').hitTestable(), findsOneWidget);",'actions','tester, lens')
        replace("'budget': 276","'budget': 26000")
        replace("formatEventMoney(-26244)","formatEventMoney(-520)")
        replace("_Details(EventDetails details)","@override bool get leaving=>false; _Details(EventDetails details)")
        needle="await capture(tester, lens, 'actions');"
        replace(needle,needle+"""
          await tester.tap(find.text('Me désinscrire')); await tester.pumpAndSettle();
          await capture(tester,lens,'leave-ride');
          await tester.tap(find.text('Rester inscrit'));await tester.pumpAndSettle();
          await tester.tap(actions);await tester.pumpAndSettle();
        """)
        replace("name: 'Trajet 2',","name: 'Les rives du Bourget',",1)
        needle="await capture(tester, key, 'suivi-${mode.name}-${width.round()}');"
        replace(needle,needle+"""
         await tester.tap(find.byTooltip('Organiser'));await tester.pumpAndSettle();
         await capture(tester,top,'organizer-menu');
         await tester.tap(find.text('Clôturer la sortie pour tous'));await tester.pumpAndSettle();
         await capture(tester,top,'finish');
         await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();
        """)
        replace("      final key = GlobalKey();\n      await tester.pumpWidget(\n        MaterialApp(\n          theme: HollyTheme.light,\n          darkTheme: HollyTheme.dark,\n          themeMode: mode,\n          home: MultiBlocProvider(","""      final top=GlobalKey();
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(debugShowCheckedModeBanner:false,builder:(_,c)=>RepaintBoundary(key:top,child:c),
              theme: HollyTheme.light,
              darkTheme: HollyTheme.dark,
              themeMode: mode,
              home: MultiBlocProvider(""",1)
        needle="      expect(find.text('0 photos').hitTestable(), findsOneWidget);"
        replace(needle,needle+"""
          await tester.pumpWidget(const SizedBox.shrink());
          final lens=GlobalKey();
          final rider=details.previewParticipants.first.copyWith(role:EventRole.organizer);
          final staged=details.copyWith(event:details.event.copyWith(status:EventStatusState.scheduled,startDate:DateUtils.dateOnly(DateTime.now()).add(const Duration(days:12,hours:9))),
            callerParticipation:rider.toEventCallerParticipation(),currentStepId:31,
            journeySteps:[for(final s in details.journeySteps)EventJourneyStep(id:s.id,journeyId:s.journeyId,name:s.name,position:s.position,isCurrent:s.id==31,journey:s.journey)]);
          await _renderDetails(tester,staged,_Events(),mode,width,scale,overlayKey:lens);
          final tools=find.byTooltip('Actions de l’étape');
          await tester.ensureVisible(tools.last);await tester.pumpAndSettle();await capture(tester,lens,'steps-list');
          await tester.tap(tools.last);await tester.pumpAndSettle();
          expect(find.text('Définir comme actuelle'),findsOneWidget);await capture(tester,lens,'current-step');
          await tester.tap(find.text('Renommer'));await tester.pumpAndSettle();await capture(tester,lens,'rename-step');
          await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();
        """)
    elif name in ["event/gallery_layout","event/gallery_layout_mine"]:
        code="import '../media.dart' show library;\n"+code
        replace("final dir = Platform.environment['HB_DEMO'];","""final files= <String>[
          for(var i=0;i<6;i++)'galibier-1-$i',
          for(var i=0;i<5;i++)for(var j=0;j<2;j++)'ride$i-1-$j',
        ];""")
        code=re.sub(r"final bytes = dir == null.*?readAsBytesSync\(\);","final bytes=File('$library/photos/albums/${files[i]}.jpg').readAsBytesSync();",code,flags=re.S)
        replace("targetWidth: 300","targetWidth: 384")
        replace("backgroundColor: theme.colorScheme.primary","backgroundColor: theme.scaffoldBackgroundColor")
        replace("await tester.tap(find.text('Ajouter'));","await capture(tester,key,'galerie-$width'); await tester.tap(find.text('Ajouter'));")
        replace("expect(tapped, isTrue);\n      await capture(tester, key, 'galerie-$width');","expect(tapped, isTrue);")
        if name.endswith("_mine"):
            replace("event_images_bloc.dart","event_my_images_bloc.dart")
            replace("event_images_event.dart","event_my_images_event.dart")
            replace("event_details_images.dart","event_details_my_images.dart")
            replace("EventImagesBloc","EventMyImagesBloc")
            replace("EventImagesEvent","EventMyImagesEvent")
            replace("EventDetailsImages","EventDetailsMyImages")
            replace("onAddPhotos: () => tapped = true","isImagesPublic:true")
            code=code.split("      expect(find.text('16 photos')")[0]+"""
      final photos=find.byType(EventImageWithLoader);
      expect(photos,findsWidgets);
      await capture(tester,key,'own-album');
      await tester.longPress(photos.first);
      await tester.pumpAndSettle();
      await capture(tester,key,'own-single');
      await tester.tap(photos.at(1));
      await tester.pumpAndSettle();
      await capture(tester,key,'own-two');
      await tester.tap(find.text('Supprimer').first);
      await tester.pumpAndSettle();
      await capture(tester,key,'own-delete');
      await tester.tap(find.text('Annuler').last);
      await tester.pumpAndSettle();
      expect(find.text('Supprimer les photos'),findsNothing);
    });
  }
}
"""
    elif name=="road_check":
        mark("expect(find.text('Rafales 78 km/h'), findsOneWidget);","road-gust","tester, key")
        mark("await tester.tap(button);\n      await tester.pumpAndSettle();\n      expect(find.text('Variante proposée'), findsOneWidget);","offer-variant","tester,key",before=True)
    elif name=="guide_dashboard":
        replace("await capture(t, key, 'trajet-$name');","""await capture(t,key,'trajet-$name');
          for(final focus in [GuideSection.group,GuideSection.weather,GuideSection.traffic,GuideSection.stops]){
            await render(GuideDetails(scene:frame,session:session,day:day,online:true,onlineMap:true,
              focus:focus,onClose:(){},onRefresh:(){},onWeather:(_){},onRadar:(_){},onMap:(_){},onFuel:(){},onGroup:(){},onPassage:(_){}));
            await capture(t,key,'guide-${focus.name}');
          }""")
    elif name=="guide_exit":
        replace("Future<void> open(WidgetTester t, [GuideRecording? recording]) async {","""late GlobalKey lens;
          Future<void> open(WidgetTester t, [GuideRecording? recording]) async {
          t.view.devicePixelRatio=1; t.view.physicalSize=const Size(390,844);addTearDown(t.view.reset);lens=GlobalKey();""")
        replace("      MultiProvider(","      RepaintBoundary(key:lens,child:MultiProvider(",1)
        replace("    );\n    unawaited(","    ));\n    unawaited(",1)
        replace("child: MaterialApp(","child: MaterialApp(debugShowCheckedModeBanner:false,",1)
        mark("expect(find.byType(GuideDetails), findsOneWidget);","real-details","t,lens")
        mark("expect(stop, findsOneWidget);","leave-guide","t,lens")
        needle="await capture(t,lens, 'real-details');"
        replace(needle,needle+"""await t.ensureVisible(find.text('Voix et intercom'));await t.tap(find.text('Voix et intercom'));await t.pumpAndSettle();await capture(t,lens,'guide-audio');""")
    elif name=="guide_detour":
        code="import '../stills.dart';\nimport 'package:hollybike/theme/holly_theme.dart';\n"+code
        replace("void main() {","void main() {TestWidgetsFlutterBinding.ensureInitialized();loadVisualFonts();")
        replace("Station de test","Station du lac")
        replace("final original = plan();","final original = plan(); final lens=GlobalKey();")
        replace("        MaterialApp(\n          home: MediaQuery(","        RepaintBoundary(key:lens,child:MaterialApp(debugShowCheckedModeBanner:false,theme:HollyTheme.dark,\n          home: MediaQuery(",1)
        replace("      );\n      await t.pump();\n      stream.add(club.myFix());","      ));\n      await t.pump();\n      stream.add(club.myFix());",1)
        mark("await t.ensureVisible(station);","station","t,lens")
        mark("final feedback = find.byType(GuideFeedbackBanner);","stop-added","t,lens")
    elif name=="guide_lifecycle":
        replace("Future<void> _open(","late GlobalKey lens; Future<void> _open(")
        replace("  await t.pumpWidget(\n    MaterialApp(","""  t.view.devicePixelRatio=1; t.view.physicalSize=const Size(390,844);addTearDown(t.view.reset);
          lens=GlobalKey();await t.pumpWidget(RepaintBoundary(key:lens,child: MaterialApp(debugShowCheckedModeBanner:false,""",1)
        replace("  );\n  await t.pump();\n  await t.pump();\n}","  ));\n  await t.pump();\n  await t.pump();\n}",1)
        mark("expect(find.textContaining('connexion'), findsOneWidget);","detour","t,lens")
        mark("expect(find.text('Auto'), findsOneWidget);","detour-live","t,lens")
    elif name=="radar":
        mark("await t.tap(find.byTooltip('Mettre en pause'));","radar-playback","t,key",True)
        replace("Size(wideText ? 320 : 390, 630)","Size(wideText ? 320 : 390, 844)")
        replace("home: Scaffold(\n              body: SingleChildScrollView(","home: RepaintBoundary(key:key,child:Scaffold(\n              body: SingleChildScrollView(")
        replace("                      key: key,","")
        replace("            ),\n          ),\n        );\n        await t.pumpAndSettle();","            )),\n          ),\n        );\n        await t.pumpAndSettle();",1)
        mark("expect(p.playing, isFalse);\n        p.complete(end - 7200, ok: false);","radar-opacity","t,key",True)
        replace("await capture(t,key, 'radar-opacity');","""await t.drag(find.byType(Slider).last,const Offset(-75,0)); await t.pump(const Duration(milliseconds:200));await capture(t,key,'radar-opacity');""")
    elif name=="crew_watch":
        mark("expect(find.text('Immobile · 2 min'), findsOneWidget);","meeting","tester,key")
    elif name=="theme":
        code="import '../../../test/presentation/agenda.dart' show openAgenda;\n"+code
        code=code.replace('ancien@exemple.invalid','camille.roche@club.example').replace('exemple.invalid','club.example').replace('example.invalid','club.example').replace('membre@club.invalid','camille.roche@club.example').replace('club.invalid','alpes.example').replace('Size(320, 680)','Size(390, 844)')
        replace("await tester.enterText(fields.last, ' alpes.example ');", """await tester.enterText(fields.last,' alpes.example ');
        await tester.tap(find.byTooltip('Valider le serveur'));await tester.pumpAndSettle();""",1)
        replace("await tester.tap(find.text('Envoyer'));","""await tester.tap(find.text('Envoyer'));
          await tester.pump();
          for(int i=0;i<8;i++){await tester.pump(const Duration(milliseconds:90));}
          expect(find.text('Un email de réinitialisation vous a été envoyé.'),findsOneWidget);
          await capture(tester,key,'reset-sent');""",1)
        replace("await tester.pumpWidget(\n        MultiBlocProvider(","""bool connected = false;
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(key:key, child:MultiBlocProvider(""",1)
        replace("theme: HollyTheme.light,\n            home: LoginScreen(onAuthSuccess: () {}),\n          ),\n        ),",
                """debugShowCheckedModeBanner:false, theme:HollyTheme.dark,
                home:LoginScreen(onAuthSuccess:(){ connected=true; }),
              ),
            )),""",1)
        replace("demo@club.example","camille.roche@club.example",1)
        replace("await tester.enterText(find.byType(TextFormField).at(1), 'demo');",
                """await tester.enterText(find.byType(TextFormField).at(1), 'Exemple visuel');
          await tester.pumpAndSettle();
          await capture(tester,key,'login-data');
          await tester.tap(find.byTooltip('Afficher le mot de passe'));await tester.pumpAndSettle();
          expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText,isFalse);
          await capture(tester,key,'login-eye');
          await tester.tap(find.byTooltip('Masquer le mot de passe'));await tester.pumpAndSettle();
          expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText,isTrue);
          """,1)
        replace("expect(auth.submissions, 2);","""expect(auth.submissions, 2);
          stream.add(AuthConnected(authSession:AuthSession(host:'https://club.example',
            deviceId:'local',token:'',refreshToken:'',email:'camille.roche@club.example')));
          await tester.pumpAndSettle();expect(connected,isTrue);
          await openAgenda(tester,afterLogin:true);""",1)
    elif name=="auth/session_recovery":
        code="import '../stills.dart';\nimport '../capture.dart' show mount;\n"+code
        replace("void main() {","void main() { TestWidgetsFlutterBinding.ensureInitialized(); loadVisualFonts();")
        for enabled in ['false','true']:
            start=code.index('    await tester.pumpWidget(')
            end=code.index('    );',start)+6
            replace(code[start:end],"""    final key=await mount(tester,BlocProvider<AuthBloc>.value(
              value:auth,child:const Scaffold(body:SafeArea(child:Center(child:SessionRecovery(canReconnect:""" +
              enabled + """))))));
            """,1)
        mark("expect(find.text('Se reconnecter'), findsNothing);","locked","tester,key")
        mark("await tester.tap(find.text('Se reconnecter'));","recover","tester,key",True)
        mark("expect(find.textContaining('balades et photos'), findsOneWidget);","recover-confirm","tester,key")
    elif name=="film_import":
        code="import 'dart:async';\nimport '../stills.dart';\nimport 'package:hollybike/journey/film/film_path.dart';\n"+code
        replace("class _Film extends FakeFilm {","""class _Film extends FakeFilm {
          final validation = Completer<bool>();
          @override
          Future<bool> current(RideFilm film) => validation.future;
        """)
        replace("void main() {","late ui.Image coverImage; late GlobalKey lens; void main() { TestWidgetsFlutterBinding.ensureInitialized(); loadVisualFonts();")
        replace("assets/images/placeholder_event_image_spring.jpg","tool/studio/data/galibier.jpg")
        replace("    await t.pumpWidget(\n      MultiRepositoryProvider(","""    lens=GlobalKey();await t.pumpWidget(RepaintBoundary(key:lens,child:MultiRepositoryProvider(""")
        replace("    );\n    await t.pumpAndSettle();\n    final context","    ));\n    await t.pumpAndSettle();\n    final context")
        replace("child: MaterialApp(","child: MaterialApp(debugShowCheckedModeBanner:false,")
        code=re.sub(r'    final recorder = ui.PictureRecorder.*?return cut\(empty: true, shots: \[FilmShot\(image: image\)\]\);',"""    return RideFilm(title:'Sur la route du Galibier',date:'17 juillet 2027',credits:const ['Camille Roche', 'Jules Perrin','Léa Martin'],revision:'123456789',participants:3,path:FilmPath([],[]),terrain:null, cover:coverImage.clone(),shots:[FilmShot(image:coverImage.clone(),owner:0)]);""",code,flags=re.S)
        replace("final service = _Film();", """final service = _Film(); coverImage=(await t.runAsync(()async{final codec=await ui.instantiateImageCodec(photo.readAsBytesSync(),targetWidth:820);final pic=(await codec.getNextFrame()).image;codec.dispose();return pic;}))!;addTearDown(coverImage.dispose);""",1)
        mark("await tap(t, find.text('Galerie'));","film-source","t,lens",True)
        mark("await tap(t, find.byType(Checkbox));","film-privacy","t,lens")
        replace("expect(find.byTooltip('Ajouter des photos'), findsOneWidget);", """expect(find.byTooltip('Ajouter des photos'), findsOneWidget);
        await capture(t,lens,'film-start');
        await t.tap(find.byTooltip('Lire')); await t.pump();
        await t.pump(const Duration(milliseconds:8200));
        await capture(t,lens,'film-play');
        await t.tap(find.byTooltip('Pause')); await t.pumpAndSettle();
        final slider = t.getRect(find.byType(Slider).first);
        await t.tapAt(slider.centerLeft+Offset(slider.width*.78,0)); await t.pumpAndSettle();
        await capture(t,lens,'film-paused');
        await t.tap(find.text('Exporter en MP4')); await t.pump();
        expect(find.text('Annuler l’export'), findsOneWidget);
        await capture(t,lens,'film-export');
        await t.tap(find.text('Annuler l’export'));
        service.validation.complete(true); await t.pumpAndSettle();
        expect(find.text('Exporter en MP4'), findsOneWidget);""",1)
    path=target / (src.stem+".dart")
    path.write_text(code)
    return path

if __name__=="__main__":
    selected=sys.argv[1:] or list(suites)
    with tempfile.TemporaryDirectory(dir=film,prefix="camera_") as folder:
        folder=Path(folder)
        # One compiler session for a set of suites. Each test keeps its
        # own fixture and setup, teardown and font loaders are group scoped.
        paths=[prepare(name,folder) if name!='agenda' else app/'test/presentation/agenda.dart' for name in selected]
        driver=folder/'session.dart'
        driver.write_text("import 'package:flutter_test/flutter_test.dart';\n"
          + "".join(f"import '{os.path.relpath(f,folder)}' as s{i};\n" for i,f in enumerate(paths))
          + "void main(){TestWidgetsFlutterBinding.ensureInitialized();\n"
          + "".join(f"group('suite{i}',s{i}.main);\n" for i in range(len(paths)))
          + "}\n")
        subprocess.run(["flock",str(base.parents[1]/".cache/app.lock"),"flutter","test","--no-pub","--concurrency=1","-r","expanded","--name","|".join(f'^suite{i} (?:{suites[name]})' for i,name in enumerate(selected)),str(driver.relative_to(app))],cwd=app,check=True)
