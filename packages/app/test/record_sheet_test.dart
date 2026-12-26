import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/profile/rider/atlas_sketch.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/record_sheet.dart';
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _atlas = RiderAtlas(
  traces: {
    9: [
      [(5.9, 45.4), (5.95, 45.45), (6.0, 45.46), (6.03, 45.52)],
      [(6.05, 45.53), (6.06, 45.5), (6.08, 45.5), (6.1, 45.43)],
    ],
  },
);

Logbook _book({bool personal = false}) => Logbook.fromJson({
  'owner': 3,
  'companions': 2,
  'bikes': [
    if (!personal)
      for (final (id, brand, model, cc) in [
        (7, 'Yamaha', 'Tracer 9 GT', 890),
        (8, 'Royal Enfield', 'Interceptor 650', 648),
      ])
        {
          'id': id,
          'active': id == 8,
          'spec': {
            'brand': brand,
            'model': model,
            'year': 2024,
            'cc': cc,
            'tankDl': 150,
            'consumptionDl': 52,
            'fuel': 'SP98',
          },
        },
  ],
  'records': [
    {
      'id': personal ? -11 : 9,
      'date': DateTime(2026, 12, 6, 14, 25).millisecondsSinceEpoch,
      'title': 'D’une rive à l’autre · Au fil du Bourget',
      if (!personal) 'event': 37,
      if (!personal) 'meters': 27710,
      if (!personal) 'bike': 7,
    },
  ],
});

void main() {
  loadVisualFonts();
  late Future<RecordChoice?> choice;

  Future<GlobalKey> render(
    WidgetTester t, {
    bool personal = false,
    int? fromEvent,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(scale == 1 ? 390 : 320, 844);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    final book = _book(personal: personal);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: personal ? HollyTheme.light : HollyTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: scale > 1,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    choice = showRecordSheet(
                      context,
                      record: book.records.single,
                      book: book,
                      fromEvent: fromEvent,
                      atlas: _atlas,
                    );
                  },
                  child: const Text('Trajet'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Trajet'));
    await t.pumpAndSettle();
    return key;
  }

  testWidgets('La moto de ce trajet reste distincte de la moto active', (
    t,
  ) async {
    final key = await render(t);
    expect(find.text('27,7 km'), findsOneWidget);
    expect(find.textContaining('14:25'), findsOneWidget);
    expect(t.widget<AtlasSketch>(find.byType(AtlasSketch)).recording, 9);
    final bikes = t.widgetList<RideSheetOption>(find.byType(RideSheetOption));
    expect(bikes.first.selected, isTrue);
    expect(bikes.first.onTap, isNull);
    expect(bikes.last.selected, isFalse);
    expect(bikes.last.subtitle, contains('Moto active'));
    await capture(t, key, 'carnet-trajet');
    await t.tap(find.text('Royal Enfield Interceptor 650'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.assign, bike: 8));

    await t.tap(find.text('Trajet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Retirer l’association'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.assign, bike: null));
  });

  testWidgets('La carte et la sortie restent accessibles en gros caractères', (
    t,
  ) async {
    final key = await render(t, scale: 1.8, fromEvent: 37);
    await capture(t, key, 'carnet-trajet-etroit');
    await t.tap(find.text('Voir le tracé'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.map, bike: null));
    await t.tap(find.text('Trajet'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Revenir à la sortie'));
    await t.pumpAndSettle();
    await t.tap(find.text('Revenir à la sortie'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.event, bike: null));
  });

  testWidgets('Balade privée sans tracé ni moto, aucun lien vers le club', (
    t,
  ) async {
    final key = await render(t, personal: true);
    expect(find.byType(AtlasSketch), findsNothing);
    expect(find.text('Voir le tracé'), findsNothing);
    expect(find.text('Ouvrir la sortie du club'), findsNothing);
    expect(find.text('Retirer l’association'), findsNothing);
    await capture(t, key, 'carnet-trajet-prive');
    await t.tap(find.text('Ouvrir la balade personnelle'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.personal, bike: null));
    await t.tap(find.text('Trajet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ajouter une moto au garage'));
    await t.pumpAndSettle();
    expect(await choice, (action: RecordAction.garage, bike: null));
  });
}
