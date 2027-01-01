import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioException, RequestOptions, Response;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/season/season.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'club_presets.dart';
import 'event/visual_helpers.dart';

final class _WorkoutFile extends PlatformFile {
  @override
  String get name => 'col.fit';
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(Uint8List(20));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WorkoutPicker extends FilePickerPlatform {
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _WorkoutFile();
}

final now = DateTime.now();
final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
final start = DateTime(
  now.year,
  now.month,
  now.day + 2,
  9,
).millisecondsSinceEpoch;
const bike = 'c:road:Opale';
const other = 'c:gravel:Atlas';
final objective = <String, dynamic>{
  'name': 'La traversée des Alpes',
  'days': [2, 4, 6],
  'date': DateTime(now.year + 1, 7, 18).millisecondsSinceEpoch,
};
final session = <String, dynamic>{
  'id': 1,
  'name': 'Répétitions en côte',
  'activity': 'road',
  'start': start,
  'kind': 'endurance',
  'target': 32,
  'blocks': [
    {'name': 'Échauffement', 'unit': 'seconds', 'target': 600, 'repeat': 1},
    {'name': 'Montée', 'unit': 'seconds', 'target': 180, 'repeat': 4},
    {'name': 'Récupération', 'unit': 'seconds', 'target': 600, 'repeat': 1},
  ],
};
final entry = <String, dynamic>{
  'name': 'Col des Ayes',
  'activity': 'road',
  'source': 'phone',
  'meters': 15000,
  'seconds': 2800,
  'start': start - 864000000,
  'key': 'p:1',
  'selected': true,
  'electric': false,
  'load': 2,
};
final second = <String, dynamic>{
  ...entry,
  'source': 'fit',
  'device': 'Compteur',
  'start': start - 432000000,
  'key': 'f:2',
  'load': 6,
  'electric': true,
};
final comparison = <String, dynamic>{
  'first': second,
  'second': entry,
  'length': 2000,
  'common': 1750,
  'sections': [
    for (int i = 0; i < 8; i++)
      {
        'from': 250 * i,
        'to': 250 * (i + 1),
        'first': {
          'speed': [16, 15, 12, 16, 19, 17, 14, 13][i],
          'seconds': 68,
          'pause': 0,
          'ascent': 22,
          'power': 180,
        },
        'second': i == 2
            ? null
            : {
                'speed': [14, 11, 15, 14, 16, 15, 12, 10][i],
                'seconds': 72,
                'pause': 3,
                'ascent': 22,
              },
      },
  ],
};
JsonMap season() => {
  'revision': 12,
  'goal': objective,
  'sessions': [session],
  'outings': [],
  'records': [second, entry],
  'bikes': [
    {
      'key': bike,
      'name': 'Opale',
      'activity': 'road',
      'electric': true,
      'capacity': 500,
      'estimate': 11,
    },
    {'key': other, 'name': 'Atlas', 'activity': 'gravel', 'electric': false},
  ],
  'components': [
    {
      'id': 13,
      'name': 'Roues carbone',
      'kind': 'wheel',
      'bike': bike,
      'since': start - 6048000000,
      'retired': false,
      'meters': 1156200,
      'seconds': 171200,
      'limitMeters': 2000000,
      'limitHours': 100,
      'moves': [
        {'at': start - 6048000000, 'bike': bike},
      ],
      'services': [
        {
          'at': start - 600000000,
          'text': 'Contrôle de la tension',
          'invoice': 'AT-2026',
          'cost': 1900,
        },
      ],
    },
  ],
  'consumptions': [
    {
      'bike': bike,
      'spent': 1650,
      'rate': 10,
      'range': 50,
      'count': 4,
      'delta': -2,
      'distance': 46,
      'trips': [
        {'key': 'p:1', 'cost': 120},
      ],
    },
  ],
  'readings': [
    {
      'id': 2,
      'bike': bike,
      'at': start - 400000000,
      'amount': 230,
      'cost': 350,
      'odometer': 1340,
      'before': 30,
      'after': 76,
    },
  ],
};

final board = <String, dynamic>{
  'admin': true,
  'events': [
    {
      'id': 2,
      'name': 'Balade du lac',
      'start': start,
      'phase': 'Scheduled',
      'manager': false,
      'session': {
        'title': 'Grimper ensemble',
        'revision': 2,
        'members': [],
        'options': [
          {
            'activity': 'road',
            'name': 'Endurance',
            'gear': 'Vélo de route',
            'meeting': 'Parking du lac',
            'minutes': 60,
          },
          {
            'activity': 'mtb',
            'name': 'Maniabilité',
            'gear': 'VTT',
            'meeting': 'Parking du lac',
            'minutes': 45,
          },
        ],
      },
    },
    {
      'id': 1,
      'name': 'Le col des Ayes',
      'start': start - 604800000,
      'phase': 'Finished',
      'manager': true,
    },
  ],
  'challenges': [
    {
      'id': 7,
      'title': 'Les cols du massif',
      'target': 20,
      'progress': 12,
      'activity': 'gravel',
      'items': ['Col des Ayes'],
      'mine': ['Col des Ayes'],
      'badge': true,
    },
  ],
  'assets': [
    {
      'event': 1,
      'key': 'credit:1:2',
      'kind': 'credit',
      'label': 'Camille',
      'mine': true,
      'allowed': true,
    },
  ],
};
void main() {
  loadVisualFonts();
  late GlobalKey key;
  late List<JsonMap> sent;
  setUp(() {
    key = GlobalKey();
    sent = [];
  });
  Future<bool> submit(JsonMap body) async {
    sent.add(body);
    return true;
  }

  Future<void> render(
    WidgetTester t,
    Widget body, {
    bool club = false,
    ThemeData? theme,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? HollyTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: key, child: child),
        ),
        home: EventWorkspace(
          title: club ? 'La saison du club' : 'Ma saison',
          body: body,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> page(
    WidgetTester t,
    String tab, {
    JsonMap? data,
    ClubSubmit? save,
    ThemeData? theme,
    Size size = const Size(390, 844),
    double scale = 1,
  }) => render(
    t,
    SeasonView(
      initial: tab,
      data: data ?? season(),
      submit: save ?? submit,
      fetch: (path, [body]) async => comparison,
      bytes: (_) async => Uint8List(0),
      preview: (_) async => {},
    ),
    theme: theme,
    size: size,
    scale: scale,
  );
  Future<void> team(
    WidgetTester t,
    String tab, {
    JsonMap? data,
    ThemeData? theme,
    Size size = const Size(390, 844),
    double scale = 1,
    ClubSubmit? save,
  }) => render(
    t,
    CollectiveView(
      initial: tab,
      submit: save ?? submit,
      data: data ?? board,
      event: 1,
      request: ([body]) async {
        sent.add(body!);
        if (body['action'] == 'preview') {
          return {
            'revision': 'accepted',
            'assets': [
              for (final asset in board['assets'])
                if (body['keys'].contains(asset['key'])) asset,
            ],
            'missing': [],
          };
        }
        final r = RequestOptions(path: 'book');
        throw DioException(
          requestOptions: r,
          response: Response(requestOptions: r, statusCode: 409),
        );
      },
    ),
    club: true,
    theme: theme,
    size: size,
    scale: scale,
  );
  Future<void> tap(WidgetTester t, String text) async {
    final f = find.text(text).first;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  test('a club booking fills one slot, other sessions and days past the goal are excluded', () {
    final start = DateTime(2027, 4, 5);
    final out = <String, dynamic>{
      'id': 5,
      'name': 'Lac',
      'activity': 'gravel',
      'start': DateTime(2027, 4, 6, 9).millisecondsSinceEpoch,
    };
    final session = <String, dynamic>{
      'start': DateTime(2027, 4, 8, 7).millisecondsSinceEpoch,
    };
    final result = weekSuggestions(
      start,
      {...objective, 'date': DateTime(2027, 4, 9).millisecondsSinceEpoch},
      [session],
      [out],
      start,
    );
    expect(result.single['event'], 5);
    expect(result.single['activity'], 'gravel');
    expect(
      weekSuggestions(
        start,
        objective,
        [...result, session],
        [out],
        start,
      ).where((s) => s['event'] == 5),
      isEmpty,
    );
  });
  testWidgets(
    'calendar shows the next workout and lets me move it without replacing the blocks',
    (t) async {
      await page(t, 'Calendrier');
      await capture(t, key, 'season-calendar');
      await tap(t, 'Liste');
      await tap(t, 'Modifier ou déplacer');
      await capture(t, key, 'season-blocks');
      await tap(t, 'Enregistrer la séance');
      expect(sent.single['session']['blocks'], session['blocks']);
      expect(sent.single['revision'], 12);
    },
  );
  testWidgets(
    'a workout survives a failed save and an accidental back gesture',
    (t) async {
      await render(
        t,
        SeasonView(
          data: season(),
          submit: (body) async {
            sent.add(body);
            return sent.length > 1;
          },
          fetch: (path, [body]) async => {},
          bytes: (_) async => Uint8List(0),
          preview: (_) async => {},
        ),
      );
      await tap(t, 'Liste');
      await tap(t, 'Modifier ou déplacer');
      await t.enterText(find.byType(TextFormField).first, 'Montée du lac');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Continuer la saisie');
      await tap(t, 'Enregistrer la séance');
      expect(find.textContaining('Séance non confirmée'), findsOneWidget);
      expect(find.text('Montée du lac'), findsOneWidget);
      await tap(t, 'Enregistrer la séance');
      expect(find.text('Enregistrer la séance'), findsNothing);
      expect(sent, hasLength(2));
      expect(sent.last, sent.first);
      expect(sent.last['session']['name'], 'Montée du lac');
    },
  );
  testWidgets(
    'two different activities close in time require confirmation before both count',
    (t) async {
      final original = FilePickerPlatform.instance;
      FilePickerPlatform.instance = _WorkoutPicker();
      addTearDown(() => FilePickerPlatform.instance = original);
      await render(
        t,
        SeasonView(
          initial: 'Activités',
          data: season(),
          submit: submit,
          fetch: (path, [body]) async => {'samples': []},
          bytes: (_) async => Uint8List(0),
          preview: (_) async => {
            'record': second,
            'samples': [],
            'matches': [entry],
          },
        ),
      );
      await tap(t, 'Importer une activité');
      await tap(t, 'Garder la source actuelle');
      await t.tap(find.text('Deux activités distinctes').last);
      await t.pumpAndSettle();
      await tap(t, 'Valider mon choix');
      expect(sent, isEmpty);
      await tap(t, 'Compter les deux');
      expect(sent.single['path'], '/season/import?revision=12');
    },
  );
  testWidgets(
    'a skipped repeat is not counted twice and keeps the private note',
    (t) async {
      final data = season()
        ..['sessions'] = [
          {
            ...session,
            'feeling': 'Bonne reprise',
            'result': {
              'seconds': 1170,
              'bike': bike,
              'meters': 7400,
              'laps': [
                {'block': 0, 'repeat': 0, 'state': 'done', 'seconds': 600},
                for (int i = 0; i < 3; i++)
                  {
                    'block': 1,
                    'repeat': i,
                    'state': i < 2 ? 'done' : 'partial',
                    'seconds': i < 2 ? 180 : 90,
                  },
              ],
            },
          },
        ];
      await page(t, 'Calendrier', data: data);
      await tap(t, 'Liste');
      expect(find.textContaining('3 blocs sur 6'), findsOneWidget);
      await tap(t, 'Enregistrer mon ressenti');
      await t.enterText(
        find.byType(TextFormField).last,
        'Progression régulière',
      );
      await t.tap(find.text('Enregistrer mon ressenti').last);
      await t.pumpAndSettle();
      expect(sent.single['feeling'], 'Progression régulière');
    },
  );
  testWidgets('activities and FIT tools are accessible from the journal', (
    t,
  ) async {
    await page(t, 'Activités');
    expect(find.text('Importer une activité'), findsOneWidget);
    await capture(t, key, 'season-activities');
  });
  testWidgets('climb aligns distances with missing sections', (t) async {
    await page(t, 'Mes ascensions');
    await tap(t, 'Comparer deux passages');
    await tap(t, 'Comparer');
    expect(find.textContaining('EN COMMUN'), findsOneWidget);
    await capture(t, key, 'season-climb');
  });
  testWidgets(
    'component transfer asks for source, destination and confirmation',
    (t) async {
      await page(t, 'Composants');
      expect(find.textContaining('Reste 843,80 km'), findsOneWidget);
      await capture(t, key, 'season-components');
      await tap(t, 'Historique et factures');
      await t.ensureVisible(find.text('Pose · Opale'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Facture · AT-2026')).dy,
        lessThan(t.getTopLeft(find.text('Pose · Opale')).dy),
      );
      await capture(t, key, 'season-history');
      await tap(t, 'Historique et factures');
      await tap(t, 'Transférer cette pièce');
      await capture(t, key, 'season-transfer');
      expect(sent, isEmpty);
      await tap(t, 'Confirmer le transfert');
      expect(sent.single['bike'], other);
      expect(sent.single['from'], bike);
    },
  );
  testWidgets('a component cannot be serviced before its first installation', (
    t,
  ) async {
    final data = season();
    final part = data['components'].first;
    part['since'] = start;
    part['moves'].first['at'] = start;
    part['services'].clear();
    await page(t, 'Composants', data: data);
    await tap(t, 'Ajouter une intervention');
    await t.enterText(find.byType(TextFormField).first, 'Réglage');
    await tap(t, 'Enregistrer');
    expect(find.textContaining('La première pose date du'), findsOneWidget);
    expect(sent, isEmpty);
  });
  testWidgets(
    'a failed component service keeps its amount and private invoice',
    (t) async {
      await page(
        t,
        'Composants',
        save: (body) async {
          sent.add(body);
          return sent.length > 1;
        },
      );
      await tap(t, 'Ajouter une intervention');
      final inputs = find.byType(TextFormField);
      await t.enterText(inputs.at(0), 'Changement de rayon');
      await t.enterText(inputs.at(1), '20,75');
      await t.enterText(inputs.at(2), 'FA-291');
      await tap(t, 'Enregistrer');
      expect(
        find.textContaining('Enregistrement non confirmé'),
        findsOneWidget,
      );
      expect(find.text('20,75'), findsOneWidget);
      await tap(t, 'Enregistrer');
      expect(sent, hasLength(2));
      expect(sent.last, sent.first);
      expect(sent.last['cost'], 2075);
      expect(sent.last['invoice'], 'FA-291');
      expect(sent.last.containsKey('euros'), isFalse);
    },
  );
  testWidgets(
    'a reading checks the previous odometer and keeps the entry for retry',
    (t) async {
      await page(
        t,
        'Consommation',
        save: (body) async {
          sent.add(body);
          return sent.length > 1;
        },
      );
      await tap(t, 'Ajouter un relevé');
      await capture(t, key, 'season-reading');
      expect(find.textContaining('Dernier relevé'), findsOneWidget);
      final inputs = find.byType(TextFormField);
      await t.enterText(inputs.at(0), '1300');
      await t.enterText(inputs.at(2), '1,25');
      await t.enterText(inputs.at(3), '30');
      await t.enterText(inputs.at(4), '80');
      await tap(t, 'Enregistrer le relevé');
      expect(find.textContaining('au moins 1340 km'), findsOneWidget);
      expect(sent, isEmpty);
      await t.enterText(inputs.at(0), '1405');
      await tap(t, 'Enregistrer le relevé');
      expect(
        find.textContaining('Enregistrement non confirmé'),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, 'Continuer la saisie');
      expect(find.text('1,25'), findsOneWidget);
      await tap(t, 'Enregistrer le relevé');
      expect(sent, hasLength(2));
      expect(sent.last, sent.first);
      expect(sent.last['reading']['odometer'], 1405);
      expect(sent.last['reading']['cost'], 125);
      expect(sent.last['reading']['amount'], isNull);
    },
  );
  testWidgets(
    'archived components and readings remain readable on a narrow phone',
    (t) async {
      final data = season();
      final part = data['components'].first;
      part['retired'] = true;
      part['until'] = start - 500000000;
      await page(
        t,
        'Composants',
        data: data,
        size: const Size(320, 640),
        scale: 1.9,
        theme: HollyTheme.forClub(Brightness.light, presetClub('glacier')),
      );
      await tap(t, 'Voir les pièces retirées');
      await tap(t, 'Historique et factures');
      expect(find.textContaining('Retirée le'), findsOneWidget);
      expect(find.textContaining('Reste '), findsNothing);
      expect(find.text('Transférer cette pièce'), findsNothing);
      await t.ensureVisible(find.text('Facture · AT-2026'));
      await t.pumpAndSettle();
      await capture(t, key, 'season-archive-compact');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await page(
        t,
        'Consommation',
        size: const Size(320, 640),
        scale: 1.9,
        theme: HollyTheme.forClub(Brightness.dark, presetClub('grenat')),
      );
      await capture(t, key, 'season-energy-compact');
      await t.scrollUntilVisible(
        find.text('Supprimer le relevé'),
        280,
        scrollable: find
            .descendant(
              of: find.byType(ClubList),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tap(t, 'Supprimer le relevé');
      expect(
        find.textContaining('Les coûts et les moyennes seront recalculés.'),
        findsOneWidget,
      );
      await tap(t, 'Annuler');
      expect(sent, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('observed rate is only applied after confirmation', (t) async {
    await page(t, 'Consommation');
    await capture(t, key, 'season-energy');
    await tap(t, 'Ajuster le profil');
    expect(sent, isEmpty);
    await tap(t, 'Confirmer');
    expect(sent.single['action'], 'adjust');
  });
  testWidgets('a variant never submits a workout result', (t) async {
    await team(t, 'Séances du club');
    await capture(t, key, 'season-team');
    await tap(t, 'Choisir ma séance');
    expect(sent, isEmpty);
    await t.tap(find.text('Choisir ma séance').last);
    await t.pumpAndSettle();
    expect(sent.single, {
      'action': 'choose',
      'event': 2,
      'revision': 2,
      'choice': 0,
    });
  });
  final empty = {...board, 'challenges': <JsonMap>[]};
  testWidgets(
    'a club challenge can be created with a typed or stepped target',
    (t) async {
      await team(t, 'Défis', data: empty);
      await capture(t, key, 'season-empty');
      await tap(t, 'Créer un défi');
      await capture(t, key, 'season-new-challenge');
      await tap(t, 'Créer le défi');
      expect(find.text('Champ requis'), findsOneWidget);
      expect(sent, isEmpty);
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, '  Les cols du Vercors ');
      await t.enterText(fields.last, '501');
      await tap(t, 'Créer le défi');
      expect(find.textContaining('1 à 500'), findsOneWidget);
      expect(sent, isEmpty);
      await t.enterText(fields.last, '1');
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Retirer une découverte'));
      await t.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      await t.tap(find.byTooltip('Ajouter une découverte'));
      await t.pumpAndSettle();
      await tap(t, 'Gravel');
      await capture(t, key, 'season-activity');
      await tap(t, 'Moto');
      await tap(t, 'Créer le défi');
      expect(sent.single, {
        'action': 'challenge',
        'title': 'Les cols du Vercors',
        'activity': 'moto',
        'target': 2,
      });
    },
  );
  testWidgets('closing a changed challenge offers to keep editing or discard', (
    t,
  ) async {
    await team(t, 'Défis', data: empty);
    await tap(t, 'Créer un défi');
    await t.enterText(find.byType(TextFormField).first, 'Lacs et sommets');
    await t.tap(find.byTooltip('Fermer'));
    await t.pumpAndSettle();
    await tap(t, 'Continuer la saisie');
    expect(find.text('Lacs et sommets'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, 'Abandonner');
    expect(find.text('Nouveau défi'), findsNothing);
    expect(sent, isEmpty);
  });
  testWidgets('a failed creation keeps the draft in the club palette', (
    t,
  ) async {
    await team(
      t,
      'Défis',
      data: empty,
      theme: HollyTheme.forClub(Brightness.dark, presetClub('chrome')),
      save: (body) async {
        sent.add(body);
        return sent.length > 1;
      },
    );
    await tap(t, 'Créer un défi');
    await capture(t, key, 'season-create-chrome');
    await t.enterText(find.byType(TextFormField).first, 'Lacs et sommets');
    await tap(t, 'Créer le défi');
    expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
    expect(find.text('Lacs et sommets'), findsOneWidget);
    await tap(t, 'Créer le défi');
    expect(sent.first, sent.last);
    expect(sent.last['target'], 20);
    expect(find.text('Nouveau défi'), findsNothing);
  });
  testWidgets('challenge actions stay reachable with keyboard and large text', (
    t,
  ) async {
    await team(
      t,
      'Défis',
      data: empty,
      theme: HollyTheme.forClub(Brightness.light, presetClub('glacier')),
      size: const Size(320, 680),
      scale: 1.5,
    );
    await tap(t, 'Créer un défi');
    await t.enterText(find.byType(TextFormField).first, 'Les sommets');
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    await t.pumpAndSettle();
    await capture(t, key, 'season-keyboard');
    expect(t.getBottomLeft(find.text('Créer le défi')).dy, lessThan(410));
    await tap(t, 'Créer le défi');
    expect(sent.single['title'], 'Les sommets');
  });
  testWidgets(
    'members without challenges see the rules without an admin action',
    (t) async {
      await team(
        t,
        'Défis',
        data: {...empty, 'admin': false},
        theme: HollyTheme.light,
      );
      expect(find.text('Créer un défi'), findsNothing);
      expect(find.text('COMMENT PARTICIPER ?'), findsOneWidget);
      await capture(t, key, 'season-empty-light');
      await tap(t, 'Séances du club');
      expect(find.text('Grimper ensemble'), findsOneWidget);
    },
  );
  testWidgets('duplicate challenge names do not inflate the preview', (
    t,
  ) async {
    await team(t, 'Défis');
    await capture(t, key, 'season-challenges');
    await tap(t, 'Proposer ma contribution');
    await t.enterText(find.byType(TextFormField), 'COL des AYÈS');
    await t.pumpAndSettle();
    expect(find.textContaining('Déjà reconnu'), findsOneWidget);
    await capture(t, key, 'season-challenge');
    await tap(t, 'Confirmer la contribution');
    expect(sent.single.containsKey('speed'), isFalse);
  });
  testWidgets(
    'A season book only includes explicitly selected, authorized elements',
    (t) async {
      await team(t, 'Récit de saison');
      await tap(t, 'Gérer mes accords');
      await t.ensureVisible(find.text('Contenu · 0/32'));
      await t.pumpAndSettle();
      await capture(t, key, 'season-consent');
      expect(find.text('Accord donné'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Prévisualiser le montage'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, 'Prévisualiser le montage');
      expect(sent.single['keys'], isEmpty);
      expect(find.text('Avec Camille'), findsNothing);
      expect(find.text('Prévisualiser le montage'), findsNothing);
      expect(find.text('Exporter le livre').hitTestable(), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Gérer mes accords'),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, 'Accord donné');
      expect(sent.last, {
        'action': 'consent',
        'key': 'credit:1:2',
        'allowed': false,
      });
      expect(find.text('Exporter le livre'), findsNothing);
    },
  );
  testWidgets('A refresh while rendering invalidates the season preview', (
    t,
  ) async {
    final data = ValueNotifier<JsonMap>(board);
    final answer = Completer<JsonMap>();
    addTearDown(data.dispose);
    await render(
      t,
      ValueListenableBuilder<JsonMap>(
        valueListenable: data,
        builder: (_, latest, _) => CollectiveView(
          initial: 'Récit de saison',
          event: 1,
          data: latest,
          submit: submit,
          request: ([body]) => answer.future,
        ),
      ),
      club: true,
    );
    await t.scrollUntilVisible(
      find.text('Prévisualiser le montage'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ClubList),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Prévisualiser le montage'));
    await t.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    data.value = {...board, 'assets': []};
    await t.pump();
    answer.complete({
      'revision': 'stale',
      'assets': board['assets'],
      'missing': [],
    });
    await t.pumpAndSettle();
    expect(find.text('Exporter le livre'), findsNothing);
    expect(find.text('Avec Camille'), findsNothing);
    expect(find.textContaining('Aucun élément autorisé'), findsOneWidget);
    expect(find.text('Prévisualiser le montage'), findsOneWidget);
  });
  testWidgets(
    'Consent and preview stay reachable at 190 percent with a club theme',
    (t) async {
      await team(
        t,
        'Récit de saison',
        size: const Size(320, 640),
        scale: 1.9,
        theme: HollyTheme.forClub(Brightness.light, presetClub('glacier')),
      );
      final scroll = find
          .descendant(
            of: find.byType(ClubList),
            matching: find.byType(Scrollable),
          )
          .first;
      await t.scrollUntilVisible(
        find.text('Gérer mes accords'),
        250,
        scrollable: scroll,
      );
      await tap(t, 'Gérer mes accords');
      await Scrollable.ensureVisible(
        t.element(find.text('Accord donné')),
        alignment: .65,
      );
      await t.pumpAndSettle();
      await capture(t, key, 'season-consent-compact');
      await t.scrollUntilVisible(
        find.text('Prévisualiser le montage'),
        250,
        scrollable: scroll,
      );
      await tap(t, 'Prévisualiser le montage');
      await t.scrollUntilVisible(
        find.text('Exporter le livre'),
        250,
        scrollable: scroll,
      );
      await tap(t, 'Exporter le livre');
      expect(
        find.textContaining('accords ou les contenus').hitTestable(),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('withdrawal after preview blocks export and clears approval', (
    t,
  ) async {
    await team(t, 'Récit de saison');
    await capture(t, key, 'season-book');
    await t.drag(find.byType(ListView).first, const Offset(0, -510));
    await t.pumpAndSettle();
    final credits = find
        .descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Le col des Ayes'),
        )
        .last;
    await t.ensureVisible(credits);
    await t.pumpAndSettle();
    await t.tap(credits);
    await t.pumpAndSettle();
    await tap(t, 'Camille');
    await t.ensureVisible(find.text('Prévisualiser le montage'));
    await t.pumpAndSettle();
    await capture(t, key, 'season-montage');
    await tap(t, 'Prévisualiser le montage');
    await t.drag(find.byType(ListView).first, const Offset(0, -410));
    await t.pumpAndSettle();
    await capture(t, key, 'season-proof');
    await tap(t, 'Exporter le livre');
    expect(sent.last['revision'], 'accepted');
    expect(find.text('Exporter le livre'), findsNothing);
    expect(find.textContaining('accords ou les contenus'), findsOneWidget);
  });
}
