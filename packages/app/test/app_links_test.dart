import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/app/app_links.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/guards/auth_guard.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/widgets/signup_link_dialog.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/shared/utils/is_valid_signup_link.dart';

const _site = 'https://hollybike.chbrx.com';
final _signature = '${'a' * 41}-_=';
final _invite =
    '$_site/invite?host=${HollyLink.api}&role=User&association=7&invitation=42&verify=$_signature';

class _Auth extends Fake implements AuthBloc {
  @override
  AuthState state = const AuthDisconnected();
}

class _Persistence extends Fake implements AuthPersistence {
  @override
  bool isDisconnected = true;
}

final _session = AuthSession(
  token: 'test',
  refreshToken: 'test',
  deviceId: 'phone',
  host: HollyLink.api,
  email: 'test@example.invalid',
);

class _Harness {
  final auth = _Auth();
  final store = _Persistence();
  late final guard = AuthGuard(authPersistence: store);
  late final RootStackRouter router = RootStackRouter.build(
    routes: [
      NamedRouteDef(
        name: EventsRoute.name,
        path: '/',
        guards: [guard],
        builder: (_, _) => const Scaffold(body: Text('Accueil')),
      ),
      NamedRouteDef(
        name: LoginRoute.name,
        path: '/login',
        builder: (_, data) => Scaffold(
          body: TextButton(
            onPressed: () {
              store.isDisconnected = false;
              auth.state = AuthConnected(authSession: _session);
              links.sessionChanged(null, _session);
              data.argsAs<LoginRouteArgs>().onAuthSuccess();
            },
            child: const Text('Connexion'),
          ),
        ),
      ),
      NamedRouteDef(
        name: SignupRoute.name,
        path: '/invite',
        builder: (_, data) => Scaffold(
          body: Text('Invitation ${data.queryParams.getString('invitation')}'),
        ),
      ),
      NamedRouteDef(
        name: EventDetailsRoute.name,
        path: '/event-details',
        guards: [guard],
        builder: (_, data) {
          final args = data.argsAs<EventDetailsRouteArgs>();
          return Scaffold(
            body: Text(
              'Sortie ${args.notificationEventId} ${args.landing.name} ${args.initialStepId}',
            ),
          );
        },
      ),
    ],
  );
  late final links = AppLinks(router, auth);
  Object? pending;
  final searches = <String>[];
  List<Map> places = [];
  String? searchError;

  Future<void> start(
    WidgetTester tester,
    Object? initial, {
    bool connected = false,
  }) async {
    if (connected) {
      store.isDisconnected = false;
      auth.state = AuthConnected(authSession: _session);
    }
    pending = initial;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AppLinks.channel, (call) async {
      if (call.method == 'resolveNavigation') {
        searches.add(call.arguments as String);
        if (searchError case final error?) throw PlatformException(code: error);
        return places;
      }
      expect(call.method, 'take');
      final next = pending;
      pending = null;
      return next;
    });
    addTearDown(() {
      links.dispose();
      router.dispose();
      messenger.setMockMethodCallHandler(AppLinks.channel, null);
    });
    links.start();
    await tester.pump();
    await tester.pumpWidget(
      RepositoryProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp.router(
          routerConfig: router.config(navigatorObservers: () => [links]),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> deliver(WidgetTester tester, Object? raw) async {
    pending = raw;
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      AppLinks.channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('available'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  for (final (code, message) in [
    ('address_UNAVAILABLE', 'Recherche d’adresses indisponible'),
    ('address_TIMEOUT', 'La recherche a pris trop de temps'),
    (null, 'Destination introuvable'),
  ]) {
    testWidgets('la recherche Android distingue $code des lieux inconnus', (
      tester,
    ) async {
      final app = _Harness()..searchError = code;
      await app.start(tester, null, connected: true);
      await app.deliver(tester, const {'name': 'Galibier', 'point': null});
      await tester.tap(find.text('Rechercher'));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
    });
  }

  const pass = {
    'name': 'Col du Galibier',
    'point': [6.4, 45.06],
  };

  testWidgets(
    'NAVIGATE attend la connexion puis propose le guidage sans recherche',
    (tester) async {
      final app = _Harness();
      await app.start(tester, pass);
      expect(find.text('Col du Galibier'), findsNothing);
      await tester.tap(find.text('Connexion'));
      await tester.pumpAndSettle();
      expect(find.text('Rejoindre ce lieu'), findsOneWidget);
      expect(find.text('Col du Galibier'), findsOneWidget);
      expect(find.text('45.06,6.4'), findsOneWidget);
      expect(app.searches, isEmpty);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      await app.deliver(tester, null);
      expect(find.text('Accueil'), findsOneWidget);
      expect(find.text('Col du Galibier'), findsNothing);
    },
  );

  testWidgets(
    'NAVIGATE à chaud demande l’accord avant la recherche et laisse choisir le lieu',
    (tester) async {
      final app = _Harness();
      await app.start(tester, null, connected: true);
      const query = {'name': 'Galibier', 'point': null};
      await app.deliver(tester, query);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(app.searches, isEmpty);
      app.places = [
        pass,
        {
          'name': 'Refuge du Galibier',
          'point': [6.4, 45.07],
        },
      ];
      await app.deliver(tester, query);
      expect(app.searches, isEmpty);
      await tester.tap(find.text('Rechercher'));
      await tester.pumpAndSettle();
      expect(app.searches, ['Galibier']);
      await tester.tap(find.text('Refuge du Galibier'));
      await tester.pumpAndSettle();
      expect(find.text('Rejoindre ce lieu'), findsOneWidget);
      expect(find.text('45.07,6.4'), findsOneWidget);
    },
  );

  testWidgets('NAVIGATE ne recouvre pas un écran de guidage', (tester) async {
    final app = _Harness();
    await app.start(tester, null, connected: true);
    final nav = Navigator.of(tester.element(find.text('Accueil')));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('En route')),
      ),
    );
    await tester.pumpAndSettle();
    await app.deliver(tester, pass);
    expect(find.text('En route'), findsOneWidget);
    expect(find.text('Rejoindre ce lieu'), findsNothing);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('Rejoindre ce lieu'), findsNothing);
  });

