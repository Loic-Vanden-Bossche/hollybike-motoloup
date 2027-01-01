import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, RequestOptions, Response;
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/event_summary.dart' show formatEventMoney;
import 'package:hollybike/event/trip/travel_documents.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/event/widgets/expenses/add_expense_modal.dart';
import 'package:hollybike/event/widgets/expenses/repayments.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/travel_folder.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const _stamp = 1798363800000;
const _file = <String, dynamic>{
  'id': 9,
  'day': 1,
  'updated': _stamp,
  'size': 6,
  'format': 'text',
  'title': 'Billet de train',
  'kind': 'ticket',
  'mine': true,
  'shared': false,
};
JsonMap _manifest({bool copy = false}) => {
  'manager': true,
  'revision': 5,
  'days': [
    {'id': 1, 'date': '2027-01-02', 'title': 'Du lac au refuge'},
  ],
  'items': [
    {
      ..._file,
      'title': 'TER · Annecy – Chambéry',
      'format': 'pdf',
      'size': 103200,
    },
    {
      ..._file,
      'id': 10,
      'kind': 'address',
      'title': 'Refuge des Prés · Accès tardif',
      'shared': true,
      'size': 127,
    },
  ],
  if (copy)
    'copies': [
      {..._file, 'format': 'pdf', 'size': 103200},
    ],
};

ExpenseStatement _bill({bool incoming = false, bool solo = false}) =>
    ExpenseStatement.fromJson({
      'me': incoming ? 2 : 1,
      'manager': true,
      'paid': incoming ? 6000 : 0,
      'share': incoming ? 0 : 6000,
      'net': incoming ? 6000 : -6000,
      'members': [
        {'id': 1, 'name': 'Camille', 'active': true},
        {'id': 2, 'name': 'Alex', 'active': true},
        {'id': 3, 'name': 'Nora', 'active': true},
        {'id': 4, 'name': 'Chris', 'active': true},
      ],
      'entries': [
        {
          'name': 'Dîner au refuge',
          'paid': incoming ? 6000 : 0,
          'share': incoming ? 0 : 6000,
        },
      ],
      'transfers': [
        {'from': 1, 'to': 2, 'amount': 6000},
      ],
      'benefits': [
        {
          'name': 'Dîner au refuge',
          'date': '2027-01-02',
          'day': 1,
          'id': 8,
          'users': solo ? [1] : [3, 2, 1],
        },
      ],
      'payments': [
        {
          'id': 15,
          'from': 1,
          'to': 2,
          'at': _stamp,
          'amount': 2500,
          'received': null,
        },
      ],
      'suggestions': [
        {'from': 1, 'to': 2, 'amount': 3500},
      ],
    });

class _PreviewFolder extends TravelFolder {
  _PreviewFolder(OfflineLibrary library) : super(library, 1);
  @override
  Future<void> read() async {
    manifest = _manifest(copy: true);
  }

  @override
  Future<void> refresh() async {
    online = true;
  }
}

OfflineLibrary _library(
  String account,
  Directory root,
  Future<JsonMap> Function(String, [Object?]) api,
) =>
    OfflineLibrary(
        api: api,
        directory: () async => root,
        live: () async => false,
        session: (
          deviceId: 'phone',
          email: account,
          host: 'https://demo.invalid',
        ),
      )
      ..root = root
      ..ready = true;

