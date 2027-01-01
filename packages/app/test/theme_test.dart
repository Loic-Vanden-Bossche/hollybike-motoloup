import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:hollybike/app/app_router.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/event/widgets/details/event_join_button.dart';
import 'package:hollybike/search/widgets/search_directory.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_search_input.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/services/auth_repository.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/invitation_preview.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/widgets/profile_modal/profile_modal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/screens/login_screen.dart';
import 'package:hollybike/auth/widgets/forgot_password_modal.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';
import 'club_presets.dart';

class _Profile extends Fake implements ProfileBloc {
  @override
  ProfileLoadEvent? get currentProfile => null;
}

class _Recovery extends Fake implements ProfileRepository {
  (String, String?)? request;
  int count = 0;
  Completer<void>? delivery;

  @override
  Future<void> resetPassword(String email, {String? host}) async {
    request = (email, host);
    count++;
    await delivery?.future;
  }
}

class _Persistence extends Fake implements AuthPersistence {
  @override
  Future<List<AuthSession>> get sessions async => [];
}

class _Invitation extends Fake implements AuthRepository {
  _Invitation({this.club});
  final Association? club;
  final requests = <Map<dynamic, dynamic>>[];

  @override
  Future<InvitationPreview?> previewInvitation(
    Map<dynamic, dynamic> link,
  ) async {
    requests.add(link);
    return InvitationPreview('Les Virages', 'Membre', null, club: club);
  }
}

class _Auth extends Fake implements AuthBloc {
  int submissions = 0;
  Stream<AuthState> responses = const Stream.empty();
  @override
  void add(AuthEvent event) {
    if (event is AuthLogin) submissions++;
  }

  @override
  AuthState get state => const AuthInitial();
  @override
  Stream<AuthState> get stream => responses;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  Future<GlobalKey> openLogin(
    WidgetTester t, {
    required _Auth auth,
    required _Recovery recovery,
    bool narrow = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeBloc(null);
    addTearDown(theme.close);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = narrow ? const Size(320, 570) : const Size(390, 844);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: RepositoryProvider<ProfileRepository>.value(
          value: recovery,
          child: MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<ThemeBloc>.value(value: theme),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: narrow
                  ? HollyTheme.forClub(Brightness.dark, presetClub('grenat'))
                  : HollyTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(narrow ? 1.65 : 1)),
                child: child!,
              ),
              home: LoginScreen(onAuthSuccess: () {}),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return key;
  }

  Future<void> tapVisible(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
  }

  testWidgets(
    'Connexion unique pendant la requête puis nouvel essai après échec',
    (tester) async {
      final stream = StreamController<AuthState>.broadcast();
      final auth = _Auth()..responses = stream.stream;
      addTearDown(stream.close);
      final key = await openLogin(tester, auth: auth, recovery: _Recovery());
      await tester.enterText(
        find.byType(TextFormField).first,
        'demo@example.invalid',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'demo');
      final submit = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .onPressed!;
      submit();
      submit();
      await tester.pump();
      expect(auth.submissions, 1);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      stream.add(
        const AuthFailure(message: 'Connexion refusée', authSession: null),
      );
      await tester.pumpAndSettle();
      expect(find.text('Connexion refusée').hitTestable(), findsOneWidget);
      await capture(tester, key, 'connexion-refus');
      await tester.tap(find.text('Se connecter'));
      expect(auth.submissions, 2);
    },
  );

