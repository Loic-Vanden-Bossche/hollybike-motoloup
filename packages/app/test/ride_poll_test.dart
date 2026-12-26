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
      expect(pollCents('30'), 3000);
      expect(pollCents('0,05'), 5);
      expect(pollCents('1.5'), 150);
      expect(pollCents('45.655'), isNull);
      expect(pollCents('-2'), isNull);
      expect(pollCents(''), isNull);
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
      await tap(t, find.byType(CheckboxListTile).at(1));
      await tap(t, find.byType(CheckboxListTile).at(4));
      await tap(t, find.text('Je viens avec un passager'));
      await tap(t, find.text('Enregistrer ma réponse'));
      expect(club.answer, {
        'picks': [0, 3],
        'passenger': true,
      });
      await tap(t, find.text('Modifier ma réponse'));
      await t.enterText(find.byType(TextFormField), '25,50');
      await t.pumpAndSettle();
      expect(find.text('Au-dessus de mon plafond'), findsOneWidget);
      await tap(t, find.text('Enregistrer ma réponse'));
      expect(club.answer, {
        'picks': [0],
        'maxCost': 2550,
        'passenger': true,
      });
      await tap(t, find.text('Modifier ma réponse'));
      await tap(t, find.text('Aucune disponibilité'));
      await tap(t, find.text('Enregistrer ma réponse'));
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