void main() {
  loadVisualFonts();

  test('an interrupted update keeps the old bytes, a revocation forgets them, a closed account cannot read', () async {
    final root = await Directory.systemTemp.createTemp('hollybike-travel');
    addTearDown(() => root.delete(recursive: true));
    var data = _file;
    var fail = false;
    var denied = false;
    Future<JsonMap> api(String path, [Object? payload]) async {
      if (denied) {
        final options = RequestOptions(path: path);
        throw DioException(
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: 403),
        );
      }
      if (payload != null && fail) throw const SocketException('interrupted');
      return {
        ..._manifest(),
        'items': [data],
        if (payload != null) 'content': base64Encode(utf8.encode('Billet')),
      };
    }

    final lib = _library('camille@example.invalid', root, api);
    addTearDown(lib.dispose);
    final folder = TravelFolder(lib, 7);
    await folder.refresh();
    await folder.download(data);
    expect(await folder.open(9), utf8.encode('Billet'));
    data = {...data, 'updated': _stamp + 60100};
    await folder.refresh();
    fail = true;
    await expectLater(folder.download(data), throwsA(isA<SocketException>()));
    final reopened = TravelFolder(lib, 7);
    await reopened.read();
    expect(reopened.stale(data), isTrue);
    expect(await reopened.open(9), utf8.encode('Billet'));
    expect(await TravelFolder.saved(lib), [7]);
    final other = _library(
      'alex@example.invalid',
      await root.createTemp('alex'),
      api,
    );
    addTearDown(other.dispose);
    expect(await TravelFolder.saved(other), isEmpty);
    lib.closed = true;
    await expectLater(reopened.open(9), throwsStateError);
    lib.closed = false;
    denied = true;
    await expectLater(reopened.refresh(), throwsA(isA<DioException>()));
    await expectLater(reopened.open(9), throwsStateError);
    expect(await TravelFolder.saved(lib), isEmpty);
  });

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

  Future<void> show(WidgetTester t, Widget body) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: HollyTheme.dark,
        builder: (_, child) => RepaintBoundary(key: key, child: child),
        home: body,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final node = find.text(text).last;
    await t.ensureVisible(node);
    await t.pumpAndSettle();
    await t.tap(node);
    await t.pumpAndSettle();
  }

  testWidgets(
    'personal tickets and shared addresses have separate sections and a private default',
    (t) async {
      final lib = _library(
        'camille@example.invalid',
        Directory.current,
        (path, [body]) async => {},
      );
      addTearDown(lib.dispose);
      final folder = _PreviewFolder(lib);
      await show(t, TravelDocuments(folder: folder, date: '2027-01-02'));
      expect(find.text('Pour moi'), findsOneWidget);
      expect(find.text('Pour le groupe'), findsOneWidget);
      await capture(t, key, 'voyage-documents');
      await tap(t, 'Ajouter un document');
      expect(find.text('Pour moi uniquement'), findsOneWidget);
      await capture(t, key, 'voyage-piece');
      t.view.physicalSize = const Size(320, 844);
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      await tap(t, 'Enregistrer');
      expect(find.text('Indiquez un titre.'), findsOneWidget);
      expect(find.text('Ajoutez une note ou un fichier.'), findsOneWidget);
      expect(t.getBottomLeft(find.text('Enregistrer')).dy, lessThan(524));
      await capture(t, key, 'audit-document-clavier');
      t.view.resetViewInsets();
      await t.enterText(find.byType(TextField).first, 'Refuge du lac');
      await tap(t, 'Billet');
      await tap(t, 'Adresse');
      expect(find.text('Indiquez un titre.'), findsNothing);
      expect(find.text('Refuge du lac'), findsOneWidget);
      expect(find.text('Adresse'), findsOneWidget);
      expect(find.text('Pour moi uniquement'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Place de la gare');
      await t.pumpAndSettle();
      expect(find.text('Ajoutez une note ou un fichier.'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a meal proposes confirmed guests and freezes rounded cents only after review',
    (t) async {
      ExpenseDraft? saved;
      await show(
        t,
        AddExpenseModal(
          statement: _bill(),
          save: (s) async {
            saved = s;
          },
        ),
      );
      await t.enterText(find.byType(TextField).at(1), '10,01');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Enregistrer les modifications ?'), findsOneWidget);
      await capture(t, key, 'audit-saisie');
      await tap(t, 'Continuer la saisie');
      expect(find.text('10,01'), findsOneWidget);
      expect(saved, isNull);
      await tap(t, 'Sans prestation');
      final option = find.textContaining('Dîner au refuge').last;
      await t.tap(option);
      await t.pumpAndSettle();
      expect(find.text('Bénéficiaires · 3'), findsOneWidget);
      await capture(t, key, 'voyage-prestation');
      await tap(t, 'Vérifier la répartition');
      expect(saved, isNull);
      await capture(t, key, 'voyage-verifier');
      await tap(t, 'Enregistrer');
      expect(saved!.split.shares, {1: 334, 2: 334, 3: 333});
      expect(saved!.split.toJson()['service'], 8);
    },
  );

  testWidgets(
    'dismissing the service picker leaves the service selected until explicitly cleared',
    (t) async {
      await show(t, AddExpenseModal(statement: _bill(), save: (_) async {}));
      await tap(t, 'Sans prestation');
      await t.tap(find.textContaining('Dîner au refuge').last);
      await t.pumpAndSettle();
      await tap(t, 'Prestation');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Sans prestation'), findsNothing);
      expect(find.textContaining('3 inscrits'), findsOneWidget);
      await tap(t, 'Prestation');
      await tap(t, 'Sans prestation');
      expect(find.text('Sans prestation'), findsOneWidget);
      expect(find.text('Bénéficiaires · 3'), findsOneWidget);
    },
  );

  testWidgets(
    'changing the payer preserves the only guest confirmed for a meal',
    (t) async {
      ExpenseDraft? saved;
      await show(
        t,
        AddExpenseModal(
          statement: _bill(solo: true),
          save: (s) async {
            saved = s;
          },
        ),
      );
      await t.enterText(find.byType(TextField).at(1), '12');
      await tap(t, 'Sans prestation');
      await t.tap(find.textContaining('Dîner au refuge').last);
      await t.pumpAndSettle();
      final payer = find.text('Payé par');
      await t.ensureVisible(payer);
      await t.pumpAndSettle();
      await t.tap(payer);
      await t.pumpAndSettle();
      await t.tap(find.text('Alex').hitTestable().last);
      await t.pumpAndSettle();
      await tap(t, 'Vérifier la répartition');
      await tap(t, 'Enregistrer');
      expect(saved!.split.payer, 2);
      expect(saved!.split.shares, {1: 1200});
    },
  );

  testWidgets(
    'sent 25 euros once, 35 remain sendable until the receiver confirms',
    (t) async {
      final bill = _bill();
      expect(bill.net, -6000);
      expect(bill.myTransfers.single.amount, 3500);
      await show(
        t,
        EventWorkspace(
          title: 'Mes remboursements',
          body: Repayments(data: bill, send: submit),
        ),
      );
      await capture(t, key, 'voyage-reglements');
      await tap(t, 'Déclarer un envoi');
      await t.enterText(find.byType(TextField), '40');
      await t.pump();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirmer l’envoi'),
            )
            .onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), '15,45');
      await t.pumpAndSettle();
      expect(find.text('Reste à envoyer'), findsOneWidget);
      expect(find.text(formatEventMoney(1955)), findsOneWidget);
      await capture(t, key, 'voyage-envoi');
      await tap(t, 'Confirmer l’envoi');
      expect(sent.single['amount'], 1545);
      expect(sent.single['to'], 2);
    },
  );

  testWidgets('only the recipient can validate the received transfer', (
    t,
  ) async {
    await show(
      t,
      EventWorkspace(
        title: 'Mes remboursements',
        body: Repayments(data: _bill(incoming: true), send: submit),
      ),
    );
    expect(find.text('Déclarer un envoi'), findsNothing);
    await capture(t, key, 'voyage-reception');
    await tap(t, 'Confirmer la réception');
    await tap(t, 'J’ai reçu le règlement');
    expect(sent.single, {'action': 'receive', 'id': 15});
  });
}
