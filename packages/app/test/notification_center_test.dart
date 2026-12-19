import 'dart:async';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/notification/background/notif_facade.dart';
import 'package:hollybike/notification/bloc/notification_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/inbox.dart';
import 'package:hollybike/notification/inbox_screen.dart';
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
  bool offline = false;
  final now = DateTime.now();
  late final api = InboxApi(dio, owner);

  InboxJson notice(int id, String category, String title, String body) => {
    'id': id,
    'seen': seen.contains(id),
    'created': now
        .subtract(Duration(minutes: (4 - id) * 33, days: id <= 2 ? 1 : 0))
        .millisecondsSinceEpoch,
    'notice': {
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
          final items = [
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
                'unread': 4 - seen.length,
                'through': 4,
                'settings': <String, dynamic>{},
                'push': true,
              },
            ),
          );
        },
      ),
    );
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
  Future<void> disconnect() async {
    calls.add('stop');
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
    expect(registration.calls, ['one', 'stop', 'two', 'stop']);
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
            home: InboxScreen(
              api: demo.api,
              onEvent: (id) => demo.selected = id,
              onPermissionGranted: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(demo.actions, isEmpty);
      expect(find.text('À lire · 3'), findsOneWidget);
      await capture(t, key, 'inbox-$mode');
      await t.tap(find.byTooltip('Réglages des alertes'));
      await t.pumpAndSettle();
      await capture(t, key, 'settings-$mode');
      expect(t.takeException(), isNull);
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
      await t.tap(find.text('À lire · 3'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Marquer comme lu').first);
      await t.pumpAndSettle();
      expect(find.text('À lire · 2'), findsOneWidget);
      await t.tap(find.text('Le tour du lac du Bourget'));
      await t.pumpAndSettle();
      expect(demo.selected, 3);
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
}
