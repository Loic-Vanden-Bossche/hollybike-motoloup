import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/member/calendar.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/member/discovery.dart';
import 'package:hollybike/event/member/pairs.dart';
import 'package:hollybike/event/member/rally.dart';
import 'package:hollybike/event/member/selection.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/poll_fixture.dart';
import 'event/visual_helpers.dart';
import 'roll_call_test.dart' show NoGps;

final _day = DateTime(2030, 6, 9, 9, 30);
int _date([int days = 0]) =>
    _day.add(Duration(days: days)).millisecondsSinceEpoch;

Future<GlobalKey> _show(
  WidgetTester t,
  Widget page, {
  bool large = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(large ? 320 : 390, 844);
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: large ? HollyTheme.light : HollyTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 1.6 : 1)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

JsonMap _saddle(String name, bool pilot) => {
  'member': pilot ? 1 : 2,
  'name': name,
  'sector': 'Annecy',
  'outbound': 495,
  'back': 1035,
  'offer': pilot,
};

JsonMap _rally({
  bool done = false,
  bool station = false,
  String team = 'Les Marmottes',
}) => {
  'manager': false,
  'team': team,
  'teams': [team],
  'points': done ? 2 : 1,
  'help': 0,
  'steps': [
    {'id': 1, 'name': 'La fontaine', 'done': true, 'at': _date()},
    {
      'id': 2,
      'name': 'Le pont de pierre',
      'clue':
          'Au pied du vieux moulin, combien d’arches enjambent la rivière ?',
      'done': done,
      'at': done ? _date() : null,
      if (station) ...{
        'code': '23456789AB',
        'expected': ['Les Lucioles'],
        'visits': ['Les Chamois'],
      },
    },
    {
      'id': 3,
      'name': 'Le belvédère',
      'done': false,
      'clue': done ? 'Un panorama au bout du chemin.' : null,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  setUp(() {
    final previous = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    addTearDown(() => GeolocatorPlatform.instance = previous);
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('un abonnement est toujours lié au serveur membre et en HTTPS', () {
    expect(
      calendarFeed(
        'https://api.demo.invalid',
        '/api/calendars/test.ics',
      )?.toString(),
      'https://api.demo.invalid/api/calendars/test.ics',
    );
    expect(
      calendarFeed('https://api.demo.invalid', '//other.invalid/private'),
      isNull,
    );
    expect(
      calendarFeed('https://api.demo.invalid', 'https://other.invalid/private'),
      isNull,
    );
    expect(
      calendarFeed('http://api.demo.invalid', '/api/calendars/test.ics'),
      isNull,
    );
  });

  test('un changement de compte écarte la réponse privée en vol', () async {
    final account = PollAccount();
    final client = DioClient(authPersistence: account);
    final request = ClubApi(client, account.user!.key).at('/club/selection');
    addTearDown(client.dio.close);
    var calls = 0;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls++;
          expect(options.uri.path, '/api/club/selection');
          account.user = null;
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{},
            ),
          );
        },
      ),
    );
    await expectLater(request(), throwsA(isA<Exception>()));
    await expectLater(request({'action': 'remove'}), throwsA(isA<Exception>()));
    expect(calls, 1);
  });

  testWidgets('le responsable accepte une demande puis révoque le pass', (
    t,
  ) async {
    var status = 'pending';
    final key = await _show(
      t,
      DiscoveryRequests(
        name: 'Les balcons du lac',
        status: EventStatusState.scheduled,
        request: ([update]) async {
          if (update != null) {
            expect(update['request'], 4);
            status = update['action'] == 'accept' ? 'accepted' : 'revoked';
          }
          return {
            'remaining': status == 'accepted' ? 0 : 1,
            'requests': [
              {'id': 4, 'name': 'Camille', 'state': status},
              {'id': 6, 'name': 'Solène', 'state': 'pending'},
            ],
          };
        },
      ),
    );
    await capture(t, key, 'club-demandes');
    await t.tap(find.text('Accepter').first);
    await t.pumpAndSettle();
    await _tap(t, 'Accepter');
    expect(find.text('Pass accordé'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Accepter'))
          .onPressed,
      isNull,
    );
    await _tap(t, 'Révoquer le pass');
    await _tap(t, 'Révoquer');
    expect(status, 'revoked');
  });

  testWidgets(
    'un seul critère retiré, aperçu incertain puis alerte explicite',
    (t) async {
      final actions = <JsonMap>[];
      final key = await _show(
        t,
        SelectionPage(
          openRide: (_) async {},
          request: ([update]) async {
            if (update != null) actions.add(update);
            return {
              'filter':
                  update?['filter'] ??
                  <String, dynamic>{
                    'activities': ['gravel'],
                    'days': [7],
                    'minutes': 120,
                    'technical': 'moderate',
                  },
              'subscribed': update?['action'] == 'save',
              'relax': 'minutes',
              'rides': [
                if (update != null)
                  {
                    'event': 33,
                    'name': 'Le tour des Bauges',
                    'start': _date(),
                    'activity': 'gravel',
                    'matched': 2,
                    'total': 3,
                    'unknown': ['Sol inconnu'],
                    'available': true,
                  },
              ],
            };
          },
        ),
      );
      await _tap(t, 'Retirer · Durée');
      expect(actions.single['filter'], {
        'activities': ['gravel'],
        'days': [7],
        'minutes': null,
        'technical': 'moderate',
      });
      expect(find.text('2 critères sur 3 · Sol inconnu'), findsOneWidget);
      await capture(t, key, 'club-selection');
      await _tap(t, 'Créer une alerte');
      expect(actions, hasLength(1));
      await _tap(t, 'Activer l’alerte');
      expect(actions.last['action'], 'save');
      await _tap(t, 'Se désabonner');
      await _tap(t, 'Se désabonner');
      expect(actions.last['action'], 'remove');
      await _tap(t, 'Modifier les filtres');
      await capture(t, key, 'club-filtres');
      await _tap(t, 'VTT');
      await _tap(t, 'Voir les sorties');
      expect(actions.last['filter']['activities'], ['gravel', 'mtb']);
    },
  );

  testWidgets(
    'un échec garde les critères et actualiser garde l’aperçu sans toucher à l’alerte',
    (t) async {
      final calls = <JsonMap?>[];
      await _show(
        t,
        SelectionPage(
          openRide: (_) async {},
          request: ([change]) async {
            calls.add(change);
            if (calls.length == 2) throw Exception('offline');
            return {
              'filter': change?['filter'] ?? <String, dynamic>{},
              'rides': [],
              'subscribed': false,
            };
          },
        ),
      );
      await _tap(t, 'Choisir mes critères');
      await _tap(t, 'VTT');
      await _tap(t, 'Voir les sorties');
      expect(find.text('Mes critères'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await _tap(t, 'Voir les sorties');
      expect(find.text('Mes critères'), findsNothing);
      expect(calls[2], calls[1]);
      await t.tap(find.byTooltip('Actualiser'));
      await t.pumpAndSettle();
      expect(calls.last, calls[1]);
      expect(calls.last!['filter']['activities'], ['mtb']);
      await _tap(t, 'Effacer les filtres');
      expect(calls.last, {'action': 'preview', 'filter': {}});
      expect(find.text('Toutes les sorties'), findsOneWidget);
    },
  );

  testWidgets(
    'les filtres à 320 px ramènent au champ à corriger et gardent les choix',
    (t) async {
      final actions = <JsonMap>[];
      final key = await _show(
        t,
        SelectionPage(
          openRide: (_) async {},
          request: ([change]) async {
            if (change != null) actions.add(change);
            return {
              'filter': change?['filter'] ?? <String, dynamic>{},
              'rides': [],
              'subscribed': false,
            };
          },
        ),
        large: true,
      );
      await _tap(t, 'Choisir mes critères');
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, '0');
      await t.pumpAndSettle();
      await _tap(t, 'Indifférent');
      await _tap(t, 'Modéré');
      await t.ensureVisible(fields.last);
      await t.pumpAndSettle();
      await capture(t, key, 'audit-criteres');
      await _tap(t, 'Voir les sorties');
      expect(actions, isEmpty);
      expect(
        find.text('Saisissez une limite positive.').hitTestable(),
        findsOneWidget,
      );
      await t.enterText(fields.first, '120');
      await _tap(t, 'Voir les sorties');
      expect(actions.single['filter'], {
        'technical': 'moderate',
        'minutes': 120,
      });
    },
  );

  testWidgets('agenda privé, aperçu de trois rendez-vous et révocation', (
    t,
  ) async {
    var active = false;
    final key = await _show(
      t,
      SubscriptionPage(
        host: 'https://demo.invalid',
        request: ([update]) async {
          if (update != null) active = update['action'] == 'create';
          return {
            'name': 'HollyBike · Les Échappées',
            'preview': [
              for (final (i, name) in [
                'Le lac à vélo',
                'La route des cols',
                'Les balcons du lac',
                'Quatrième',
              ].indexed)
                {'name': name, 'start': _date(7 * i)},
            ],
            'subscriptions': [
              if (active) {'id': 8, 'created': _date(-7)},
            ],
            if (active) 'path': '/api/calendars/demo.ics',
          };
        },
      ),
    );
    expect(find.text('Quatrième'), findsNothing);
    await capture(t, key, 'club-agenda');
    await _tap(t, 'S’abonner');
    await _tap(t, 'S’abonner');
    expect(find.text('Copier le lien privé'), findsOneWidget);
    await capture(t, key, 'club-abonnement');
    await _tap(t, 'Révoquer le lien');
    await _tap(t, 'Révoquer');
    expect(active, isFalse);
  });

  testWidgets(
    'la fiche personnelle masque les autres adhésions même au bureau',
    (t) async {
      int? season;
      bool enabled = false;
      final key = await _show(
        t,
        MembershipPage(
          forYear: (year) => ([update]) async {
            season = year;
            if (update != null) enabled = update['enabled'];
            return {
              'year': year,
              'me': 17,
              'admin': true,
              'members': [
                {
                  'member': 12,
                  'name': 'Autre membre',
                  'sections': [2],
                },
                {
                  'member': 17,
                  'name': 'Léa',
                  'until': _date(),
                  'sections': [4],
                  'enabled': enabled,
                },
              ],
              'sections': [
                {'id': 2, 'name': 'Enduro'},
                {'id': 4, 'name': 'Gravel et voies vertes'},
              ],
            };
          },
        ),
      );
      expect(find.text('Enduro'), findsNothing);
      expect(find.text('Gravel et voies vertes'), findsOneWidget);
      await _tap(t, 'Recevoir les relances');
      expect(enabled, isTrue);
      await t.tap(find.byTooltip('Saison suivante'));
      await t.pumpAndSettle();
      expect(season, DateTime.now().year + 1);
      await capture(t, key, 'club-adhesion');
    },
  );

  testWidgets('la confirmation exige le dernier accord du pilote', (t) async {
    bool confirmed = false;
    final key = await _show(
      t,
      SaddlesPage(
        request: ([change]) async {
          if (change != null) {
            expect(change, {'action': 'confirm', 'pairId': 15});
            confirmed = true;
          }
          return {
            'mine': _saddle('Léa', false),
            'pairId': 15,
            'matches': [],
            'pair': {
              'other': _saddle('Camille', true),
              'state': confirmed ? 'confirmed' : 'accepted',
              'messages': [],
            },
          };
        },
      ),
    );
    await capture(t, key, 'club-selle');
    await _tap(t, 'Confirmer le binôme');
    await _tap(t, 'Confirmer');
    expect(confirmed, isTrue);
    expect(find.text('Binôme confirmé'), findsOneWidget);
  });

  testWidgets(
    'une annonce reste modifiable et publiable à 320 px avec le clavier',
    (t) async {
      final actions = <JsonMap>[];
      final key = await _show(
        t,
        SaddlesPage(
          request: ([change]) async {
            if (change != null) actions.add(change);
            return {'canOffer': true};
          },
        ),
        large: true,
      );
      await _tap(t, 'Proposer une selle');
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      await t.enterText(find.byType(TextFormField), '32 rue du Lac');
      await t.pumpAndSettle();
      expect(find.textContaining('Utilisez des lettres'), findsOneWidget);
      expect(actions, isEmpty);
      await t.enterText(find.byType(TextFormField), 'Annecy');
      await t.pumpAndSettle();
      expect(find.textContaining('Utilisez des lettres'), findsNothing);
      expect(
        t.getBottomLeft(find.text('Publier mon annonce')).dy,
        lessThan(844 - 320),
      );
      await capture(t, key, 'audit-annonce-clavier');
      await _tap(t, 'Retour ensemble');
      expect(find.text('18:00'), findsNothing);
      await _tap(t, 'Publier mon annonce');
      expect(actions.single, {
        'action': 'offer',
        'sector': 'Annecy',
        'outbound': 480,
      });
    },
  );

  testWidgets('le binôme peut poursuivre seul', (t) async {
    final key = await _show(
      t,
      WelcomePage(
        start: _day,
        request: ([change]) async => {
          'requested': true,
          'volunteer': false,
          'first': true,
          'waiting': [],
          'messages': [],
          'pairId': 9,
          'partner': {'member': 3, 'name': 'Sarah'},
          'place': 'Parvis du club',
          'time': _date(),
        },
      ),
    );
    await capture(t, key, 'club-accueil');
    expect(find.text('Sarah'), findsOneWidget);
    expect(find.text('Continuer seul'), findsOneWidget);
  });

  testWidgets('un responsable choisit la permanence sans perdre sa saisie', (
    t,
  ) async {
    final actions = <JsonMap>[];
    final key = await _show(
      t,
      RallyPage(
        start: _day,
        storageKey: 'rally.test',
        request: ([change]) async {
          if (change != null) actions.add(change);
          return {
            ..._rally(),
            'steps': [],
            'manager': true,
            'members': [
              {'member': 12, 'name': 'Sarah'},
            ],
          };
        },
      ),
    );
    await _tap(t, 'Ajouter une étape');
    final fields = find.byType(TextFormField);
    await t.enterText(fields.first, 'La fontaine');
    await t.enterText(fields.last, 'Près du vieux moulin.');
    await _tap(t, 'Sans bénévole');
    await _tap(t, 'Sarah');
    expect(find.text('La fontaine'), findsOneWidget);
    expect(find.text('Près du vieux moulin.'), findsOneWidget);
    await capture(t, key, 'audit-rallye-etape');
    await _tap(t, 'Ajouter l’étape');
    expect(actions.single, {
      'action': 'add',
      'name': 'La fontaine',
      'clue': 'Près du vieux moulin.',
      'volunteer': 12,
      'from': _date(),
      'until': _day.add(const Duration(hours: 2)).millisecondsSinceEpoch,
    });
  });

  testWidgets('le rallye ne confirme pas une saisie hors réseau', (t) async {
    FlutterSecureStorage.setMockInitialValues({
      'rally.test': jsonEncode({
        'id': 2,
        'team': 'Les Marmottes',
        'name': 'Le pont de pierre',
        'code': '23456789AB',
      }),
    });
    final key = await _show(
      t,
      RallyPage(
        start: _day,
        storageKey: 'rally.test',
        request: ([change]) async => _rally(),
      ),
    );
    await capture(t, key, 'club-rallye');
    expect(find.textContaining('Passage non confirmé'), findsOneWidget);
    expect(find.text('Envoyer le passage'), findsOneWidget);
  });
}
