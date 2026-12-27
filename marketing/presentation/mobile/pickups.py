"""Film the results of additional actions without rewriting any existing frame."""
from pathlib import Path
import tempfile, sys, subprocess, re
from record import base,app,film,prepare
suites={
 'theme':'Connexion unique pendant la requête|Inscription par invitation et consentement · night',
 'edit_profile_screen':'Confirmation différente',
 'profile_modal':'Le premier compte enregistré peut être secondaire|Un seul compte, thème',
 'ride_settings':'Aperçu et réglages lisibles · dark',
 'rider':'Historique → sélectionner|Modifier une fiche, annuler',
 'trip':'Voyage, horaires et édition · night|Jour centré',
 'maintenance':'Carnet, correction et formulaire · night',
 'notification_center':'Inbox, reading, filters and settings · dark',
 'ride_poll':'start a new club poll',
 'solo':'start, record, pause, name, save',
 'loop':'the loop shortcut',
 'agenda':'Agenda et recherche',
 'expense_sharing':'Bilan et répartition · night',
 'profile_journeys':'Exporter lance le GPX uniquement',
 'waitlist':'Organisateur, quotas et exceptions',
 'event/details_spacing':'Bilan et étapes dark 411',
 'guide_exit':'back and close ask the same question',
 'ride_group':'assignment identifies|personal ETA is|five live options',
}

