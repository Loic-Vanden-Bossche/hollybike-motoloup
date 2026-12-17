import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/widgets/profile_modal/profile_modal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/screens/login_screen.dart';
import 'package:hollybike/theme/bloc/theme_bloc.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event/visual_helpers.dart';

class _Profile extends Fake implements ProfileBloc {
  @override
  ProfileLoadEvent? get currentProfile => null;
}

class _Persistence extends Fake implements AuthPersistence {
  @override
  Future<List<AuthSession>> get sessions async => [];
}

class _Auth extends Fake implements AuthBloc {
  @override
  AuthState get state => const AuthInitial();
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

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
}