  test('Un lien d’invitation signé reste intact, y compris si réencodé', () {
    for (final url in [
      _invite,
      '$_site/invite?invitation=42&association=7&role=User&verify=${Uri.encodeQueryComponent(_signature)}&host=${Uri.encodeQueryComponent(HollyLink.api)}',
    ]) {
      expect(isValidSignupLink(url), isTrue);
      final link = HollyLink.parse(
        '$url&popContext=connected&username=other&email=test',
      )!;
      final uri = Uri.parse(link.signupPath(connected: false));
      expect(uri.path, '/invite');
      expect(uri.queryParameters, {
        'host': HollyLink.api,
        'role': 'User',
        'verify': _signature,
        'association': '7',
        'invitation': '42',
        'popContext': 'guard',
      });
    }
  });

  test(
    'Rejet des domaines, identifiants, paramètres et actions non autorisés',
    () {
      for (final raw in [
        _invite.replaceFirst('https:', 'http:'),
        _invite.replaceFirst('/invite', '/events/../invite'),
        _invite.replaceFirst(_site, 'https://hollybike.chbrx.com.example.org'),
        _invite.replaceFirst(_site, 'https://example.org@hollybike.chbrx.com'),
        _invite.replaceFirst(
          HollyLink.api,
          'https://api.hollybike.chbrx.com@evil.example',
        ),
        _invite.replaceFirst(HollyLink.api, 'http://other.example'),
        _invite.replaceFirst(HollyLink.api, 'https://other.example/path'),
        _invite.replaceFirst('User', 'invalid'),
        _invite.replaceFirst('=42', '=0'),
        _invite.replaceFirst(_signature, 'missing'),
        '$_invite&association=5',
        '$_invite&%68ost=https://other.example',
        '$_invite#fragment',
        '$_site/invite',
        '$_site/notifications/1',
        '$_site/events/2147483648',
        '$_site/events/2?step=-4',
        '$_site/events/new',
        '$_site/users/me',
        '$_site/polls/new',
        '$_site/change-password',
        '$_site/account/delete',
        '$_site/login',
        '$_site/privacy-policy',
        '$_site/conditions?event=2&journey=3',
        '$_site/events/1?x=${'x' * 4100}',
      ]) {
        expect(HollyLink.parse(raw), isNull);
      }
    },
  );

