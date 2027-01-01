import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/notification/background/notif_facade.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/inbox.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:hollybike/notification/inbox_screen.dart';
import 'package:hollybike/notification/notice_card.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

const owner = (
  host: 'https://test.invalid',
  deviceId: 'demo',
  email: 'demo@example.invalid',
);

class _Fixture {
  final dio = Dio();
  final actions = <InboxJson>[];
  final settings = <String, dynamic>{};
  final seen = {1};
  int? selected;
  NoticeTarget? destination;
  List<InboxJson>? entries;
  bool offline = false;
  int? next;
  final reads = <(int?, bool)>[];
  Completer<void>? holdRead;
  bool weatherAlerts = false;
  bool successfulOpen = true;
  List<InboxJson>? offers;
  final now = DateTime.now();
  late final api = InboxApi(dio, owner);

  InboxJson notice(int id, String category, String title, String body) => {
    'id': id,
    'seen': seen.contains(id),
    'created': now
        .subtract(Duration(minutes: (4 - id) * 33, days: id <= 2 ? 1 : 0))
        .millisecondsSinceEpoch,
    'notice': <String, dynamic>{
      'title': title,
      'category': category,
      'body': body,
      'event': id,
      if (id == 4)
        'due': now.add(const Duration(minutes: 28)).millisecondsSinceEpoch,
      if (id == 3)
        'departure': now
            .add(const Duration(minutes: 38))
            .millisecondsSinceEpoch,
    },
  };

  _Fixture() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) async {
          // A receipt can trigger this interceptor during a tester pump.
          expectSync(req.extra[AuthInterceptor.sessionKey], owner);
          expectSync(req.path, '/notifications/inbox');
          if (req.method == 'GET') {
            reads.add((
              req.queryParameters['before'] as int?,
              req.queryParameters['unread'] == true,
            ));
          }
          if (offline) return handler.reject(DioException(requestOptions: req));
          if (req.method == 'POST') {
            final body = req.data as InboxJson;
            actions.add(body);
            switch (body['action']) {
              case 'all':
                seen.addAll([1, 2, 3, 4]);
              case 'read':
                if (holdRead != null) await holdRead!.future;
                seen.add(body['id']);
              case 'unread':
                seen.remove(body['id']);
            }
            handler.resolve(
              Response<InboxJson>(
                requestOptions: req,
                data: {'event': body['id']},
              ),
            );
            return;
          }
          final items =
              entries ??
              [
                notice(
                  4,
                  'registration',
                  'Les balcons du Vercors',
                  'Une place s’est libérée. Confirmez votre inscription.',
                ),
                notice(
                  3,
                  'hour',
                  'Le tour du lac du Bourget',
                  'Départ dans 1 h. Retrouvez le point de rendez-vous.',
                ),
                notice(
                  2,
                  'club',
                  'De Chambéry aux lacets de Montvernier par le col de la Madeleine',
                  'Camille propose une nouvelle sortie.',
                ),
                notice(
                  1,
                  'recap',
                  'La traversée des Bauges',
                  'Retrouvez le bilan et partagez vos photos de la balade.',
                ),
              ];
          handler.resolve(
            Response<InboxJson>(
              requestOptions: req,
              data: {
                'items': items
                    .where(
                      (i) =>
                          req.queryParameters['unread'] != true ||
                          !seen.contains(i['id']),
                    )
                    .toList(),
                'unread': items
                    .where((item) => !seen.contains(item['id']))
                    .length,
                'through': 4,
                'next': ?next,
                'settings': settings,
                'offers': ?offers,
                'push': true,
                if (weatherAlerts) 'weatherAlerts': true,
              },
            ),
          );
        },
      ),
    );
  }

  InboxScreen screen() => InboxScreen(
    api: api,
    onEvent: (id, target, opened) {
      selected = id;
      destination = target;
      if (successfulOpen) opened();
    },
    onPermissionGranted: () {},
  );
}

class _InboxProbe extends Fake implements InboxApi {
  int reads = 0;

  @override
  Future<InboxPage> page({
    int? before,
    bool unread = false,
    bool summary = false,
  }) async {
    reads++;
    return InboxPage.fromJson({
      'items': [],
      'unread': 0,
      'through': 0,
      'settings': <String, dynamic>{},
      'push': false,
    });
  }
}

