import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/notification/background/notif_facade.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/inbox.dart';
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
  final seen = {1};
  int? selected;
  NoticeTarget? destination;
  List<InboxJson>? entries;
  bool offline = false;
  bool weatherAlerts = false;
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
        onRequest: (req, handler) {
          expect(req.extra[AuthInterceptor.sessionKey], owner);
          expect(req.path, '/notifications/inbox');
          if (offline) return handler.reject(DioException(requestOptions: req));
          if (req.method == 'POST') {
            final body = req.data as InboxJson;
            actions.add(body);
            switch (body['action']) {
              case 'all':
                seen.addAll([1, 2, 3, 4]);
              case 'read':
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
                'settings': <String, dynamic>{},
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
    onEvent: (id, target) {
      selected = id;
      destination = target;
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

void main() {
  loadVisualFonts();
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
      expect(find.textContaining('fortes rafales'), findsOneWidget);
      expect(find.text('Carte'), findsOneWidget);
      await capture(t, key, 'radar-alertes');
      await t.tap(find.text('Radar'));
      await t.pumpAndSettle();
      expect(demo.selected, 3);
      expect(demo.destination, NoticeTarget.radar);
      await t.tap(find.text('Prévisions'));
      await t.pumpAndSettle();
      expect(demo.destination, NoticeTarget.weather);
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
          onEvent: (_, _) {},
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
