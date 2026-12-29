import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/event/group/coordination.dart';
import 'package:hollybike/event/group/coordination_page.dart';
import 'package:hollybike/event/group/coordination_route.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/event/group/ride_group.dart';
import 'package:hollybike/event/group/roll_call.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';
import 'outing_board_test.dart' show boardData, now, tap;
import 'roll_call_test.dart' show NoGps;

int minute(int value) => now + 60000 * value;

BoardData branch(
  int id,
  String name,
  List<int> members, {
  String kind = 'approach',
  String activity = 'moto',
  String? closed,
}) => {
  'id': id,
  'step': id + 10,
  'name': name,
  'kind': kind,
  'activity': activity,
  'pace': 'easy',
  'depart': minute(id == 1 ? 30 : 60),
  'meeting': 'Col du Granier',
  'at': minute(180),
  'lead': members.first,
  'sweep': members.length > 1 ? members[1] : null,
  'members': members,
  'ready': 'pending',
  'closed': ?closed,
  'meters': id == 1 ? 26500 : 44300,
  'climb': id == 1 ? 580 : 870,
  'effort': id == 1 ? 'easy' : 'hard',
  'source': 'Heure déclarée',
  'from': minute(id == 1 ? 165 : 190),
  'until': minute(id == 1 ? 180 : 200),
};

GroupDay sample({
  int self = 2,
  int version = 3,
  bool cycling = false,
  bool closed = false,
  List<BoardData> requests = const [],
  bool mealOnly = false,
  bool received = false,
}) {
  final raw = boardData(self: self, empty: true);
  raw['group']['phase'] = 'Now';
  if (!cycling) raw['group']['members'][2]['pilot'] = 1;
  raw['finish'] = minute(510);
  raw['sharingUntil'] = minute(480);
  raw['steps'] = [
    {'id': 11, 'name': 'Depuis Grenoble'},
    {'id': 12, 'name': 'Depuis Chambéry'},
    {'id': 13, 'name': 'La route du lac'},
  ];
  final data = Coordination.fromJson({
    'version': version,
    'updated': now,
    'mealOnly': mealOnly,
    'branches': [
      if (!mealOnly) ...[
        branch(
          1,
          'Grenoble',
          [1, 2, 3],
          kind: cycling ? 'summit' : 'short',
          activity: cycling ? 'gravel' : 'moto',
        ),
        branch(
          2,
          'Chambéry',
          [4],
          kind: 'long',
          closed: closed ? 'Col fermé' : null,
        ),
      ],
    ],
    'marks': [
      for (final id in [1, 3, if (received) 2])
        {'member': id, 'branch': 1, 'state': 'here', 'at': now},
    ],
    'requests': requests,
    'meeting': 'Auberge du lac',
    'at': minute(220),
    'commonStep': 13,
    'briefing':
        'Pause au col du Granier à 11 h 20. Déjeuner à l’auberge du lac.',
    'meal': [
      {
        'activity': 'moto',
        'people': 23,
        'vehicles': 20,
        'late': 2,
        'from': minute(210),
        'until': minute(230),
      },
      {
        'activity': 'gravel',
        'people': 7,
        'vehicles': 7,
        'late': 0,
        'from': minute(195),
        'until': minute(210),
      },
    ],
  });
  return GroupDay(data, mealOnly ? null : OutingBoard.fromJson(raw));
}

