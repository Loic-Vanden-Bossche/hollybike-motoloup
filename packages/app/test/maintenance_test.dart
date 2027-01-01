import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/types/event_journey_step.dart';
import 'package:hollybike/profile/rider/logbook.dart';
import 'package:hollybike/profile/rider/maintenance/departure_maintenance.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance.dart';
import 'package:hollybike/profile/rider/maintenance/maintenance_page.dart';
import 'package:hollybike/profile/rider/maintenance/service_editor.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';
import 'trip_test.dart' as trip show details;

final class _Document extends PlatformFile {
  final Uint8List payload;
  _Document(this.payload);
  @override
  String get name => 'facture.pdf';
  @override
  Uri get uri => Uri.parse('content://documents/facture');
  @override
  int? lengthSync() => null;
  @override
  Future<int?> length() async => null;
  @override
  Never get xFile => throw UnsupportedError('content URI');
  @override
  Future<Uint8List> readAsBytes() => throw UnsupportedError('stream only');
  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield payload.sublist(0, 5);
    yield payload.sublist(5);
  }
}

class _Picker extends FilePickerPlatform {
  Uint8List payload = Uint8List(4194305);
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
  }) async => _Document(payload);
}

class _Account extends Fake implements AuthPersistence {
  final session = AuthSession(
    token: '',
    refreshToken: '',
    deviceId: 'demo',
    host: 'https://example.invalid',
    email: 'rider@example.invalid',
  );
  @override
  Future<AuthSession?> get currentSession async => session;
  @override
  Future<AuthSession?> find(SessionKey key) async => session;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class _LocalRide extends Fake implements SoloRide {
  @override
  final DateTime date;
  @override
  final int owner, bike, meters = 5000;
  @override
  final bool saved;
  _LocalRide(this.date, {this.owner = 1, this.bike = 7, this.saved = true});
}

RiderJson _data(DateTime now) => {
  'bike': 7,
  'name': 'Yamaha Ténéré 700',
  'revision': 3,
  'reading': 17800,
  'measured': now.subtract(const Duration(days: 45)).millisecondsSinceEpoch,
  'meters': 840000,
  'rows': <RiderJson>[
    {
      'id': 4,
      'entry': {
        'kind': 'oil',
        'done': false,
        'km': 19000,
        'date': tripDate(now.add(const Duration(days: 42))),
      },
    },
    {
      'id': 3,
      'entry': {
        'kind': 'insurance',
        'done': false,
        'date': tripDate(now.add(const Duration(days: 5))),
      },
    },
    {
      'id': 2,
      'entry': {
        'kind': 'tires',
        'done': true,
        'km': 17840,
        'cents': 28950,
        'date': tripDate(now.subtract(const Duration(days: 30))),
        'note': 'Train avant et arrière · Chambéry',
      },
      'invoice': 'pdf',
    },
    {
      'id': 1,
      'entry': {
        'kind': 'service',
        'done': true,
        'km': 15000,
        'date': tripDate(now.subtract(const Duration(days: 84))),
      },
    },
  ],
};

class _Source implements MaintenanceSource {
  final data = _data(DateTime.now());
  RiderJson? last;
  bool offline = false;

  @override
  Future<MaintenanceBook> maintenance([int? bike, RiderJson? change]) async {
    if (offline && change == null) throw StateError('offline');
    if (change != null) {
      last = change;
      if (bike != 7 || change['revision'] != data['revision']) {
        throw StateError('Mauvais carnet ou mauvaise révision');
      }
      if (offline) throw StateError('offline');
      data['revision']++;
      if (change['action'] == 'counter') {
        data['reading'] = change['reading'];
        data['meters'] = 0;
      } else {
        final rows = data['rows'] as List;
        rows.removeWhere((e) => e['id'] == change['id']);
        for (final key in ['entry', 'next']) {
          if (change[key] != null) {
            rows.add({
              'id': (data['revision'] as int) * 10 + (key == 'next' ? 1 : 0),
              'entry': change[key],
            });
          }
        }
      }
    }
    return MaintenanceBook.fromJson(data);
  }

