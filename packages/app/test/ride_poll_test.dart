import 'package:hollybike/event/types/euros.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/event/polls/poll_ballot.dart';
import 'package:hollybike/event/polls/poll_detail.dart';
import 'package:hollybike/event/polls/poll_forms.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/event/polls/ride_poll.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/poll_fixture.dart';
import 'event/visual_helpers.dart';

Future<GlobalKey> show(
  WidgetTester tester,
  Widget content, {
  String mode = 'night',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(mode == 'large' ? 320 : 390, 860);
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: mode == 'day' ? HollyTheme.light : HollyTheme.dark,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            disableAnimations: mode == 'large',
            textScaler: TextScaler.linear(mode == 'large' ? 1.7 : 1),
          ),
          child: child!,
        ),
        home: content,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  loadVisualFonts();
  test(
    'club votes are scoped to one account, including an in-flight reply',
    () async {
      final account = PollAccount();
      final client = DioClient(authPersistence: account);
      final api = PollApi(client, account.user!.key);
      addTearDown(client.dio.close);
      addTearDown(api.close);
      final requests = <RequestOptions>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            if (request.method == 'POST') account.user = null;
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: request.method == 'GET'
                    ? <PollData>[
                        {'id': 11},
                      ]
                    : <String, dynamic>{},
              ),
            );
          },
        ),
      );
      expect((await api.list()).single['id'], 11);
      expect(requests.single.uri.path, '/api/ride-polls');
      final vote = {
        'action': 'vote',
        'answer': {
          'picks': [0, 2],
        },
      };
      await expectLater(api.poll(11, vote), throwsStateError);
      expect(requests.last.uri.path, '/api/ride-polls/11');
      expect(requests.last.data, vote);
      await expectLater(api.poll(11), throwsStateError);
      expect(requests, hasLength(2));
    },
  );

  test(
    'decimal amounts stay in cents and only a chosen date/ride pair counts',
    () {
      expect(euroCents('30'), 3000);
      expect(euroCents('0,05'), 5);
      expect(euroCents('1.5'), 150);
      expect(euroCents('45.655'), isNull);
      expect(euroCents('-2'), isNull);
      expect(euroCents(''), isNull);
      final club = PollClub()
        ..answer = {
          'picks': [0, 3],
        };
      final poll = club.poll;
      expect(poll.date(3).start.day, 12);
      expect(poll.ride(3).destination, 'Gorges du Fier');
      expect(poll.choices, {0, 3});
      expect(poll.highlight!.people, 10);
    },
  );

  testWidgets('a failed poll opens again from its own card', (t) async {
    final club = PollClub();
    var tries = 0;
    final key = await show(
      t,
      PollPage(
        load: club.load,
        create: club.create,
        request: (id, [change]) async {
          expect(id, 11);
          if (++tries == 1) throw StateError('offline');
          return club.poll;
        },
        openDraft: club.open,
      ),
    );
    await tap(t, find.text('La traversée des Bauges'));
    expect(
      find.textContaining('Impossible de joindre le club'),
      findsOneWidget,
    );
    expect(find.text('À vous de voter'), findsOneWidget);
    await capture(t, key, 'sondage-reessayer');
    await tap(t, find.text('Réessayer'));
    expect(tries, 2);
    expect(find.byType(PollDetail), findsOneWidget);
  });

  testWidgets('clearing a ceiling restores filtered choices at large text', (
    t,
  ) async {
    final club = PollClub()
      ..answer = {
        'picks': [0, 3],
        'maxCost': 4000,
      };
    final key = await show(
      t,
      PollBallot(poll: club.poll, request: club.request),
      mode: 'large',
    );
    t.view.physicalSize = const Size(320, 568);
    await t.pumpAndSettle();
    final field = find.byType(TextFormField);
    await t.ensureVisible(field);
    await t.enterText(field, '21');
    await t.pumpAndSettle();
    expect(
      find.text('1 choix retenu · 1 écarté').hitTestable(),
      findsOneWidget,
    );
    await capture(t, key, 'vote-plafond-etroit');
    t.view.viewInsets = const FakeViewPadding(bottom: 244);
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Effacer mon plafond'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('2 choix retenus').hitTestable(), findsOneWidget);
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('poll-choice-3')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(
      t
          .widget<CheckboxListTile>(find.byKey(const ValueKey('poll-choice-3')))
          .value,
      true,
    );
    await t.scrollUntilVisible(
      find.text('Enregistrer mon vote'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('Enregistrer mon vote').hitTestable(), findsOneWidget);
    expect(club.changes, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mon alerte de publication reste indépendante des réponses', (
    t,
  ) async {
    final club = PollClub()..manager = false;
    final key = await show(
      t,
      PollDetail(
        initial: club.poll,
        request: club.request,
        openDraft: club.open,
      ),
    );
    await tap(t, find.text('Donner mes disponibilités'));
    await t.tap(find.byKey(const ValueKey('poll-choice-0')));
    await t.pumpAndSettle();
    await capture(t, key, 'club-05-b03');
    final notify = find.text('Préviens-moi si ce choix est retenu');
    await t.scrollUntilVisible(
      notify,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, notify);
    await t.ensureVisible(find.text('Enregistrer mon vote'));
    await t.pumpAndSettle();
    await capture(t, key, 'club-vote');
    await tap(t, find.text('Enregistrer mon vote'));
    expect(club.changes.single, {
      'action': 'vote',
      'notify': true,
      'answer': {
        'picks': [0],
        'passenger': false,
      },
    });
    expect(club.opened, isNull);
  });

  testWidgets('start a new club poll with dates, difficulty, cost and a note', (
    t,
  ) async {
    final club = PollClub();
    final key = await show(
      t,
      PollPage(
        load: club.load,
        create: club.create,
        request: club.request,
        openDraft: club.open,
      ),
    );
    await tap(t, find.text('Nouveau sondage'));
    await t.enterText(find.byType(TextField).first, 'Couleurs du Vercors');
    await t.enterText(find.byType(TextField).last, 'Prévoir un pique-nique.');
    for (var i = 0; i < 2; i++) {
      await tap(t, find.text('Ajouter une date'));
      await tap(t, find.text('Valider la date'));
    }
    await tap(t, find.text('Ajouter une destination'));
    await t.enterText(find.byType(TextFormField).first, 'Pont-en-Royans');
    await tap(t, find.text('Intermédiaire'));
    await t.enterText(find.byType(TextFormField).last, '22,50');
    await t.pumpAndSettle();
    await tap(t, find.text('Valider la destination'));
    await capture(t, key, 'poll-create');
    await tap(t, find.text('Lancer le sondage'));
    expect(club.spec['title'], 'Couleurs du Vercors');
    expect(club.spec['slots'], hasLength(2));
    expect(club.spec['rides'].single, {
      'destination': 'Pont-en-Royans',
      'level': 'moderate',
      'cost': 2250,
    });
    expect(find.text('Donner mes disponibilités'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('poll creation stays usable with large text and a keyboard', (
    t,
  ) async {
    final club = PollClub();
    final key = await show(t, PollEditor(create: club.create), mode: 'large');
    await tap(t, find.text('Lancer le sondage'));
    expect(find.text('Donnez un nom à la sortie.'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Cols de Savoie');
    await t.pumpAndSettle();
    expect(find.text('Donnez un nom à la sortie.'), findsNothing);
    await tap(t, find.text('Ajouter une date'));
    await tap(t, find.text('Valider la date'));
    await tap(t, find.text('Ajouter une destination'));
    await t.enterText(find.byType(TextFormField).first, 'Col des Aravis');
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).last, '2,125');
    await t.pumpAndSettle();
    expect(find.textContaining('deux décimales'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).last, '0');
    await t.pumpAndSettle();
    await tap(t, find.text('Technique'));
    await tap(t, find.text('Valider la destination'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('1 / 6'), findsNWidgets(2));
    await tap(t, find.text('Col des Aravis'));
    await t.enterText(find.byType(TextFormField).first, 'Col de la Colombière');
    await tap(t, find.text('Valider la destination'));
    expect(find.text('Col des Aravis'), findsNothing);
    expect(find.text('Col de la Colombière'), findsOneWidget);
    await capture(t, key, 'poll-editor-large');
    await tap(t, find.byTooltip('Retirer').last);
    await tap(t, find.text('Lancer le sondage'));
    expect(find.textContaining('au moins une date'), findsOneWidget);
    expect(club.created, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('leaving a poll keeps the changes until discard is confirmed', (
    t,
  ) async {
    final club = PollClub();
    final key = await show(
      t,
      PollPage(
        load: club.load,
        create: club.create,
        request: club.request,
        openDraft: club.open,
      ),
      mode: 'day',
    );
    await tap(t, find.text('Nouveau sondage'));
    await capture(t, key, 'sondage-vide');
    await t.enterText(find.byType(TextField).first, 'Tour du lac');
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, find.text('Annuler'));
    expect(find.text('Tour du lac'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, find.text('Abandonner'));
    expect(find.byType(PollEditor), findsNothing);
    expect(club.created, isFalse);
  });

  testWidgets(
    'club member votes, revises a ceiling, declines and withdraws without organizer actions',
    (t) async {
      final club = PollClub()..manager = false;
      await show(
        t,
        PollPage(
          load: club.load,
          create: club.create,
          request: club.request,
          openDraft: club.open,
        ),
      );
      await tap(t, find.text('La traversée des Bauges'));
      expect(find.text('Créer la sortie'), findsNothing);
      await tap(t, find.text('Donner mes disponibilités'));
      await tap(t, find.byKey(const ValueKey('poll-choice-0')));
      await tap(t, find.byKey(const ValueKey('poll-choice-3')));
      await tap(t, find.text('Je viens avec un passager'));
      await tap(t, find.text('Enregistrer mon vote'));
      expect(club.answer, {
        'picks': [0, 3],
        'passenger': true,
      });
      await tap(t, find.text('Modifier ma réponse'));
      await t.enterText(find.byType(TextFormField), '25,50');
      await t.pumpAndSettle();
      expect(find.text('Au-dessus de mon plafond'), findsOneWidget);
      await t.drag(find.byType(ListView).last, const Offset(0, -350));
      await t.pumpAndSettle();
      await tap(t, find.text('Enregistrer mon vote'));
      expect(club.answer, {
        'picks': [0],
        'maxCost': 2550,
        'passenger': true,
      });
      await tap(t, find.text('Modifier ma réponse'));
      await tap(t, find.text('Aucune disponibilité'));
      await tap(t, find.text('Enregistrer mon vote'));
      expect(club.answer, {'picks': [], 'passenger': false});
      await t.scrollUntilVisible(
        find.text('Retirer ma réponse'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, find.text('Retirer ma réponse'));
      await tap(t, find.text('Retirer'));
      expect(club.answer, isNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Un conflit recharge les dates sans perdre les choix valides, le plafond ou le passager',
    (t) async {
      final club = PollClub();
      var conflict = true;
      var refreshes = 0;
      Future<RidePoll> request(int id, [PollData? change]) async {
        if (change == null) {
          refreshes++;
          return RidePoll({
            ...club.payload,
            'now': DateTime(2032, 6, 6).millisecondsSinceEpoch,
          });
        }
        if (conflict) {
          conflict = false;
          final options = RequestOptions(path: '/ride-polls/11');
          throw DioException(
            requestOptions: options,
            response: Response<void>(requestOptions: options, statusCode: 409),
          );
        }
        return club.request(id, change);
      }

      await show(
        t,
        PollDetail(initial: club.poll, request: request, openDraft: club.open),
      );
      await tap(t, find.text('Donner mes disponibilités'));
      await t.enterText(find.byType(TextFormField), '40,50');
      await t.pumpAndSettle();
      await tap(t, find.byKey(const ValueKey('poll-choice-0')));
      await tap(t, find.byKey(const ValueKey('poll-choice-3')));
      await tap(t, find.text('Je viens avec un passager'));
      await tap(t, find.text('Enregistrer mon vote'));
      expect(refreshes, 1);
      expect(find.textContaining('Choix indisponibles'), findsOneWidget);
      expect(find.text('1 choix retenu'), findsOneWidget);
      expect(club.answer, isNull);
      await tap(t, find.text('Enregistrer mon vote'));
      expect(club.answer, {
        'picks': [3],
        'maxCost': 4050,
        'passenger': true,
      });
    },
  );

  testWidgets(
    'Un départ passé déclenche une actualisation, récupérable sur place hors ligne',
    (t) async {
      final club = PollClub()
        ..answer = {
          'picks': [0, 1],
        };
      final departure = DateTime(2032, 6, 5, 9).millisecondsSinceEpoch;
      var offline = true;
      await show(
        t,
        PollBallot(
          poll: RidePoll({...club.payload, 'now': departure - 3000}),
          request: (id, [change]) async {
            if (offline) throw StateError('offline');
            return RidePoll({...club.payload, 'now': departure});
          },
        ),
      );
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      expect(find.text('Actualiser le sondage').hitTestable(), findsOneWidget);
      await t.pumpAndSettle();
      expect(
        find.textContaining('Impossible de joindre le club'),
        findsOneWidget,
      );
      expect(find.text('Enregistrer mon vote'), findsNothing);
      offline = false;
      await tap(t, find.text('Actualiser le sondage'));
      expect(find.text('1 choix retenu'), findsOneWidget);
      expect(find.text('Enregistrer mon vote'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Une longue description de sortie reste intacte pendant le raccourcissement',
    (t) async {
      final club = PollClub();
      final note = 'a' * 650;
      await show(t, PollEditor(create: club.create, note: note));
      final field = find.byType(TextField).last;
      expect(find.textContaining('Raccourcissez'), findsOneWidget);
      await t.enterText(field, note.substring(1));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller!.text.length, 649);
      await t.enterText(field, 'Description courte');
      await t.pumpAndSettle();
      expect(find.textContaining('Raccourcissez'), findsNothing);
    },
  );

  for (final mode in ['night', 'day', 'large']) {
    testWidgets(
      'owner compares results and confirms a different option · $mode',
      (t) async {
        final club = PollClub()
          ..answer = {
            'picks': [0, 3],
            'maxCost': 4000,
            'passenger': true,
          };
        final key = await show(
          t,
          PollDetail(
            initial: club.poll,
            request: club.request,
            openDraft: club.open,
          ),
          mode: mode,
        );
        await capture(t, key, 'results-$mode');
        await tap(t, find.text('Modifier ma réponse'));
        expect(find.byType(PollBallot), findsOneWidget);
        await capture(t, key, 'ballot-$mode');
        await t.pageBack();
        await t.pumpAndSettle();
        await tap(t, find.text('Retenir ce choix').first);
        expect(find.textContaining('Budget estimé du groupe'), findsOneWidget);
        await capture(t, key, 'confirm-$mode');
        await tap(t, find.text('Créer le brouillon'));
        expect(club.changes.single, {
          'action': 'draft',
          'selected': 1,
          'revision': 7,
        });
        expect(club.opened, 51);
        expect(find.text('Ouvrir la sortie'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
