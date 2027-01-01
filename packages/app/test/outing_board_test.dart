import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/group/board_page.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

final now = DateTime(2026, 8, 24, 8, 20).millisecondsSinceEpoch;

BoardData post({bool poll = false}) => {
  'id': poll ? 14 : 16,
  'author': poll ? 3 : 1,
  'name': poll ? 'Salomé' : 'Camille',
  'at': now - (poll ? 600000 : 60000),
  'version': poll ? 1 : 2,
  'text': poll ? 'Quelle pause pour le déjeuner ?' : 'Ancien rendez-vous · Gare, 9 h\nNouveau rendez-vous · Quai du lac, 9 h 30\nLe parking de la gare est fermé.',
  'pace': poll ? null : 'easy',
  'announcement': !poll,
  'pinned': !poll,
  'required': !poll,
  'confirmed': [3],
  'likes': [3],
  'options': poll ? ['Pique-nique', 'Restaurant'] : [],
  'votes': poll ? [3, 1] : [],
  'choice': null,
};

BoardData boardData({int self = 1, bool empty = false}) => {
  'group': {
    'phase': 'Scheduled',
    'start': now + 4200000,
    'now': now,
    'self': self,
    'members': [
      for (final (i, name) in ['Camille', 'Axel', 'Salomé', 'Yann'].indexed)
        {
          'id': i + 1,
          'name': name,
          'organizer': i == 0,
          'duty': i == 0
              ? 'lead'
              : i == 1
              ? 'sweep'
              : 'rider',
          'pace': i == 3 ? 'main' : 'easy',
          'attendance': 'here',
        },
    ],
  },
  'muted': false,
  'posts': empty ? [] : [post(), post(poll: true)],
};

Future<GlobalKey> display(
  WidgetTester t,
  BoardRequest request, {
  double width = 390,
  BoardTool tool = BoardTool.messages,
  OutingBoardApi? planApi,
  String? draftKey,
  double scale = 1,
}) async {
  t.view.physicalSize = Size(width, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: HollyTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: BoardPage(
          request: request,
          tool: tool,
          draftKey: draftKey,
          planApi: planApi,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

Future<void> tap(WidgetTester t, String label) async {
  final target = find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  testWidgets('a reminder excludes the author and other paces', (t) async {
    BoardData? sent;
    final key = await display(t, ([change]) async {
      sent = change;
      return OutingBoard.fromJson(boardData());
    });
    expect(find.text('Lecture confirmée · 1 sur 2'), findsOneWidget);
    expect(find.text('En attente · Axel'), findsOneWidget);
    expect(find.text('J’ai lu la version 2'), findsNothing);
    await capture(t, key, 'messages-sortie');
    await tap(t, 'Relancer les personnes en attente');
    expect(sent, {'action': 'remind', 'version': 2, 'id': 16});
    await tap(t, 'Alertes du groupe');
    expect(find.textContaining('demandes d’assistance'), findsOneWidget);
    expect(sent?['action'], 'remind');
    await tap(t, 'Couper les alertes');
    expect(sent, {'action': 'mute', 'value': true});
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'an organizer publishes an announcement with old and new meeting points',
    (t) async {
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return OutingBoard.fromJson(boardData(empty: true));
      });
      expect(find.textContaining('Aucun message'), findsOneWidget);
      await tap(t, 'Écrire un message');
      await tap(t, 'Changement de rendez-vous');
      await t.enterText(find.byType(TextField).first, 'Gare, 9 h');
      await t.enterText(find.byType(TextField).at(1), 'Quai du lac, 9 h 30');
      await t.enterText(
        find.byType(TextField).at(2),
        'Le parking de la gare est fermé.',
      );
      await tap(t, 'Tous les inscrits');
      await tap(t, 'Groupe principal');
      await tap(t, 'Groupe principal');
      await tap(t, 'Tous les inscrits');
      await tap(t, 'Épingler');
      await capture(t, key, 'messages-annonce');
      await tap(t, 'Envoyer');
      expect(sent, {
        'action': 'post',
        'text': post()['text'],
        'announcement': true,
        'required': true,
        'pinned': true,
      });
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a member confirms the current revision, reacts and votes', (
    t,
  ) async {
    BoardData? sent;
    final key = await display(t, ([change]) async {
      sent = change;
      return OutingBoard.fromJson(boardData(self: 2));
    });
    expect(find.byTooltip('Options du message'), findsNothing);
    await capture(t, key, 'messages-confirmation');
    await tap(t, 'J’ai lu la version 2');
    expect(sent, {'action': 'confirm', 'version': 2, 'id': 16});
    await tap(t, 'Pique-nique');
    expect(sent, {'action': 'vote', 'version': 1, 'id': 14, 'choice': 0});
    await tap(t, 'J’aime · 1');
    expect(sent, {'action': 'like', 'version': 1, 'id': 14, 'value': true});
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a member cannot announce and must provide distinct choices', (
    t,
  ) async {
    BoardData? sent;
    await display(
      t,
      ([change]) async {
        sent = change;
        return OutingBoard.fromJson(boardData(self: 2));
      },
      width: 320,
      scale: 1.4,
    );
    await tap(t, 'Écrire un message');
    expect(find.text('Annonce'), findsNothing);
    expect(find.text('Destinataires'), findsNothing);
    await tap(t, 'Ajouter un sondage');
    await t.enterText(find.byType(TextField).first, 'Où manger ?');
    await t.enterText(find.byType(TextField).at(1), 'Au lac');
    await t.enterText(find.byType(TextField).at(2), ' au lac ');
    await tap(t, 'Envoyer');
    expect(sent, isNull);
    expect(find.textContaining('choix différents'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(2), 'Au col');
    await tap(t, 'Envoyer');
    expect(sent, {
      'action': 'post',
      'options': ['Au lac', 'Au col'],
      'text': 'Où manger ?',
    });
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a conflict refreshes without retrying, revocation drops private messages',
    (t) async {
      int reads = 0, writes = 0;
      await display(t, ([change]) async {
        if (change == null) {
          reads++;
          if (reads <= 2) return OutingBoard.fromJson(boardData(self: 2));
        } else {
          writes++;
        }
        final options = RequestOptions(path: '/group/board');
        throw DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: change == null ? 403 : 409,
          ),
        );
      });
      await tap(t, 'J’ai lu la version 2');
      expect(writes, 1);
      expect(reads, 2);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 1));
      expect(reads, 2);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.textContaining('Gare'), findsNothing);
      expect(find.textContaining('Accès indisponible'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
}