  testWidgets(
    'Un refus de connexion devient visible après défilement sans exposer le mot de passe',
    (t) async {
      final stream = StreamController<AuthState>.broadcast();
      final auth = _Auth()..responses = stream.stream;
      addTearDown(stream.close);
      final key = await openLogin(
        t,
        auth: auth,
        recovery: _Recovery(),
        narrow: true,
      );
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, 'demo@club.invalid');
      await t.enterText(fields.last, 'essai');
      await tapVisible(t, find.byTooltip('Afficher le mot de passe'));
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Se connecter'));
      await t.pump();
      expect(auth.submissions, 1);
      stream.add(
        const AuthFailure(
          message: 'Adresse ou mot de passe incorrect.',
          authSession: null,
        ),
      );
      await t.pumpAndSettle();
      final error = find.text('Adresse ou mot de passe incorrect.');
      expect(error.hitTestable(), findsOneWidget);
      expect(
        t.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isTrue,
      );
      expect(
        t.getSize(find.text('api.hollybike.chbrx.com')).height,
        lessThan(40),
      );
      await capture(t, key, 'connexion-refus-club');
      await t.enterText(fields.last, 'correction');
      await t.pumpAndSettle();
      expect(error, findsNothing);
      stream.add(const AuthFailure(message: 'Autre compte', authSession: null));
      await t.pumpAndSettle();
      expect(find.text('Autre compte'), findsNothing);
    },
  );

  for (final narrow in [false, true]) {
    testWidgets(
      'Réinitialisation en un envoi, panne puis reprise · compact $narrow',
      (t) async {
        final recovery = _Recovery()..delivery = Completer<void>();
        final key = await openLogin(
          t,
          auth: _Auth(),
          recovery: recovery,
          narrow: narrow,
        );
        await t.enterText(
          find.byType(TextFormField).first,
          'membre@club.invalid',
        );
        await tapVisible(t, find.text('Mot de passe oublié ?'));
        await t.pumpAndSettle();
        final dialog = find.byType(ForgotPasswordModal);
        final email = find
            .descendant(of: dialog, matching: find.byType(EditableText))
            .first;
        final send = find.widgetWithText(FilledButton, 'Envoyer');
        await t.ensureVisible(send);
        await t.pumpAndSettle();
        if (!narrow) await capture(t, key, 'recuperation-adresse');
        final submit = t.widget<FilledButton>(send).onPressed!;
        submit();
        submit();
        await t.pumpAndSettle();
        expect(recovery.count, 1);
        expect(t.widget<EditableText>(email).readOnly, isTrue);
        if (!narrow) await capture(t, key, 'recuperation-envoi');
        final req = RequestOptions(path: '/test');
        recovery.delivery!.completeError(
          DioException(
            requestOptions: req,
            response: Response(requestOptions: req, statusCode: 503),
          ),
        );
        await t.pumpAndSettle();
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        final unavailable = find.textContaining(
          'Réinitialisation indisponible',
        );
        expect(unavailable.hitTestable(), findsOneWidget);
        expect(t.widget<EditableText>(email).readOnly, isFalse);
        expect(
          t.widget<EditableText>(email).controller.text,
          'membre@club.invalid',
        );
        await capture(
          t,
          key,
          narrow ? 'recuperation-panne-club' : 'recuperation-panne',
        );
        await t.enterText(email, 'modifie@club.invalid');
        await t.pumpAndSettle();
        expect(unavailable, findsNothing);
        recovery.delivery = Completer<void>();
        await tapVisible(t, send);
        await t.pumpAndSettle();
        recovery.delivery!.completeError(StateError('Indisponible'));
        await t.pumpAndSettle();
        expect(
          find.textContaining('Envoi impossible').hitTestable(),
          findsOneWidget,
        );
        recovery.delivery = null;
        await tapVisible(t, send);
        await t.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(recovery.count, 3);
        expect(recovery.request?.$1, 'modifie@club.invalid');
        expect(t.testTextInput.isVisible, isFalse);
        expect(
          find.textContaining('Si un compte correspond').hitTestable(),
          findsOneWidget,
        );
        await capture(
          t,
          key,
          narrow ? 'recuperation-fin-club' : 'recuperation-fin',
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('last-login-email'), isNull);
      },
    );
  }

  test('Les deux thèmes conservent le contraste du texte et des actions', () {
    for (final theme in [HollyTheme.light, HollyTheme.dark]) {
      final c = theme.colorScheme;
      for (final (ink, base) in [
        (c.onPrimary, c.primary),
        (c.onPrimary, c.primaryContainer),
        (c.onPrimaryContainer, c.primaryContainer),
        (c.onPrimaryContainer, c.primary),
        (c.secondary, c.primary),
        (c.secondary, c.primaryContainer),
        (c.onSecondary, c.secondary),
        (c.onCopper, c.copper),
        (c.error, c.primaryContainer),
      ]) {
        final a = ink.computeLuminance() + .05;
        final b = base.computeLuminance() + .05;
        expect(
          a > b ? a / b : b / a,
          greaterThanOrEqualTo(4.5),
          reason: '$ink sur $base',
        );
      }
    }
  });

  testWidgets('Le profil permet de choisir le thème sur un écran étroit', (
    tester,
  ) async {
    final bloc = ThemeBloc(null);
    addTearDown(bloc.close);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepositoryProvider<AuthPersistence>.value(
        value: _Persistence(),
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: _Auth()),
            BlocProvider<ThemeBloc>.value(value: bloc),
            RepositoryProvider<ProfileBloc>.value(value: _Profile()),
          ],
          child: BlocBuilder<ThemeBloc, ThemeMode>(
            builder: (_, mode) => RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: HollyTheme.light,
                darkTheme: HollyTheme.dark,
                themeMode: mode,
                home: const Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: ProfileModal(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final (icon, mode, name) in [
      (Icons.light_mode_outlined, ThemeMode.light, 'day'),
      (Icons.dark_mode_outlined, ThemeMode.dark, 'night'),
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
      expect(bloc.state, mode);
      expect(find.text('Ajouter un compte').hitTestable(), findsOneWidget);
      await capture(tester, key, 'profile-$name');
    }
  });

  testWidgets(
    'Connexion compacte, invitation QR et récupération sur le serveur saisi',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'last-login-host': 'exemple.invalid',
        'last-login-email': 'ancien@exemple.invalid',
      });
      final theme = ThemeBloc(null);
      addTearDown(theme.close);
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _Recovery();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: RepositoryProvider<ProfileRepository>.value(
            value: repo,
            child: MultiBlocProvider(
              providers: [
                BlocProvider<AuthBloc>.value(value: _Auth()),
                BlocProvider<ThemeBloc>.value(value: theme),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: HollyTheme.dark,
                home: LoginScreen(onAuthSuccess: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'ancien@exemple.invalid',
      );
      expect(find.text('exemple.invalid'), findsOneWidget);
      final invite = find.text('J’ai une invitation');
      await tester.ensureVisible(invite);
      await tester.tap(invite);
      await tester.pumpAndSettle();
      expect(find.text('Scanner un QR code'), findsOneWidget);
      expect(find.text('Lien d’invitation'), findsOneWidget);
      await capture(tester, key, 'invitation-qr');
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();

      await tester.enterText(fields.first, ' membre@club.invalid ');
      await tester.ensureVisible(find.text('Modifier'));
      await tester.tap(find.text('Modifier'));
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(3));
      await tester.enterText(fields.last, '  ');
      await tester.tap(find.byTooltip('Valider le serveur'));
      await tester.pumpAndSettle();
      expect(find.text('Indiquez le serveur de votre club.'), findsOneWidget);
      await tester.enterText(fields.last, ' club.invalid ');
      await tester.tap(find.text('Mot de passe oublié ?'));
      await tester.pumpAndSettle();
      final dialog = find.byType(ForgotPasswordModal);
      expect(
        find.descendant(of: dialog, matching: find.text('membre@club.invalid')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('club.invalid')),
        findsOneWidget,
      );
      await capture(tester, key, 'recuperation-serveur');
      await tester.tap(find.text('Envoyer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(repo.request, ('membre@club.invalid', 'https://club.invalid'));
      expect(dialog, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Connexion, choix persistant et suivi du système', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final bloc = ThemeBloc(prefs);
    addTearDown(bloc.close);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: _Auth()),
            BlocProvider<ThemeBloc>.value(value: bloc),
          ],
          child: BlocBuilder<ThemeBloc, ThemeMode>(
            builder: (_, mode) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: HollyTheme.light,
              darkTheme: HollyTheme.dark,
              themeMode: mode,
              home: LoginScreen(onAuthSuccess: () {}),
            ),
          ),
        ),
      ),
    );
    Brightness active() =>
        Theme.of(tester.element(find.byType(LoginScreen))).brightness;
    await tester.pumpAndSettle();
    expect(active(), Brightness.light);
    await capture(tester, key, 'login-day');
    await tester.tap(find.byIcon(Icons.dark_mode_outlined));
    await tester.pumpAndSettle();
    expect(active(), Brightness.dark);
    await capture(tester, key, 'login-night');
    final restored = ThemeBloc(prefs);
    addTearDown(restored.close);
    expect(restored.state, ThemeMode.dark);
    await tester.tap(find.byIcon(Icons.computer_rounded));
    await tester.pumpAndSettle();
    expect(active(), Brightness.light);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(active(), Brightness.dark);
    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pumpAndSettle();
    expect(active(), Brightness.light);
  });

  for (final (theme, name) in [
    (HollyTheme.light, 'day'),
    (HollyTheme.dark, 'night'),
  ]) {
    for (final custom in [false, true]) {
      testWidgets(
        'Inscription par invitation et consentement · $name · club $custom',
        (tester) async {
          tester.view.physicalSize = const Size(390, 950);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final bloc = ThemeBloc(null);
          addTearDown(bloc.close);
          final router = AppRouter(authPersistence: _Persistence());
          addTearDown(router.dispose);
          final preview = _Invitation(
            club: custom
                ? const Association(
                    id: 7,
                    name: 'Les Virages',
                    status: 'Enabled',
                    day: {'accent': '#8d4558', 'action': '#99563f'},
                    night: {'accent': '#bb8f9b', 'action': '#c38e7c'},
                    tagline: 'Bienvenue au club',
                  )
                : null,
          );
          final invitation = HollyLink.parse(
            'https://${HollyLink.site}/invite?host=https%3A%2F%2Fexample.invalid'
            '&role=User&association=7&invitation=42&verify=${'a' * 43}',
          )!;
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MultiBlocProvider(
                providers: [
                  BlocProvider<AuthBloc>.value(value: _Auth()),
                  BlocProvider<ThemeBloc>.value(value: bloc),
                ],
                child: RepositoryProvider<AuthRepository>.value(
                  value: preview,
                  child: MaterialApp.router(
                    debugShowCheckedModeBanner: false,
                    theme: theme,
                    routerConfig: router.config(
                      deepLinkBuilder: (_) => DeepLink.path(
                        invitation.signupPath(connected: false),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Inscription'), findsOneWidget);
          expect(preview.requests.single, {
            ...invitation.invitation!,
            'popContext': 'guard',
          });
          expect(find.text('Les Virages'), findsOneWidget);
          expect(find.text('Membre'), findsOneWidget);
          expect(find.text('https://example.invalid'), findsOneWidget);
          expect(
            find.text('Bienvenue au club'),
            custom ? findsOneWidget : findsNothing,
          );
          await capture(
            tester,
            key,
            custom ? 'signup-club-$name' : 'signup-$name',
          );
          final submit = find.text("S'inscrire");
          expect(
            Theme.of(tester.element(submit)).colorScheme.copper,
            HollyTheme.forClub(
              theme.brightness,
              preview.club,
            ).colorScheme.copper,
          );
          await tester.ensureVisible(submit);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(
            find.text('Acceptez les CGU pour vous inscrire.'),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets('Recherche et effacement sur écran étroit · $name', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final requests = <String>[];
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    TopBarSearchInput(
                      focusNode: focus,
                      onSearchRequested: requests.add,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: SearchDirectory(
                          items: SearchDestination.values,
                          onSelected: (_) {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lieux et bonnes adresses du club'), findsOneWidget);
      await capture(tester, key, 'search-$name');
      await tester.tap(find.byType(TextFormField));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      await tester.enterText(find.byType(TextFormField), 'Annecy');
      await tester.pump();
      await tester.tap(find.byTooltip('Effacer la recherche'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(requests, ['']);
    });

    testWidgets('Rejoindre une sortie et confirmer à 320 px · $name', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: EventJoinButton(
                canJoin: true,
                isJoined: false,
                onJoin: (context) async {
                  result = await showGlassConfirmationDialog(
                    context: context,
                    title: 'Rejoindre la sortie',
                    message: 'Confirmer votre inscription ?',
                    confirmLabel: 'Confirmer mon inscription',
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Rejoindre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmer mon inscription'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  }
}