  test('Tous les liens web autorisés sont déclarés dans Android', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(xml, contains('android:autoVerify="true"'));
    expect(xml, contains('android:host="${HollyLink.site}"'));
    for (final entry in {
      '/events': LinkTarget.events,
      '/events/2': LinkTarget.event,
      '/polls': LinkTarget.polls,
      '/polls/9': LinkTarget.poll,
      '/users/3': LinkTarget.profile,
      '/notifications': LinkTarget.notifications,
      '/garage': LinkTarget.garage,
      '/places': LinkTarget.places,
      '/weather': LinkTarget.weather,
      '/fuel': LinkTarget.fuel,
      '/conditions': LinkTarget.conditions,
      '/roadbook': LinkTarget.roadbook,
      '/replay': LinkTarget.replay,
      '/journeys/view/3': LinkTarget.journey,
      '/user-journey/6': LinkTarget.recording,
    }.entries) {
      expect(HollyLink.parse('$_site${entry.key}')?.target, entry.value);
      expect(
        RegExp(r'android:(path|pathPrefix)="([^"]+)"')
            .allMatches(xml)
            .any(
              (m) => m[1] == 'path'
                  ? entry.key == m[2]
                  : entry.key.startsWith(m[2]!),
            ),
        isTrue,
      );
    }
    expect(xml, contains('android:path="/invite"'));
    expect(HollyLink.eventUrl(2).toString(), '$_site/events/2');
    final fuel = HollyLink.parse('$_site/fuel?event=3&step=7')!;
    expect((fuel.event, fuel.step), (3, 7));
    expect(HollyLink.parse('$_site/weather?journey=4')!.journey, 4);
    for (final tab in ['ride', 'addPhotos', 'registration', 'unknown']) {
      final link = HollyLink.parse('$_site/events/2?tab=$tab')!;
      expect(eventLinkRoute(link).args!.landing, EventLanding.info);
    }
  });

  testWidgets(
    'Invitation reçue avant le premier écran, consommée une seule fois',
    (tester) async {
      final app = _Harness();
      await app.start(tester, _invite);
      expect(find.text('Invitation 42'), findsOneWidget);
      expect(app.router.current.queryParams.getString('verify'), _signature);
      expect(app.router.current.queryParams.getString('popContext'), 'guard');
      await app.deliver(tester, _invite);
      await app.deliver(tester, null);
      expect(app.router.stack.length, 2);
      await app.router.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Connexion'), findsOneWidget);
    },
  );

  testWidgets(
    'Sortie reçue hors session, ouverture après connexion avec la bonne étape',
    (tester) async {
      final app = _Harness();
      await app.start(
        tester,
        HollyLink.eventUrl(14, tab: 'map', step: 7).toString(),
      );
      expect(find.text('Connexion'), findsOneWidget);
      await tester.tap(find.text('Connexion'));
      await tester.pumpAndSettle();
      expect(find.text('Sortie 14 map 7'), findsOneWidget);
      expect(app.router.stack.length, 2);
      await app.router.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Accueil'), findsOneWidget);
    },
  );

  testWidgets('Ouverture à chaud, retour et invitation avec session', (
    tester,
  ) async {
    final app = _Harness();
    await app.start(tester, null, connected: true);
    await app.deliver(tester, '$_site/events/42?tab=photos');
    expect(find.text('Sortie 42 photos null'), findsOneWidget);
    await app.deliver(tester, _invite);
    expect(find.text('Invitation 42'), findsOneWidget);
    expect(app.router.current.queryParams.getString('popContext'), 'connected');
    await app.router.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Sortie 42 photos null'), findsOneWidget);
  });

  testWidgets('Un autre serveur demande confirmation avant l’inscription', (
    tester,
  ) async {
    final app = _Harness();
    await app.start(
      tester,
      _invite.replaceFirst(HollyLink.api, 'https://club.example'),
    );
    expect(find.text('Serveur de votre club'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Invitation 42'), findsNothing);
  });

  testWidgets('Un lien attend la fermeture d’une modale sans la supprimer', (
    tester,
  ) async {
    final app = _Harness();
    await app.start(tester, null, connected: true);
    final context = tester.element(find.text('Accueil'));
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifications en cours'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await app.deliver(tester, '$_site/events/5');
    expect(find.text('Modifications en cours'), findsOneWidget);
    expect(app.router.stack.length, 1);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Sortie 5 info null'), findsOneWidget);
  });

  testWidgets('Aucun accès croisé entre les comptes de serveurs distincts', (
    tester,
  ) async {
    final app = _Harness();
    await app.start(tester, null, connected: true);
    final other = AuthSession(
      token: 'test',
      refreshToken: 'test',
      deviceId: 'phone',
      host: 'https://club.example',
      email: 'test@example.invalid',
    );
    app.auth.state = AuthConnected(authSession: other);
    app.links.sessionChanged(_session, other);
    await app.deliver(tester, '$_site/events/18');
    expect(app.router.stack.length, 1);
    expect(
      find.text('Ouvrez ce lien avec votre compte HollyBike.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Coller une invitation ferme la boîte de saisie avant la navigation',
    (tester) async {
      final app = _Harness();
      await app.start(tester, null);
      showDialog<void>(
        context: tester.element(find.text('Connexion')),
        builder: (context) => const SignupLinkDialog(canPop: false),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), ' $_invite ');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.text('Invitation 42'), findsOneWidget);
      await app.router.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(SignupLinkDialog), findsNothing);
      expect(find.text('Connexion'), findsOneWidget);
    },
  );

  testWidgets('La fin d’inscription ne laisse aucun formulaire dans la pile', (
    tester,
  ) async {
    final app = _Harness();
    await app.start(tester, _invite);
    app.store.isDisconnected = false;
    app.auth.state = AuthConnected(authSession: _session);
    app.links.sessionChanged(null, _session);
    app.router.stack.first.routeData.argsAs<LoginRouteArgs>().onAuthSuccess();
    await tester.pumpAndSettle();
    expect(find.text('Accueil'), findsOneWidget);
    expect(app.router.stack.length, 1);
  });
}