class _SlowRegistration extends Fake implements RealtimeNotificationsFacade {
  final calls = <String>[];
  final first = Completer<void>();
  final second = Completer<void>();

  @override
  Future<bool> connectNotifications(AuthSession session) async {
    calls.add(session.deviceId);
    if (session.deviceId == 'one') {
      await first.future;
    } else {
      second.complete();
    }
    return true;
  }

  @override
  Future<void> disconnect({bool signOut = true}) async {
    calls.add(signOut ? 'stop' : 'close');
  }
}

class _PermissionRegistration extends Fake
    implements RealtimeNotificationsFacade {
  bool granted = false;
  int checks = 0;
  @override
  Future<bool> connectNotifications(AuthSession session) async => granted;
  @override
  Future<bool> reconcilePermission({bool initial = false}) async {
    checks++;
    return granted;
  }

  @override
  Future<void> disconnect({bool signOut = true}) async {}
}

void main() {
  loadVisualFonts();

  test('La permission accordée en guidage réactive les alertes, puis un retrait les arrête', () async {
    final registration = _PermissionRegistration();
    final bloc = NotificationBloc(notifications: registration);
    addTearDown(bloc.close);
    final first = bloc.stream.first;
    bloc.add(
      StartNotificationService(
        AuthSession(
          token: 'test',
          refreshToken: '',
          host: owner.host,
          email: owner.email,
          deviceId: owner.deviceId,
        ),
      ),
    );
    expect(await first, isA<NotificationServiceStopped>());
    registration.granted = true;
    final started = bloc.stream.first;
    NotificationAccess.check();
    expect(await started, isA<NotificationServiceRunning>());
    registration.granted = false;
    final stopped = bloc.stream.first;
    NotificationAccess.check();
    expect(await stopped, isA<NotificationServiceStopped>());
    expect(registration.checks, 2);
  });

  test('La confirmation d’ouverture appartient à la session et ne part qu’une fois', () {
    var count = 0;
    final opening = NoticeOpen(owner, () => count++);
    opening.acknowledge(null);
    expect(count, 0);
    opening.acknowledge(owner);
    opening.acknowledge(owner);
    expect(count, 1);
  });

  testWidgets('Une fiche indisponible ne retire pas l’offre du filtre À lire', (
    t,
  ) async {
    final demo = _Fixture()..successfulOpen = false;
    await t.pumpWidget(
      MaterialApp(theme: HollyTheme.light, home: demo.screen()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('À lire · 3'));
    await t.pumpAndSettle();
    await t.tap(find.text('Voir la place'));
    await t.pumpAndSettle();
    expect(demo.actions, isEmpty);
    expect(find.text('À lire · 3'), findsOneWidget);
    expect(find.text('Voir la place'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Une offre lue reste visible dans À lire jusqu’à la réponse', (
    t,
  ) async {
    final demo = _Fixture();
    demo.offers = [
      {
        'event': 4,
        'title': 'Les balcons du Vercors',
        'due': demo.now.add(const Duration(minutes: 28)).millisecondsSinceEpoch,
      },
    ];
    await t.pumpWidget(
      MaterialApp(theme: HollyTheme.light, home: demo.screen()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('À lire · 3'));
    await t.pumpAndSettle();
    expect(find.text('Réponse attendue'), findsOneWidget);
    await t.tap(find.text('Voir la place'));
    await t.pumpAndSettle();
    expect(find.text('À lire · 2'), findsOneWidget);
    expect(find.text('Réponse attendue'), findsOneWidget);
    expect(find.text('Les balcons du Vercors'), findsOneWidget);
    demo.offers = [];
    InboxApi.changed.value++;
    await t.pumpAndSettle();
    expect(find.text('Réponse attendue'), findsNothing);
    expect(find.text('Les balcons du Vercors'), findsNothing);
    expect(find.text('À lire · 2'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  test('Serialise les changements de compte sans réinscrire lors du renouvellement', () async {
    final registration = _SlowRegistration();
    final bloc = NotificationBloc(notifications: registration);
    StartNotificationService start(String device, String token) =>
        StartNotificationService(
          AuthSession(
            token: token,
            refreshToken: '',
            host: owner.host,
            email: owner.email,
            deviceId: device,
          ),
        );
    bloc.add(start('one', 'first'));
    bloc.add(start('one', 'renewed'));
    bloc.add(StopNotificationService());
    bloc.add(start('two', 'next'));
    await Future<void>.delayed(Duration.zero);
    expect(registration.calls, ['one']);
    registration.first.complete();
    await registration.second.future.timeout(const Duration(seconds: 2));
    await bloc.close();
    expect(registration.calls, ['one', 'stop', 'two', 'close']);
  });
  testWidgets('Le suivi local reste accessible hors connexion', (t) async {
    const channel = MethodChannel('com.hollybike/ride_settings');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw MissingPluginException(),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final demo = _Fixture()..offline = true;
    await t.pumpWidget(
      MaterialApp(theme: HollyTheme.dark, home: demo.screen()),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Réglages des alertes'));
    await t.pumpAndSettle();
    expect(find.text('Enregistrer'), findsNothing);
    await t.tap(find.text('Suivi en direct'));
    await t.pumpAndSettle();
    expect(find.textContaining('Réglages indisponibles'), findsOneWidget);
    expect(demo.actions, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Mes alertes conserve les réglages, vérifie les changements réels et revient à la boîte',
    (t) async {
      final demo = _Fixture();
      await t.pumpWidget(
        MaterialApp(theme: HollyTheme.dark, home: demo.screen()),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await t.tap(item);
        await t.pumpAndSettle();
      }

      final settings = find.byTooltip('Réglages des alertes');
      final toggle = find.text('Alertes sur le téléphone');
      await tap(settings);
      await tap(toggle);
      await tap(toggle);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(settings, findsOneWidget);
      await tap(settings);
      await tap(toggle);
      await tap(find.byType(BackButton));
      await tap(find.text('Continuer la saisie'));
      expect(find.text('Mes sorties'), findsNothing);
      demo.offline = true;
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(find.text('Enregistrer').last);
      expect(find.textContaining('Réglages non enregistrés'), findsOneWidget);
      expect(demo.actions, isEmpty);
      demo.offline = false;
      await tap(find.byType(BackButton));
      await tap(find.text('Enregistrer').last);
      expect(demo.actions.single['settings']['enabled'], isFalse);
      expect(settings, findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a quiet-hours change can be reviewed and cancelled without saving',
    (t) async {
      final demo = _Fixture();
      final key = GlobalKey();
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.club(Brightness.dark, {
              'accent': '#68d6fa',
              'action': '#f9b164',
            }),
            home: demo.screen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      expect(find.text('Enregistrer'), findsNothing);
      final quiet = find.text('Horaires silencieux');
      await Scrollable.ensureVisible(t.element(quiet), alignment: .36);
      await t.pumpAndSettle();
      await t.tap(quiet);
      await t.pumpAndSettle();
      expect(find.text('De 22:00').hitTestable(), findsOneWidget);
      expect(find.text('À 08:00').hitTestable(), findsOneWidget);
      expect(find.textContaining('Fin le lendemain'), findsOneWidget);
      await capture(t, key, 'alertes-silence');
      await t.tap(quiet);
      await t.pumpAndSettle();
      expect(find.text('Enregistrer'), findsNothing);
      expect(demo.actions, isEmpty);
      await t.tap(find.text('Masquer le contenu'));
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(
        t.element(find.text('Mes sorties')),
        alignment: .35,
      );
      await t.pumpAndSettle();
      await capture(t, key, 'club-15-a02');
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'matching quiet hours return to the invalid period on a narrow phone',
    (t) async {
      final demo = _Fixture()..settings.addAll({'from': 480, 'until': 480});
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: demo.screen(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      final quiet = find.text('Horaires silencieux');
      await t.ensureVisible(quiet);
      await t.pumpAndSettle();
      await t.tap(quiet);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Mes sorties'));
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(find.text('Choisissez deux horaires différents.'), findsOneWidget);
      expect(find.text('De 08:00').hitTestable(), findsOneWidget);
      expect(find.text('À 08:00').hitTestable(), findsOneWidget);
      expect(demo.actions, isEmpty);
      final enabled = find.text('Alertes sur le téléphone');
      await Scrollable.ensureVisible(t.element(enabled), alignment: .35);
      await t.pumpAndSettle();
      await t.tap(enabled);
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(demo.actions.single['settings']['enabled'], false);
      expect(demo.actions.single['settings']['quiet'], false);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  for (final mode in ['dark', 'light', 'compact']) {
    testWidgets('Inbox, reading, filters and settings · $mode', (t) async {
      final demo = _Fixture();
      final key = GlobalKey();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = mode == 'compact'
          ? const Size(320, 640)
          : const Size(400, 884);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: mode == 'light' ? HollyTheme.light : HollyTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(mode == 'compact' ? 1.7 : 1),
              ),
              child: child!,
            ),
            home: demo.screen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(demo.actions, isEmpty);
      expect(find.text('À lire · 3'), findsOneWidget);
      expect(find.text('Temps restant'), findsOneWidget);
      expect(find.text('Les balcons du Vercors'), findsOneWidget);
      await capture(t, key, 'inbox-$mode');
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      await capture(t, key, 'settings-$mode');
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(
        find.text('Masquer le contenu').hitTestable(),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Masquer le contenu'));
      await t.pumpAndSettle();
      expect(find.text('Les balcons du Vercors'), findsNothing);
      expect(find.text('Vous avez une nouvelle notification.'), findsOneWidget);
      await capture(t, key, 'discreet-$mode');
      await t.scrollUntilVisible(
        find.text('Horaires silencieux').hitTestable(),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Horaires silencieux'));
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(demo.actions.single['settings']['quiet'], true);
      expect(demo.actions.single['settings']['discreet'], true);
      await t.tap(find.text('À lire · 3'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Marquer comme lu').first);
      await t.pumpAndSettle();
      expect(find.text('À lire · 2'), findsOneWidget);
      expect(find.text('Départ dans'), findsOneWidget);
      await capture(t, key, 'depart-$mode');
      await t.tap(find.text('Le tour du lac du Bourget'));
      await t.pumpAndSettle();
      expect(demo.selected, 3);
      expect(demo.destination, NoticeTarget.info);
      await t.tap(find.byTooltip('Tout marquer comme lu'));
      await t.pumpAndSettle();
      expect(demo.actions.last, {'action': 'all', 'through': 4});
      expect(find.text('Tout est lu'), findsOneWidget);
      await t.tap(find.text('Toutes'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Marquer comme non lu').first);
      await t.pumpAndSettle();
      expect(find.text('À lire · 1'), findsOneWidget);
      demo.offline = true;
      await t.tap(find.text('À lire · 1'));
      await t.pumpAndSettle();
      expect(find.text('Notifications indisponibles'), findsOneWidget);
      demo.offline = false;
      await t.tap(find.textContaining('Réessayer'));
      await t.pumpAndSettle();
      expect(find.text('Les balcons du Vercors'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'Le rappel et le risque météo de la même sortie restent accessibles',
    (t) async {
      final demo = _Fixture()..weatherAlerts = true;
      final bulletin = demo.notice(
        3,
        'weather',
        'Le tour du lac',
        'Départ · fortes rafales. Prévisions Open-Meteo.',
      );
      final hour = demo.notice(5, 'hour', 'Le tour du lac', 'Départ dans 1 h.');
      hour['notice']['event'] = 3;
      hour['notice']['departure'] = bulletin['notice']['departure'];
      demo.entries = [hour, bulletin];
      final key = GlobalKey();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: HollyTheme.dark,
            home: demo.screen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      final card = t.widget<NoticeCard>(find.byType(NoticeCard));
      expect(card.featured, isTrue);
      expect(card.item.category, 'weather');
      expect(card.reminder?.id, 5);
      expect(find.text('Le tour du lac'), findsOneWidget);
      expect(
        t.getTopLeft(find.textContaining('fortes rafales')).dy,
        lessThan(t.getTopLeft(find.textContaining('Rappel de départ')).dy),
      );
      expect(find.text('Carte'), findsOneWidget);
      await capture(t, key, 'radar-alertes');
      await t.tap(find.text('Radar'));
      await t.pumpAndSettle();
      expect(demo.selected, 3);
      expect(demo.destination, NoticeTarget.radar);
      await t.tap(find.text('Prévisions'));
      await t.pumpAndSettle();
      expect(demo.destination, NoticeTarget.weather);
      expect(demo.actions, [
        {'action': 'read', 'id': 3},
      ]);
      await t.tap(find.text('Carte'));
      await t.pumpAndSettle();
      expect(demo.destination, NoticeTarget.map);
      expect(demo.actions.last, {'action': 'read', 'id': 5});
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Météo de mes sorties').hitTestable(),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Météo de mes sorties'));
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(demo.actions.last['settings']['muted'], ['weather']);
      await t.pumpWidget(const SizedBox());
    },
  );

  test('Une offre à échéance égale reste prioritaire et indépendante', () {
    final demo = _Fixture();
    final deadline = demo.now.add(const Duration(minutes: 28));
    InboxEntry entry(int id, String category, DateTime departure) {
      final json = demo.notice(id, category, 'Même sortie', 'Détails');
      json['notice']['event'] = 7;
      json['notice']['departure'] = departure.millisecondsSinceEpoch;
      return InboxEntry.fromJson(json);
    }

    final entries = [
      entry(8, 'hour', deadline),
      entry(7, 'weather', deadline.add(const Duration(days: 1))),
      entry(6, 'weather', deadline),
      entry(5, 'day', deadline),
      entry(4, 'registration', deadline),
    ];
    final notices = rideNotices(entries, demo.now);
    expect(notices.first.featured, isTrue);
    expect(notices.first.item.id, 4);
    expect(notices.first.superseded, isFalse);
    expect(notices[1].item.id, 6);
    expect(notices[1].reminder?.id, 8);
    expect(notices[2].item.id, 7);
    expect(notices[2].reminder, isNull);
    expect(notices.last.item.id, 5);
    expect(notices.last.superseded, isTrue);
    expect(rideNotices(entries, deadline).first.item.id, 7);
    final cancelled = rideNotices([
      entry(9, 'changes', deadline),
      ...entries,
    ], demo.now);
    expect(cancelled.where((item) => item.featured), isEmpty);
    expect(cancelled.skip(1).every((item) => item.superseded), isTrue);
  });

  for (final compact in [false, true]) {
    testWidgets(
      'Un échec de page garde le filtre et reprend au même endroit · compact $compact',
      (t) async {
        final demo = _Fixture()..next = 7;
        const rides = [
          'Les balcons de Chartreuse',
          'Le tour du lac',
          'Les virages du Bugey',
          'La route des cols',
          'Le plateau des Glières',
          'Boucle des étangs',
          'Sur les rives du Rhône',
          'La boucle des Bauges',
          'Au fil du canal',
          'Le col des Prés',
        ];
        demo.entries = [
          for (var id = 16; id >= 7; id--)
            {
              ...demo.notice(
                id,
                'club',
                rides[16 - id],
                id.isOdd
                    ? 'Camille propose une sortie.'
                    : 'Alex propose une sortie.',
              ),
              'created': demo.now
                  .subtract(Duration(minutes: 16 - id))
                  .millisecondsSinceEpoch,
            },
        ];
        final key = GlobalKey();
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = compact
            ? const Size(320, 640)
            : const Size(390, 844);
        addTearDown(t.view.reset);
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: compact ? HollyTheme.light : HollyTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(compact ? 1.7 : 1)),
                child: child!,
              ),
              home: demo.screen(),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('À lire · 10'));
        await t.pumpAndSettle();
        final list = find.byType(Scrollable).first;
        final previous = find.text('Voir les précédentes');
        await t.scrollUntilVisible(
          previous.hitTestable(),
          230,
          scrollable: list,
          maxScrolls: 50,
        );
        await t.pumpAndSettle();
        double offset() => t.state<ScrollableState>(list).position.pixels;
        final before = offset();
        demo.offline = true;
        await t.tap(previous);
        await t.pumpAndSettle();
        expect(demo.reads.last, (7, true));
        expect(offset(), closeTo(before, 1));
        expect(find.text('Actualisation impossible · Réessayer'), findsNothing);
        final retry = find.text('Réessayer');
        await t.ensureVisible(retry);
        await t.pumpAndSettle();
        await capture(
          t,
          key,
          compact ? 'notifications-suite-etroit' : 'notifications-suite',
        );
        expect(
          find.text('Notifications précédentes indisponibles'),
          findsOneWidget,
        );
        demo.offline = false;
        demo.entries = [
          demo.notice(6, 'club', 'Crêtes du Vercors', 'Nouvelle sortie'),
        ];
        demo.next = null;
        await t.tap(retry);
        await t.pumpAndSettle();
        expect(
          demo.reads.where((request) => request == (7, true)),
          hasLength(2),
        );
        expect(offset(), greaterThanOrEqualTo(before - 1));
        expect(find.text(rides.last), findsOneWidget);
        expect(find.text('Crêtes du Vercors'), findsOneWidget);
        expect(retry, findsNothing);
        await t.tap(find.text('Toutes'));
        await t.pumpAndSettle();
        expect(demo.reads.last, (null, false));
        expect(find.text(rides.last), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'Ouvrir avant la réponse et revenir au même endroit dans À lire',
    (t) async {
      final demo = _Fixture()..holdRead = Completer<void>();
      demo.entries = [
        for (var id = 26; id >= 7; id--)
          {
            ...demo.notice(id, 'club', 'Sortie $id', 'Nouvelle sortie'),
            'created': demo.now
                .subtract(Duration(minutes: 26 - id))
                .millisecondsSinceEpoch,
          },
      ];
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          navigatorKey: nav,
          home: InboxScreen(
            api: demo.api,
            onPermissionGranted: () {},
            onEvent: (id, target, opened) {
              nav.currentState!.push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      Scaffold(appBar: AppBar(title: Text('Fiche $id'))),
                ),
              );
              opened();
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('À lire · 20'));
      await t.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      await t.scrollUntilVisible(
        find.text('Sortie 19').hitTestable(),
        160,
        scrollable: list,
      );
      await t.pumpAndSettle();
      double offset() => t.state<ScrollableState>(list).position.pixels;
      final before = offset();
      expect(before, greaterThan(60));
      await t.tap(find.text('Sortie 19'));
      await t.pumpAndSettle();
      expect(find.text('Fiche 19'), findsOneWidget);
      expect(demo.seen, isNot(contains(19)));
      expect(demo.actions, [
        {'action': 'read', 'id': 19},
      ]);
      demo.holdRead!.complete();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('À lire · 19'), findsOneWidget);
      expect(find.text('Sortie 19'), findsNothing);
      expect(find.text('Actualiser les notifications'), findsNothing);
      expect(offset(), before);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Un échec de lecture ne bloque pas la sortie et ne la marque pas lue',
    (t) async {
      final demo = _Fixture();
      await t.pumpWidget(
        MaterialApp(theme: HollyTheme.light, home: demo.screen()),
      );
      await t.pumpAndSettle();
      demo.offline = true;
      await t.tap(find.text('Voir la place'));
      await t.pumpAndSettle();
      expect(demo.selected, 4);
      expect(demo.destination, NoticeTarget.registration);
      expect(find.text('À lire · 3'), findsOneWidget);
      expect(find.textContaining('Lecture non synchronisée'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('La priorité revient à la prochaine échéance encore utile', (
    t,
  ) async {
    final demo = _Fixture();
    final expired = demo.notice(
      4,
      'registration',
      'Offre expirée',
      'À confirmer',
    );
    final old = demo.notice(3, 'hour', 'Ancien départ', 'Bientôt');
    final update = demo.notice(
      5,
      'changes',
      'Départ modifié',
      'Autre rendez-vous',
    );
    final pending = demo.notice(6, 'day', 'Sortie du club', 'Demain');
    final orphan = demo.notice(
      7,
      'registration',
      'Sortie supprimée',
      'Indisponible',
    );
    expired['notice']['due'] = demo.now
        .subtract(const Duration(seconds: 1))
        .millisecondsSinceEpoch;
    orphan['notice']['due'] = demo.now
        .add(const Duration(minutes: 5))
        .millisecondsSinceEpoch;
    orphan['notice']['event'] = null;
    update['notice']['event'] = 3;
    pending['notice']['departure'] = demo.now
        .add(const Duration(hours: 8))
        .millisecondsSinceEpoch;
    demo.entries = [orphan, update, expired, old, pending];
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 1800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(theme: HollyTheme.light, home: demo.screen()),
    );
    await t.pumpAndSettle();
    final cards = t.widgetList<NoticeCard>(find.byType(NoticeCard));
    expect(cards.first.item.id, 6);
    expect(cards.where((card) => card.featured), hasLength(1));
    expect(cards.map((card) => card.item.id).toSet().length, 5);
    expect(find.text('Le délai de confirmation est passé.'), findsOneWidget);
    expect(
      find.text('Une notification plus récente concerne cette sortie.'),
      findsOneWidget,
    );
    expect(find.text('Voir la place'), findsNothing);
    await t.tap(find.text('Carte'));
    await t.pumpAndSettle();
    expect(demo.selected, 6);
    expect(demo.destination, NoticeTarget.map);
    expect(demo.actions.single, {'action': 'read', 'id': 6});
    expect(find.text('Départ dans'), findsNothing);
    await t.tap(find.text('Groupe'));
    await t.pumpAndSettle();
    expect(demo.destination, NoticeTarget.group);
    expect(demo.actions, hasLength(1));
    await t.tap(find.text('Le délai de confirmation est passé.'));
    await t.pumpAndSettle();
    expect(demo.destination, NoticeTarget.registration);
    expect(demo.selected, 4);
    await t.tap(find.text('Mon inscription'));
    await t.pumpAndSettle();
    expect(demo.destination, NoticeTarget.registration);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Le bilan ouvre le groupe ou les souvenirs de la bonne sortie', (
    t,
  ) async {
    final demo = _Fixture();
    demo.entries = [
      demo.notice(2, 'recap', 'La route des cols', 'La sortie est terminée.'),
    ];
    await t.pumpWidget(
      MaterialApp(theme: HollyTheme.dark, home: demo.screen()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Bilan'));
    await t.pumpAndSettle();
    expect(demo.selected, 2);
    expect(demo.destination, NoticeTarget.group);
    await t.tap(find.text('Souvenirs'));
    await t.pumpAndSettle();
    expect(demo.selected, 2);
    expect(demo.destination, NoticeTarget.photos);
    expect(demo.actions, [
      {'action': 'read', 'id': 2},
    ]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Pas de synchronisation sous une autre page ou en veille', (
    t,
  ) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final demo = _InboxProbe();
    await t.pumpWidget(
      MaterialApp(
        theme: HollyTheme.light,
        home: InboxScreen(
          api: demo,
          onEvent: (_, _, _) {},
          onPermissionGranted: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    final nav = Navigator.of(t.element(find.byType(InboxScreen)));
    unawaited(
      nav.push<void>(MaterialPageRoute(builder: (_) => const Scaffold())),
    );
    await t.pumpAndSettle();
    InboxApi.changed.value++;
    await t.pump(const Duration(minutes: 2));
    expect(demo.reads, 1);
    nav.pop();
    await t.pumpAndSettle();
    expect(demo.reads, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    InboxApi.changed.value++;
    await t.pump(const Duration(minutes: 2));
    expect(demo.reads, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(demo.reads, 3);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Les raccourcis Android ciblent le bon canal sans modifier les alertes',
    (t) async {
      final demo = _Fixture();
      const channel = MethodChannel('com.hollybike/system');
      final calls = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'timeZone') return 'Europe/Paris';
        expect(call.method, 'notificationSettings');
        calls.add(call.arguments);
        return true;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await t.pumpWidget(
        MaterialApp(theme: HollyTheme.light, home: demo.screen()),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Suivi GPS').hitTestable(),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      for (final name in ['Réglages Android', 'Guidage moto', 'Suivi GPS']) {
        await t.tap(find.text(name));
        await t.pumpAndSettle();
      }
      expect(calls, [null, 'ride_guidance', 'tracking_channel']);
      expect(demo.actions, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
}