def stage(name,target):
    if name=='loop':
        from loop import loop_driver
        path=loop_driver(target)
        code=path.read_text().replace("import '../../../test/event/visual_helpers.dart';","import 'camera.dart';")
        code=re.sub(r'await snap\(tester,key,.*?\);','',code)
    elif name=='agenda':
        path=target/'new_event.dart'
        code=(app/'test/presentation/agenda.dart').read_text().replace("import '../../tool/presentation/","import '").replace("import 'capture.dart'","import './capture.dart'").replace("import 'media.dart'","import './media.dart'")
        code=re.sub("import '(\\.[^']+)'",lambda m:"import '../"+m[1]+"'",code)
        code=code.replace("import '../../../test/event/visual_helpers.dart';","import 'camera.dart';")
        code=re.sub(r"await snap\(.+?\);","",code,flags=re.S)
    elif name=='solo':
        from extra import staged
        path=app/staged('solo',target)
        code=path.read_text()
        code=re.sub(r'await snap\(tester,key,.*?\);','',code)
        code=re.sub(r"import '[^']+/visual_helpers.dart';","import 'camera.dart';",code)
    else:
        path=prepare(name,target)
        code=path.read_text().replace("../stills.dart","camera.dart")
    def replace(x,y,n=1):
        nonlocal code
        if x not in code:raise ValueError((name,x))
        code=code.replace(x,y,n)
    def mark(x,label,key="tester,key",before=False):
        camera = f"await capture({key}, '{label}');"
        replace(x, (camera+"\n"+x) if before else (x+"\n"+camera))
    if name=='theme':
        replace("await openAgenda(tester,afterLogin:true);","")
        mark("expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText,isTrue);","masked")
        replace("DeepLink.path('/invite?host=https%3A%2F%2Fclub.example')","DeepLink.path('/')")
        code="import 'package:hollybike/auth/widgets/signup_link_dialog.dart';\nimport 'package:hollybike/auth/screens/signup_screen.dart';\n"+code
        replace('final router = AppRouter(authPersistence: _Persistence());',"""final router = RootStackRouter.build(routes:[
            NamedRouteDef(name:'LoginRoute',path:'/',builder:(ctx,_)=> LoginScreen(onAuthSuccess:(){})),
            NamedRouteDef(name:'SignupRoute',path:'/invite',builder:(ctx,_)=> const SignupScreen()),
         ]);""")
        replace("expect(find.text('Inscription'), findsOneWidget);","""expect(find.text('Connexion'), findsOneWidget);
         await tester.ensureVisible(find.text('J’ai une invitation'));
         await tester.tap(find.text('J’ai une invitation'));
         await tester.pumpAndSettle();
         final input=find.descendant(of:find.byType(SignupLinkDialog),matching:find.byType(TextFormField));
         await tester.enterText(input,'https://hollybike.chbrx.com/invite?host=https://alpes.example&role=User&association=7&invitation=42&verify=${'a' * 43}');
         tester.widget<TextFormField>(input).controller!.selection=const TextSelection.collapsed(offset:0);
         await tester.pumpAndSettle();
         await capture(tester,key,'link-entered');
         await tester.tap(find.text('Continuer'));await tester.pumpAndSettle();
         expect(find.text('Serveur de votre club'), findsOneWidget);
         await capture(tester,key,'link-host');
         await tester.tap(find.text('Continuer').last);await tester.pumpAndSettle();
         expect(find.text('Inscription'),findsOneWidget);
         await capture(tester,key,'link-approved');
         """)
        needle="expect(find.text('Acceptez les CGU pour vous inscrire.'), findsOneWidget);"
        replace(needle,needle+"""
          await capture(tester,key,'registration-warning');
          final fields=find.byType(TextFormField);
          for (final (i,value) in ['Camille Roche','camille.roche@club.example','Exemple2','Exemple2'].indexed){
            await tester.enterText(fields.at(i),value);
          }
          await tester.ensureVisible(find.byType(Checkbox));
          await tester.tap(find.byType(Checkbox));await tester.pumpAndSettle();
          expect(tester.state<FormState>(find.byType(Form)).validate(),isTrue);
          await tester.ensureVisible(submit);await tester.pumpAndSettle();
          await capture(tester,key,'registration-ready');
        """)
    elif name=='edit_profile_screen':
        mark("await t.enterText(passwordFields.last, 'Exemple2');\n      await t.pumpAndSettle();\n      repository.rejectPassword", "bad-confirm","t,key",True)
        mark("repository.rejectPassword = true;","good-confirm","t,key",True)
        mark("expect(repository.edits, isEmpty);\n      expect(find.text('Camille Roche')","password-updated","t,key",True)
    elif name=='profile_modal':
        mark("await t.longPress(find.byType(ProfileBottomBarButton));","avatar-shortcut","t,key",True)
        replace("child: ProfileBanner(\n                      profile: user.toMinimalUser(),","""child: StreamBuilder<AuthState>(
                      stream: auth.stream, builder:(context,snapshot){
                      final profile=_profile(snapshot.data?.authSession??_current);
                      return ProfileBanner(
                      profile: profile.toMinimalUser(),""")
        replace("association: user.association,\n                      email: user.email,","association: profile.association, email: profile.email,")
        replace("onSettings: () => ProfileModal.show(context),\n                    ),","onSettings: () => ProfileModal.show(context),);}),")
        mark("expect(find.byType(ProfileBanner), findsOneWidget);\n    expect(profiles.requests, 1);","other-user","t,key")
    elif name=='ride_settings':
        start=code.index('      await t.binding.handlePopRoute();',code.index("await capture(t, device.imageKey, 'modes');"))
        end=code.index('    });',start)
        code=code[:start]+"""      final key=device.imageKey;
        await _tap(t,find.text('Minimaliste'));
        await capture(t,key,'minimal');
        await _tap(t,find.text('Présentation'));
        await _tap(t,find.text('Cockpit personnalisé'));
        await _tap(t,find.text('Suivi GPS'));
        Finder metric(String name)=>find.descendant(of:find.byKey(ValueKey(name)),matching:find.byType(CheckboxListTile));
        Future<void> tapVisible(Finder f)async{
         await t.ensureVisible(f);await t.pumpAndSettle();await _tap(t,f);
        }
        await tapVisible(metric('speed'));
        await tapVisible(metric('altitude'));
        await tapVisible(find.byTooltip('Monter · Durée'));
        expect(device.values['metrics'], ['duration', 'distance', 'altitude']);
        await t.scrollUntilVisible(find.text('Présentation'),-225,scrollable:find.byType(Scrollable).first);await t.pumpAndSettle();
        await capture(t,key,'metrics-changed');
        final summary=find.text('Bilan de fin de sortie');
        await t.scrollUntilVisible(summary,220,scrollable:find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await capture(t,key,'summary-on');await tapVisible(summary);
        expect(device.values['summary'],false);
        await capture(t,key,'summary-off');
        await tapVisible(summary);
        expect(device.values['summary'],true);
        await capture(t,key,'summary-enabled');
        """+code[end:]
    elif name=='rider':
        replace('changes.add(edit);',"""changes.add(edit);
          if(edit['action']=='select'){
            for(final b in data['bikes']) {b['active']=b['id']==edit['bike'];}
          }
        """)
        mark("expect(Logbook.fromJson(source.data).distance(7), 190932);","record-changed")
        mark("expect(Logbook.fromJson(source.data).distance(7), 123819);","record-cleared")
        needle="expect(source.changes.last, {'action': 'select', 'bike': 8});"
        replace(needle,needle+"""
          await capture(tester,key,'bike-selected');
          await tap(find.byTooltip('Gérer Honda CB500F'));
          await tap(find.text('Archiver la moto'));
          await tap(find.text('Archiver'));
          await tester.ensureVisible(find.text('Restaurer')); await tester.pumpAndSettle();
          await capture(tester,key,'bike-archived');
          await tap(find.text('Restaurer'));
          expect(source.changes.last['action'],'restore');
          await capture(tester,key,'bike-restored');
        """)
    elif name=='trip':
        replace("event: d.event.copyWith(startDate: DateTime(2027, 5, 1)),","event:d.event.copyWith(startDate:DateTime(2027,6,18)),")
        mark("await tester.tap(find.byTooltip('Revenir à aujourd’hui'));","trip-previous",before=True)
        mark("visible(2);\n      await tester.tap(find.text(titles.last));","trip-now",before=True)
        needle="await tester.enterText(find.byType(TextField).first, 'Briançon par le Galibier');"
        replace(needle,needle+"""
          await tester.enterText(find.byType(TextField).at(1),'245,50');
          await tester.pumpAndSettle();await capture(tester,key,'day-amount');""")
        replace("expect(changes.single['day']['budget'], 21002);","expect(changes.single['day']['budget'], 24550);")
        needle="expect(find.text('Briançon par le Galibier'), findsOneWidget);"
        replace(needle,needle+"""
          final header=find.text('Briançon par le Galibier');
          if(find.textContaining('245,50').evaluate().isEmpty){await tap('Briançon par le Galibier');}
          await tester.ensureVisible(header);await tester.pumpAndSettle();
          await capture(tester,key,'day-result');
        """)
    elif name=='maintenance':
        start=code.index("await tap(find.text('Enregistrer'));",code.index("await capture(tester, key, 'maintenance-editor-$mode');"))
        end=code.index("await tester.enterText(find.byType(TextField).first, '19000');",start)
        code=code[:start]+code[end:]
        replace("await tester.enterText(find.byType(TextField).first, '19000');","""await tester.enterText(find.byType(TextField).first,'19000');await tester.pumpAndSettle();
          await capture(tester,key,'maintenance-prepare');""")
        mark("expect(source.last?['entry']['done'], false);","maintenance-planned")
        replace("await tap(find.text('Prochaine échéance'));","""
          final original=FilePickerPlatform.instance;
          final picker=_Picker()..payload=utf8.encode('%PDF-1.6\\nEntretien\\n%%EOF');
          FilePickerPlatform.instance=picker;addTearDown(()=>FilePickerPlatform.instance=original);
          await tap(find.text('Joindre une facture'));
          expect(find.text('Remplacer le PDF'), findsOneWidget);
          await capture(tester,key,'attached-invoice');
          await tap(find.text('Prochaine échéance'));
        """)
        replace("'entry': change[key],","""'entry':change[key],
          if(key=='entry'&&change['invoice']!=null)'invoice':'pdf',""")
        needle="expect(source.last?['next']['km'], 23000);"
        replace(needle,needle+"""
          expect(base64Decode(source.last!['invoice']),picker.payload);
          await tester.scrollUntilVisible(find.textContaining('Historique'),210,scrollable:find.byType(Scrollable).first,maxScrolls:12);
          await tester.pumpAndSettle();await capture(tester,key,'invoice-done');
        """)
    elif name=='ride_poll':
        needle="await capture(t, key, 'poll-create');"
        replace(needle,needle+"""
          await tap(t,find.text('Pont-en-Royans'));
          await t.enterText(find.byType(TextFormField).last,'18,50');
          await t.pumpAndSettle();await capture(t,key,'poll-correct');
          await tap(t,find.text('Valider la destination'));
          await capture(t,key,'poll-corrected');
        """)
        replace("'cost': 2250,","'cost': 1850,")
    elif name=='notification_center':
        replace('theme: mode == \'light\' ? HollyTheme.light : HollyTheme.dark,',"""localizationsDelegates: GlobalMaterialLocalizations.delegates,supportedLocales:const [Locale('fr','FR')], locale:const Locale('fr','FR'),theme: mode=='light'?HollyTheme.light:HollyTheme.dark,""")
        needle="await capture(t, key, 'quiet');"
        replace(needle,needle+"""
          for(final (label,value) in [('De 22:00','21'),('À 08:00','07')]){
            await t.tap(find.text(label)); await t.pumpAndSettle();
            await t.tap(find.byIcon(Icons.keyboard_outlined));await t.pumpAndSettle();
            await t.enterText(find.byType(TextField).first,value);
            await t.pumpAndSettle();
            if(value=='21')await capture(t,key,'night-start');
            await t.tap(find.text('Valider'));await t.pumpAndSettle();
          }
          expect(find.text('De 21:00'),findsOneWidget);expect(find.text('À 07:00'),findsOneWidget);
          await capture(t,key,'night-end');
        """)
        replace("expect(demo.actions.single['settings']['quiet'], true);","""expect(demo.actions.single['settings']['quiet'], true);
        expect(demo.actions.single['settings']['from'],1260);expect(demo.actions.single['settings']['until'],420);""")
    elif name=='guide_exit':
        needle="await capture(t,lens,'guide-audio');"
        replace(needle,needle+"""
          final alerts=find.text('Alertes uniquement');
          await t.ensureVisible(alerts);await t.pumpAndSettle();
          await t.tap(alerts);await t.pumpAndSettle();
          expect(find.text('Alertes uniquement'),findsWidgets);
          await capture(t,lens,'alerts-only');
        """)
    elif name=='profile_journeys':
        code="import 'package:hollybike/search/widgets/search_directory.dart';\n"+code
        replace("""builder: (context) => TextButton(
                        onPressed: () =>
                            showGpxExport(context, rider, _session.key),
                        child: const Text('Exporter'),
                      ),""","""builder:(context)=>SingleChildScrollView(child:SearchDirectory(items:SearchDestination.values,filtered:true,onSelected:(item){
                      if(item==SearchDestination.gpx)showGpxExport(context,rider,_session.key);})),
                      """)
        replace("await t.tap(find.text('Exporter'));","""final button=find.text('Exporter un trajet en GPX');
        await t.ensureVisible(button);await t.pumpAndSettle();
        await capture(t,demo.key,'gpx-source');
        await t.tap(button);""")
        replace("await t.tap(find.text('Choisir').first);","""await t.tap(find.text('Choisir').first);await t.pump();
          for(int i=0;i<8;i++){await t.pump(const Duration(milliseconds:90));}
          expect(find.text('Téléchargement du GPX lancé.'),findsOneWidget);
          await capture(t,demo.key,'gpx-sent');""")
    elif name=='waitlist':
        mark("await tap(tester, 'Proposer ma selle');","before-seat",before=True)
        needle="expect(source.changes.single, {'action': 'seat', 'open': true});"
        replace(needle,needle+"""
          final guest=_List();
          guest.data['pilots']={if(source.data['seatOpen']==true)'19':'Anouk'};
          final view=await _mount(tester,guest);
          await tap(tester,'1 selle disponible');
          await capture(tester,view,'new-seat');
          await tap(tester,'Avec Anouk'); await tap(tester,'Rejoindre comme passager');
          expect(guest.driver,19);
          await capture(tester,view,'seat-taken');
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        """)
    elif name=='expense_sharing':
        code="import 'package:flutter/services.dart';\n"+code
        needle="await capture(tester, key, 'balance-$theme');"
        replace(needle,needle+"""
          String? localCopy;
          final messenger=tester.binding.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(SystemChannels.platform,(call)async{
           if(call.method=='Clipboard.setData')localCopy=call.arguments['text'];
           return null;
          });
          addTearDown(()=>messenger.setMockMethodCallHandler(SystemChannels.platform,null));
          final copy=find.text('Copier le montant').first;
          await tester.ensureVisible(copy);await tester.pumpAndSettle();
          await tester.tap(copy);await tester.pumpAndSettle();
          expect(localCopy,isNotEmpty);
          expect(find.text('Montant copié'),findsOneWidget);
          await capture(tester,key,'balance-copied');
        """)
    elif name=='event/details_spacing':
        replace("class _Events extends Fake implements EventRepository {}", """class _Events extends Fake implements EventRepository {
          final titles=<int,String>{};int step=31;
          @override Future<void> renameJourneyStepInEvent(int id,int stepId,String name) async{titles[stepId]=name;}
          @override Future<void> setCurrentJourneyStep(int id,int stepId) async{step=stepId;}
          EventDetails refresh(EventDetails d)=>d.copyWith(currentStepId:step,currentJourney:d.journeySteps.firstWhere((s)=>s.id==step).journey,
           journeySteps:[for(final s in d.journeySteps)EventJourneyStep(id:s.id,journeyId:s.journeyId,name:titles[s.id]??s.name,position:s.position,isCurrent:s.id==step,journey:s.journey)]);
        }""")
        replace("await _renderDetails(tester,staged,_Events(),mode,width,scale,overlayKey:lens);","""final service=_Events();
          await _renderDetails(tester,staged,service,mode,width,scale,overlayKey:lens);""")
        replace("await capture(tester,lens,'rename-step');\n          await tester.tap(find.text('Annuler').last);await tester.pumpAndSettle();","""await tester.enterText(find.byType(TextField).last,'Le belvédère au coucher du soleil');
          await tester.pumpAndSettle();await capture(tester,lens,'rename-entry');
          await tester.tap(find.text('Valider').last);await tester.pumpAndSettle();
          expect(service.titles[32],'Le belvédère au coucher du soleil');
          Future<void> reload()async{
            await tester.pumpWidget(const SizedBox.shrink());
            await _renderDetails(tester,service.refresh(staged),service,mode,width,scale,overlayKey:lens);
            await tester.ensureVisible(tools.last);await tester.pumpAndSettle();
          }
          await reload();
          expect(find.text('Le belvédère au coucher du soleil'),findsOneWidget);
          await capture(tester,lens,'rename-changed');
          await tester.tap(tools.last);await tester.pumpAndSettle();
          await tester.tap(find.text('Définir comme actuelle'));await tester.pumpAndSettle();
          expect(service.step,32);
          await reload();await capture(tester,lens,'current-changed');""")
    elif name=='agenda':
        code="import 'package:hollybike/event/widgets/event_form/event_time_input.dart';\nimport 'package:hollybike/event/widgets/event_form/event_date_input.dart';\n"+code
        start=code.index("  await tap('Club');")
        end=code.index("  await tap('Créer');",start)
        code=code[:start]+code[end:]
        replace("await tap('Définir une durée');","""
          await t.tap(find.byType(EventDateInput));await wait();
          final next=DateTime.now().add(const Duration(days:2));
          if(next.month!=DateTime.now().month){await t.tap(find.byIcon(Icons.chevron_right).last);await wait();}
          await t.tap(find.text('${next.day}').last);await wait();
          await capture(t,key,'new-day');
          await tap('OK');
          await tap('Définir une durée');
          for(final (index,hour) in [(0,'09'),(1,'16')]){
             final f=find.byType(EventTimeInput).at(index);await t.ensureVisible(f);await wait();
             await t.tap(f);await wait();
             await t.tap(find.byIcon(Icons.keyboard_outlined));await wait();
             final inputs=find.descendant(of:find.byType(TimePickerDialog),matching:find.byType(TextField));
             await t.enterText(inputs.first,hour);await t.enterText(inputs.last,'30');await wait();
             if(index==0)await capture(t,key,'new-hour');
             await tap('OK');
          }
          await capture(t,key,'new-hours');
        """)
    elif name=='loop':
        mark("await touch(tester,'Garder cette boucle');","loop-kept")
    elif name=='solo':
        needle="await tap('Terminer la balade');\n    await tester.enterText"
        replace(needle,"""await tap('Reprendre le GPS');
          await waitFor(tester,()=>library.active!=null&&find.text('Mettre en pause').evaluate().isNotEmpty);
          await capture(tester,key,'solo-resumed');
          await tap('Mettre en pause');
          await waitFor(tester,()=>library.active==null&&!library.starting);
          await capture(tester,key,'solo-paused');
          """+needle)
        needle="expect(library.soloRides.single.name, 'Crêtes de Chartreuse');"
        replace(needle,needle+"""
          final ride=library.soloRides.single;
          await tester.runAsync(()async{
            await ride.photo(File('tool/studio/data/galibier.jpg').readAsBytesSync());
            await precacheImage(ResizeImage(FileImage(ride.photos.last),width:240),tester.element(find.byType(SoloDetail)));
            await precacheImage(FileImage(ride.photos.last),tester.element(find.byType(SoloDetail)));
          });
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner:false,theme:HollyTheme.dark,builder:(ctx,c)=>RepaintBoundary(key:key,child:c),home:SoloDetail(library:library,ride:ride)));
          await tester.pumpAndSettle();
          final photo=find.bySemanticsLabel('Ouvrir la photo');
          await tester.scrollUntilVisible(photo,180,scrollable:find.byType(Scrollable).first,maxScrolls:12);
          await tester.pumpAndSettle();await capture(tester,key,'personal-saved');
          await tester.tap(photo);await tester.pumpAndSettle();
          expect(find.text('Photo privée'),findsOneWidget);
          await capture(tester,key,'personal-view');""")
        # The independent club-copy scenario is already covered by extra.py.
        start=code.index("await capture(tester,key,'personal-view');")+len("await capture(tester,key,'personal-view');")
        end=code.index("await tester.pumpWidget(const SizedBox());",start)
        code=code[:start]+"\n    "+code[end:]
        assert 'await snap(' not in code
    elif name=='ride_group':
        replace("bool longName = false}) {","bool longName = false, Map<String,dynamic>? change}) {")
        replace("'duty': duty,","""'duty':change?['target']==id&&change?['action']=='assign'?change!['duty']:change?['replace']==id?'rider':duty,""")
        replace("'attendance': phase == 'Pending' ? 'pending' : attendance,","""'attendance': change?['target']==id&&change?['action']=='attendance'?change!['value']:phase=='Pending'?'pending':attendance,""")
        replace("'arrival': attendance == 'late' ? now + 900000 : null,","""'arrival':change?['target']==id&&change?['action']=='attendance'?now+300000+(change!['minutes'] as int)*60000:attendance=='late'?now+900000:null,""")
        replace("'signal': live ? signal : null,","'signal':live && id==self && change!=null?change['value']:live?signal:null,")
        needle="'replace': 1,\n      });"
        replace(needle,needle+"""final updated=await display(tester,fixture(phase:'Scheduled',change:result));await capture(tester,updated,'roles-changed');""")
        needle="'minutes': 15,\n    });"
        replace(needle,needle+"""final updated=await display(tester,fixture(phase:'Scheduled',self:7,change:result));await tester.ensureVisible(find.textContaining('Nina').first);await tester.pumpAndSettle();await capture(tester,updated,'arrival-changed');""")
        replace("await tester.tap(find.text('Effacer mon statut'));","await tester.tap(find.text('Besoin d’essence'));")
        replace("expect(result, {'value': 'clear'});","""expect(result, {'value': 'fuel'});
          final updated=await display(tester,fixture(change:result));
          await capture(tester,updated,'signal-changed');""")

    path.write_text(code)
    return path

if __name__=="__main__":
    selected=sys.argv[1:] or list(suites)
    with tempfile.TemporaryDirectory(dir=film,prefix="pickups_") as folder:
        folder=Path(folder)
        camera=(film/'stills.dart').read_text().replace("import 'capture.dart'","import '../capture.dart'").replace("../../test/","../../../test/").replace("mobile/shots.txt","mobile/pickups.txt")
        (folder/'camera.dart').write_text(camera)
        paths=[stage(name,folder) for name in selected]
        driver=folder/'session.dart'
        driver.write_text("import 'package:flutter_test/flutter_test.dart';\n"
          + "".join(f"import '{f.name}' as s{i};\n" for i,f in enumerate(paths))
          + "void main(){TestWidgetsFlutterBinding.ensureInitialized();\n"
          + "".join(f"group('suite{i}',s{i}.main);\n" for i in range(len(paths)))
          + "}\n")
        subprocess.run(["flock",str(base.parents[1]/".cache/app.lock"),"flutter","test","--no-pub","--concurrency=1","-r","expanded","--name","|".join(f'^suite{i} (?:{suites[name]})' for i,name in enumerate(selected)),str(driver.relative_to(app))],cwd=app,check=True)