Future<GlobalKey> display(
  WidgetTester t,
  DayRequest request, {
  DayTab initial = DayTab.next,
  double width = 390,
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
        home: CoordinationPage(
          request: request,
          draftKey: 'test-branch',
          initial: initial,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final old = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = NoGps();
    addTearDown(() => GeolocatorPlatform.instance = old);
  });

  test('l’appel et les annonces suivent le nouveau départ, même à allure identique', () {
    final raw = boardData(self: 2);
    raw['group']['phase'] = 'Now';
    final rows = raw['group']['members'] as List;
    rows[1]['branch'] = 4;
    rows[1]['branchDuty'] = 'lead';
    rows[1]['duty'] = 'rider';
    rows[2]['branch'] = 8;
    rows[3]['branch'] = 4;
    raw['posts'][0]['branch'] = 4;
    raw['posts'][0]['pace'] = null;
    final board = OutingBoard.fromJson(raw);
    final stop = RollCall.fromJson({
      'id': 1,
      'name': 'Sommet',
      'closed': false,
      'at': now,
      'marks': [],
    });
    expect(stop.canMark(board.group, board.group.byId(3)!), isFalse);
    expect(stop.canMark(board.group, board.group.byId(4)!), isTrue);
    expect(board.posts.first.concerns(board.group.byId(3)!), isFalse);
    expect(board.posts.first.concerns(board.group.byId(4)!), isTrue);
    expect(
      callSummary(stop, board.group.members, 'gravel'),
      '0/4 personnes · 0/4 vélos',
    );
  });

  test(
    'un vélo poussé lentement ne déverrouille pas les décisions collectives',
    () {
      final stop = StopCheck(threshold: .4);
      for (final t in [1000, 2000, 3000, 4000]) {
        stop.accept(now: t, time: t, speed: .7, accuracy: 3, distance: 0);
      }
      expect(stop.stopped(4000), isFalse);
      expect(stop.moving, isTrue);
    },
  );

  test('23 personnes et 20 motos avant et après le transfert du binôme', () {
    final raw = boardData(self: 1);
    raw['group']['members'] = [
      for (int i = 1; i <= 23; i++)
        {
          'id': i,
          'name': 'Membre $i',
          'organizer': i == 1,
          'duty': 'rider',
          'pace': 'easy',
          'attendance': 'here',
          if (i > 20) 'pilot': i - 20,
        },
    ];
    final group = OutingBoard.fromJson(raw).group;
    for (final moved in [false, true]) {
      final state = Coordination.fromJson({
        'version': 2,
        'branches': [
          branch(1, 'Grenoble', [
            for (int i = 1; i <= 12; i++)
              if (i != 3 || !moved) i,
            21,
            22,
            if (!moved) 23,
          ]),
          branch(2, 'Chambéry', [
            for (int i = 13; i <= 20; i++) i,
            if (moved) ...[3, 23],
          ]),
        ],
      });
      final counts = state.branches.map((b) => state.count(b, group)).toList();
      expect(counts[0].people + counts[1].people, 23);
      expect(counts[0].vehicles + counts[1].vehicles, 20);
      expect(state.forMember(3), state.forMember(23));
      expect(state.forMember(3)!.id, moved ? 2 : 1);
    }
  });

  test('un détachement ne compte pas comme un retour, même avec un ancien pointage', () {
    final data = sample(
      requests: [
        {
          'id': 9,
          'kind': 'detach',
          'branch': 1,
          'members': [1, 3],
          'pending': [],
          'meeting': 'Station',
        },
      ],
    );
    final day = data.coordination;
    final b = day.branch(1)!;
    expect(day.status(b, 1), 'detached');
    expect(day.count(b, data.board!.group), (
      here: 0,
      people: 3,
      presentVehicles: 0,
      vehicles: 2,
      missing: 1,
    ));
    expect(day.canJoin(day.branch(2)!, data.board!.group), isFalse);
  });

  test('la comparaison refuse un retour voiture ou une arrivée en dehors du lieu choisi', () async {
    const a = Location(5.1, 45), b = Location(5.2, 45);
    final data = <String, dynamic>{
      'meters': 8800,
      'seconds': 610,
      'shape': [a.coordinates, b.coordinates],
    };
    Future<BoardData> route(BoardData command) async {
      expect(command['activity'], 'gravel');
      return data;
    }

    expect((await compareApproach(a, b, 'gravel', route)).error, isNotNull);
    data['cycle'] = {};
    expect((await compareApproach(a, b, 'gravel', route)).minutes, 11);
    data['shape'] = [a.coordinates, a.coordinates];
    expect((await compareApproach(a, b, 'gravel', route)).error, isNotNull);
  });

  testWidgets(
    'le serre-file confirme le feu vert après avoir vérifié les absences',
    (t) async {
      BoardData? sent;
      final key = await display(t, ([change]) async {
        sent = change;
        return sample();
      });
      await capture(t, key, 'regroupement-groupe');
      expect(find.text('2 sur 3'), findsOneWidget);
      expect(find.text('1 sur 2'), findsOneWidget);
      await tap(t, 'Voir les réponses manquantes (1)');
      expect(find.text('Axel'), findsOneWidget);
      expect(find.text('Salomé'), findsNothing);
      await tap(t, 'Mon groupe est prêt');
      expect(sent, isNull);
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, {
        'version': 3,
        'action': 'ready',
        'branch': 1,
        'state': 'ready',
      });
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'un pointage local ne gonfle jamais les présences reçues et reste réessayable',
    (t) async {
      int sent = 0;
      Future<GroupDay> api([BoardData? change]) async {
        if (change != null) {
          sent++;
          if (sent == 1) {
            throw DioException(
              requestOptions: RequestOptions(path: '/coordination'),
            );
          }
          expect(change, {
            'action': 'mark',
            'version': 3,
            'branch': 1,
            'state': 'here',
          });
        }
        return sample(cycling: true, received: sent == 2);
      }

      final key = await display(t, api);
      await capture(t, key, 'regroupement-sommet');
      await tap(t, 'Je suis arrivé');
      await tap(t, 'Je suis à l’arrêt');
      expect(find.text('2 sur 3'), findsNWidgets(2));
      expect(
        find.textContaining('Sur ce téléphone · Je suis arrivé'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
      await display(t, api);
      expect(sent, 1);
      await tap(t, 'Envoyer le pointage');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent, 2);
      expect(find.text('3 sur 3'), findsNWidgets(2));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('les branches fermées restent lisibles sans décision implicite', (
    t,
  ) async {
    final key = await display(
      t,
      ([change]) async => sample(self: 1, closed: true),
      initial: DayTab.departures,
    );
    await capture(t, key, 'regroupement-departs');
    expect(find.text('Fermé · Col fermé'), findsOneWidget);
    expect(find.text('Choisir la boucle longue'), findsNothing);
    await tap(t, 'Ajouter un départ');
    await capture(t, key, 'regroupement-ajouter');
    expect(find.text('Étape à suivre'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'un changement concurrent recharge le groupe sans renvoyer l’accord',
    (t) async {
      final sent = <BoardData>[];
      final key = await display(t, ([change]) async {
        if (change != null) {
          sent.add(change);
          final options = RequestOptions(path: '/coordination');
          throw DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 409),
          );
        }
        return sample(
          self: 3,
          cycling: true,
          requests: [
            if (sent.isEmpty)
              {
                'kind': 'relay',
                'branch': 1,
                'id': 9,
                'members': [3],
                'pending': [3],
                'until': minute(60),
              },
          ],
        );
      }, initial: DayTab.requests);
      await capture(t, key, 'regroupement-releve');
      await tap(t, 'Accepter la relève');
      await tap(t, 'Je suis à l’arrêt');
      expect(sent.single, {
        'version': 3,
        'action': 'answer',
        'id': 9,
        'value': true,
      });
      expect(find.text('Accepter la relève'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'le repas se consulte sans annuaire, position, commandes ou consignes',
    (t) async {
      final key = await display(t, ([change]) async => sample(mealOnly: true));
      await capture(t, key, 'regroupement-repas');
      expect(find.text('30 personnes attendues'), findsOneWidget);
      expect(find.textContaining('GPS'), findsNothing);
      expect(find.textContaining('Salomé'), findsNothing);
      expect(find.text('Départs'), findsNothing);
      expect(find.textContaining('Granier'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'les fenêtres et le repas restent lisibles avec du texte agrandi',
    (t) async {
      await display(
        t,
        ([change]) async => sample(self: 1),
        initial: DayTab.meeting,
        width: 320,
        scale: 2,
      );
      expect(t.takeException(), isNull);
      final active = find.byWidgetPredicate(
        (w) => w is ChoiceChip && w.selected,
      );
      expect(active.hitTestable(), findsOneWidget);
      expect(t.getRect(active).left, greaterThanOrEqualTo(0));
      expect(t.getRect(active).right, lessThanOrEqualTo(320));
      expect(find.text('Déclarer une arrivée'), findsNWidgets(2));
      await t.pumpWidget(const SizedBox());
    },
  );
}