  @override
  Future<Uint8List> invoice(int bike, int id, String type) =>
      throw UnimplementedError();
}

Future<GlobalKey> _mount(
  WidgetTester tester,
  Widget home, {
  bool narrow = false,
  bool light = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(narrow ? 320 : 390, 860);
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: light ? HollyTheme.light : HollyTheme.dark,
        debugShowCheckedModeBanner: false,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            disableAnimations: narrow,
            textScaler: TextScaler.linear(narrow ? 1.8 : 1),
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  test('Only subsequent saved solo rides for this owner and bike are added locally', () async {
    final auth = _Account(), client = DioClient(authPersistence: auth);
    final data = _data(DateTime(2026, 3, 28));
    final reading = DateTime.fromMillisecondsSinceEpoch(data['measured']);
    final after = reading.add(const Duration(hours: 2));
    final service = RiderService(
      client,
      auth.session.key,
      1,
      privateRides: [
        _LocalRide(reading),
        _LocalRide(after),
        _LocalRide(after, bike: 8),
        _LocalRide(after, owner: 2),
        _LocalRide(after, saved: false),
      ],
    );
    addTearDown(service.close);
    var owner = 1;
    final requests = <RequestOptions>[];
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.path.contains('invoice')
                  ? {'data': 'AQID', 'type': 'pdf'}
                  : {'owner': owner, 'book': data},
            ),
          );
        },
      ),
    );
    final book = (await service.maintenance())!;
    expect(book.meters, 18645000);
    expect(requests.single.uri.path, '/api/rider/maintenance');
    expect(requests.single.data, isNull);
    final edit = {'action': 'counter', 'revision': 3, 'reading': 19000};
    await service.maintenance(7, edit);
    expect(requests.last.data, edit);
    expect(await service.invoice(7, 2, 'pdf'), [1, 2, 3]);
    expect(requests.last.uri.path, '/api/rider/maintenance/7/invoice/2');
    owner = 9;
    await expectLater(service.maintenance(), throwsStateError);
  });

  test('Inclusive thresholds on all days, independent of the current map and recorded history', () {
    final d = trip.details();
    final data = _data(DateTime(2027, 6, 13));
    data['meters'] = 597500;
    final rows = data['rows'] as List;
    rows.add({
      'id': 5,
      'entry': {'kind': 'inspection', 'done': false, 'date': '2027-06-20'},
    });
    rows.add({
      'id': 6,
      'entry': {'kind': 'brakes', 'done': false, 'km': 19001},
    });
    rows.add({
      'id': 7,
      'entry': {'kind': 'chain', 'done': false, 'km': 17000},
    });
    final book = MaintenanceBook.fromJson(data);
    final check = DepartureCheck(
      book,
      d.copyWith(currentJourney: d.journeySteps.first.journey),
    );
    expect(check.partial, false);
    expect(check.distance, 602500);
    expect(
      check.before.map((e) => e.kind),
      unorderedEquals([ServiceKind.insurance, ServiceKind.chain]),
    );
    expect(
      check.during.map((e) => e.kind),
      unorderedEquals([ServiceKind.inspection, ServiceKind.oil]),
    );
    expect(book.history.map((e) => e.id), [2, 1]);
    final missing = d.journeySteps.first;
    final part = DepartureCheck(
      book,
      d.copyWith(
        journeySteps: [
          EventJourneyStep(
            id: missing.id,
            journeyId: missing.journeyId,
            name: missing.name,
            position: 0,
            isCurrent: true,
            journey: missing.journey.copyWith(totalDistance: null),
          ),
          d.journeySteps.last,
        ],
      ),
    );
    expect(part.partial, true);
    expect(part.distance, 193500);
    expect(part.during.single.kind, ServiceKind.inspection);
    expect(
      DepartureCheck(
        book,
        d.copyWith(journeySteps: [], event: d.event.copyWith(distance: 21000)),
      ).distance,
      21000,
    );
  });

  testWidgets(
    'an unavailable logbook can be retried and an empty log offers both actions',
    (t) async {
      final source = _Source()..offline = true;
      source.data['rows'] = [];
      final key = await _mount(t, MaintenancePage(source: source, bike: 7));
      expect(find.text('Carnet indisponible'), findsOneWidget);
      source.offline = false;
      await t.tap(find.text('Réessayer'));
      await t.pumpAndSettle();
      expect(find.text('Carnet indisponible'), findsNothing);
      expect(find.text('Aucune échéance prévue'), findsOneWidget);
      expect(find.text('Planifier'), findsOneWidget);
      await capture(t, key, 'maintenance-vide');
      await t.scrollUntilVisible(
        find.text('Ajouter'),
        185,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Ajouter'));
      await t.pumpAndSettle();
      expect(find.text('Joindre une facture'), findsOneWidget);
    },
  );

  testWidgets(
    'Departure groups what is due before leaving and during a multi-day ride',
    (tester) async {
      final data = _data(DateTime(2027, 6, 13));
      var opened = false;
      final key = await _mount(
        tester,
        Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: MaintenanceAlert(
                book: MaintenanceBook.fromJson(data),
                details: trip.details(),
                onTap: () => opened = true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Avant le départ'), findsOneWidget);
      expect(find.text('Pendant le voyage'), findsOneWidget);
      expect(find.textContaining('Pneus'), findsNothing);
      expect(find.textContaining('25 juil.'), findsNothing);
      expect(find.textContaining(kilometers(19000000)), findsOneWidget);
      await capture(tester, key, 'maintenance-trip');
      await tester.tap(find.text('Ouvrir mon carnet'));
      expect(opened, true);
    },
  );

  testWidgets(
    'PDF sans chemin local, rejet au-delà de 4 Mo puis import en plusieurs morceaux',
    (tester) async {
      final original = FilePickerPlatform.instance;
      final picker = _Picker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = original);
      final source = _Source();
      await _mount(tester, MaintenancePage(source: source, bike: 7));
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Joindre une facture'));
      await tester.pumpAndSettle();
      expect(find.text('PDF limité à 4 Mo.'), findsOneWidget);
      picker.payload = utf8.encode('%PDF-1.6\nTest\n%%EOF');
      await tester.tap(find.text('Joindre une facture'));
      await tester.pumpAndSettle();
      expect(find.text('Remplacer le PDF'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(base64Decode(source.last!['invoice']), picker.payload);
    },
  );

  testWidgets(
    'Une nouvelle facture reste jointe après une panne et peut être renvoyée sans la rouvrir',
    (t) async {
      final original = FilePickerPlatform.instance;
      final picker = _Picker()
        ..payload = utf8.encode('%PDF-1.6\nEntretien\n%%EOF');
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = original);
      final source = _Source();
      await _mount(t, MaintenancePage(source: source, bike: 7));
      Future<void> tap(Finder item) async {
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap(find.text('Ajouter'));
      await tap(find.text('Joindre une facture'));
      expect(find.text('Remplacer le PDF'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Continuer la saisie'), findsOneWidget);
      source.offline = true;
      await tap(find.text('Enregistrer').hitTestable());
      expect(find.textContaining('Connexion interrompue'), findsOneWidget);
      final failed = source.last;
      expect(base64Decode(failed!['invoice']), picker.payload);
      expect(find.text('Remplacer le PDF'), findsOneWidget);
      await tap(find.byType(BackButton));
      await tap(find.text('Continuer la saisie'));
      picker.payload = Uint8List(0);
      source.offline = false;
      await tap(find.byType(BackButton));
      await tap(find.text('Enregistrer').hitTestable());
      expect(source.last, failed);
      expect(identical(source.last, failed), isFalse);
      expect(find.text('Ajouter'), findsOneWidget);
    },
  );

  testWidgets(
    'Le relevé garde son kilométrage après échec et protège le retour',
    (t) async {
      final source = _Source();
      await _mount(t, MaintenancePage(source: source, bike: 7));
      Future<void> tap(String text) async {
        await t.tap(find.text(text));
        await t.pumpAndSettle();
      }

      await tap('Corriger le compteur');
      await t.enterText(find.byType(TextField), '19670');
      await t.tap(find.byTooltip('Fermer'));
      await t.pumpAndSettle();
      source.offline = true;
      await tap('Enregistrer');
      expect(find.text('19670'), findsOneWidget);
      expect(find.textContaining('Connexion interrompue'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap('Abandonner');
      expect(find.text('Relevé du compteur'), findsNothing);
    },
  );

  testWidgets(
    'Une modification conserve la facture et le retrait doit être confirmé',
    (tester) async {
      final source = _Source();
      await _mount(tester, MaintenancePage(source: source, bike: 7));
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Pneus'));
      expect(find.text('Remplacer le PDF'), findsOneWidget);
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Montant payé',
        ),
        '315,90',
      );
      await tap(find.text('Enregistrer'));
      expect(source.last?['id'], 2);
      expect(source.last?['entry']['cents'], 31590);
      expect(source.last!.containsKey('invoice'), isFalse);
      await tap(find.byTooltip('Gérer · Pneus'));
      await tap(find.text('Supprimer'));
      await tap(find.text('Annuler'));
      expect(source.last?['action'], 'save');
      await tap(find.byTooltip('Gérer · Pneus'));
      await tap(find.text('Supprimer'));
      await tap(find.text('Supprimer'));
      expect(source.last?['action'], 'delete');
      expect(find.text('Pneus'), findsNothing);
    },
  );

  for (final mode in ['night', 'day', 'narrow']) {
    testWidgets('Carnet, correction et formulaire · $mode', (tester) async {
      final source = _Source();
      final key = await _mount(
        tester,
        MaintenancePage(source: source, bike: 7),
        light: mode == 'day',
        narrow: mode == 'narrow',
      );
      Future<void> tap(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            250,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.text('Corriger le compteur'), findsOneWidget);
      await capture(tester, key, 'maintenance-$mode');
      await tap(find.text('Corriger le compteur'));
      await tester.enterText(find.byType(TextField), '18860');
      await tester.pumpAndSettle();
      await capture(tester, key, 'maintenance-counter-$mode');
      await tap(find.text('Confirmer'));
      expect(source.last?['reading'], 18860);
      await tap(find.text('Planifier'));
      await capture(tester, key, 'maintenance-editor-$mode');
      await tap(find.text('Enregistrer'));
      expect(
        find.text('Indiquez une date ou un kilométrage cible.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).first, '19000');
      await tap(find.text('Enregistrer'));
      expect(source.last?['entry']['km'], 19000);
      expect(source.last?['entry']['done'], false);
      await tap(find.text('Valider').first);
      expect(find.text('Entretien réalisé'), findsOneWidget);
      await capture(tester, key, 'maintenance-done-$mode');
      await tap(find.text('Prochaine échéance'));
      await tester.enterText(
        find.descendant(
          of: find.byType(KilometerInput).last,
          matching: find.byType(TextField),
        ),
        '23000',
      );
      await tap(find.text('Enregistrer'));
      expect(source.last?['entry']['done'], true);
      expect(source.last?['entry']['km'], 18860);
      expect(source.last?['next']['km'], 23000);
      expect(tester.takeException(), isNull);
    });
  }
}
