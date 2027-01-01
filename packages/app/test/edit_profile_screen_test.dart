import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/screens/edit_profile_screen.dart';
import 'package:hollybike/profile/services/profile_repository.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/profile/widgets/edit_profile/update_password_modal.dart';
import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

final _session = AuthSession(
  host: 'https://club.example.invalid',
  email: 'camille.martin@example.invalid',
  deviceId: 'demo',
  token: '',
  refreshToken: '',
);

final _profile = Profile.fromJson({
  'id': 12,
  'email': _session.email,
  'username': 'Camille',
  'scope': 'User',
  'status': 'Enabled',
  'last_login': '2026-09-10T12:00:00Z',
  'association': {'id': 1, 'name': 'HollyBike', 'status': 'Enabled'},
});

class _Auth extends Fake implements AuthBloc {
  @override
  AuthState get state => AuthConnected(authSession: _session);
  @override
  Stream<AuthState> get stream => const Stream.empty();
}

class _Profiles extends Fake implements ProfileBloc {
  @override
  final ProfileLoadSuccessEvent currentProfile = ProfileLoadSuccessEvent(
    session: _session,
    profile: _profile,
  );
  @override
  ProfileState get state => ProfileState(
    profilesLoad: [currentProfile],
    usersLoad: const [],
    currentSession: _session,
  );
  @override
  Stream<ProfileState> get stream => const Stream.empty();
}

class _Repository extends Fake implements ProfileRepository {
  final edits = <(String, String?)>[];
  final changes = <(String, String)>[];
  final resets = <String>[];
  bool rejectPassword = false;
  bool rejectSave = false;
  bool unavailable = false;
  bool invalidated = false;

  @override
  Future<Profile> updateMyProfile(
    String username,
    String? description,
    File? image,
  ) async {
    edits.add((username, description));
    if (rejectSave) throw StateError('Hors ligne');
    return _profile;
  }

  @override
  void invalidateCurrentProfile() => invalidated = true;

  @override
  Future<void> updateMyPassword(String oldPassword, String newPassword) async {
    changes.add((oldPassword, newPassword));
    if (rejectPassword) {
      final request = RequestOptions(path: '/password');
      throw DioException.badResponse(
        statusCode: 401,
        requestOptions: request,
        response: Response<void>(requestOptions: request, statusCode: 401),
      );
    }
  }

  @override
  Future<void> resetPassword(String email, {String? host}) async {
    resets.add(email);
    if (unavailable) {
      final request = RequestOptions(path: '/reset');
      throw DioException.badResponse(
        statusCode: 503,
        requestOptions: request,
        response: Response<void>(requestOptions: request, statusCode: 503),
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  late _Repository repository;
  final passwordModal = find.byType(UpdatePasswordModal);
  final profileFields = find.descendant(
    of: find.byType(EditProfileScreen),
    matching: find.byType(TextFormField),
  );
  final passwordFields = find.descendant(
    of: passwordModal,
    matching: find.byType(TextFormField),
  );

  Future<GlobalKey> open(
    WidgetTester t, {
    bool light = false,
    bool compact = false,
    ThemeData? theme,
  }) async {
    final key = GlobalKey();
    repository = _Repository();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact ? const Size(320, 640) : const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    await t.runAsync(
      () => precacheImage(
        DefaultProfilePicture.asset,
        t.element(find.byType(Scaffold)),
      ),
    );
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: _Auth()),
            BlocProvider<ProfileBloc>.value(value: _Profiles()),
            RepositoryProvider<ProfileRepository>.value(value: repository),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme ?? (light ? HollyTheme.light : HollyTheme.dark),
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  padding: EdgeInsets.only(
                    top: 36,
                    bottom: media.viewInsets.bottom > 0 ? 0 : 22,
                  ),
                  viewPadding: const EdgeInsets.only(top: 36, bottom: 22),
                  textScaler: TextScaler.linear(compact ? 1.8 : 1),
                ),
                child: child!,
              );
            },
            home: const Scaffold(body: Text('Mon profil')),
          ),
        ),
      ),
    );
    Navigator.of(t.element(find.text('Mon profil'))).push(
      MaterialPageRoute<void>(
        builder: (context) => const EditProfileScreen().wrappedRoute(context),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Modifier mon profil'), findsOneWidget);
    expect(profileFields, findsNWidgets(2));
    return key;
  }

  Future<void> tap(WidgetTester t, String label) async {
    final item = find.text(label);
    await t.ensureVisible(item);
    await t.pumpAndSettle();
    await t.tap(item);
    await t.pumpAndSettle();
  }

  bool enabled(WidgetTester t, String label) => t
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  for (final mode in Brightness.values) {
    testWidgets('Photo de profil par défaut du club · ${mode.name}', (t) async {
      final theme = HollyTheme.club(
        mode,
        mode == Brightness.dark
            ? {'accent': '#939ca7', 'action': '#939aa5'}
            : {'accent': '#445467', 'action': '#535f70'},
      );
      final key = await open(t, theme: theme);
      final helmet = find.byType(DefaultProfilePicture);
      expect(t.getSize(helmet), const Size.square(72));
      final box = t.widget<DecoratedBox>(
        find.descendant(of: helmet, matching: find.byType(DecoratedBox)),
      );
      final image = (box.decoration as BoxDecoration).image!;
      expect(image.colorFilter, theme.colorScheme.illustrationFilter);
      expect(image.colorFilter, isNotNull);
      await capture(t, key, 'profil-club-${mode.name}');
    });
  }

  for (final (name, light, compact) in [
    ('nuit', false, false),
    ('jour', true, false),
    ('etroit', false, true),
  ]) {
    testWidgets('Édition et changement de mot de passe · $name', (t) async {
      final key = await open(t, light: light, compact: compact);
      expect(enabled(t, 'Enregistrer'), isFalse);
      expect(find.text('Confidentialité et CGU'), findsOneWidget);
      final delete = find.text('Supprimer mon compte');
      await capture(t, key, 'profil-$name');
      await t.ensureVisible(delete);
      await t.pumpAndSettle();
      expect(delete.hitTestable(), findsOneWidget);
      if (compact) await capture(t, key, 'profil-etroit-bas');
      await tap(t, 'Changer le mot de passe');
      expect(passwordFields, findsNWidgets(3));
      expect(find.text('Mot de passe'), findsOneWidget);
      expect(find.text('Confirmer le mot de passe'), findsOneWidget);
      final inputs = find.descendant(
        of: passwordModal,
        matching: find.byType(EditableText),
      );
      expect(
        t.widgetList<EditableText>(inputs).every((input) => input.obscureText),
        isTrue,
      );
      await capture(t, key, 'mot-de-passe-$name');
      if (compact) {
        await t.enterText(passwordFields.last, 'Exemple9');
        t.view.viewInsets = const FakeViewPadding(bottom: 270);
        await t.pumpAndSettle();
        await t.ensureVisible(passwordFields.last);
        await t.pumpAndSettle();
        await capture(t, key, 'mot-de-passe-clavier');
        expect(t.getCenter(inputs.last).dy, lessThan(640 - 270));
        await t.ensureVisible(find.text('Mettre à jour'));
        await t.pumpAndSettle();
        expect(t.getCenter(find.text('Mettre à jour')).dy, lessThan(640 - 270));
        t.view.resetViewInsets();
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Le choix de la photo conserve le brouillon du profil', (
    t,
  ) async {
    final key = await open(t);
    await t.enterText(profileFields.first, 'Camille V.');
    await tap(t, 'Changer la photo');
    expect(find.text('Photo de profil'), findsOneWidget);
    await capture(t, key, 'profil-import');
    await back(t);
    expect(find.text('Camille V.'), findsNWidgets(2));
    expect(repository.edits, isEmpty);
  });

  testWidgets(
    'Seules les vraies modifications demandent confirmation avant de quitter',
    (t) async {
      await open(t);
      await t.enterText(profileFields.first, 'Camille V.');
      await t.pumpAndSettle();
      expect(enabled(t, 'Enregistrer'), isTrue);
      await t.enterText(profileFields.first, 'Camille');
      await t.pumpAndSettle();
      expect(enabled(t, 'Enregistrer'), isFalse);
      await t.enterText(profileFields.last, 'Du Vercors aux Bauges');
      await t.pumpAndSettle();
      await back(t);
      await tap(t, 'Rester');
      expect(find.text('Du Vercors aux Bauges'), findsOneWidget);
      await back(t);
      await tap(t, 'Quitter');
      expect(find.text('Mon profil'), findsOneWidget);
      expect(repository.edits, isEmpty);
    },
  );

  testWidgets(
    'Confirmation différente, mot de passe refusé puis corrigé sans perdre le brouillon',
    (t) async {
      final key = await open(t);
      await t.enterText(profileFields.first, 'Camille V.');
      await t.enterText(profileFields.last, 'Du Vercors aux Bauges');
      await t.pumpAndSettle();
      await capture(t, key, 'profil-modifie');
      await tap(t, 'Changer le mot de passe');
      await t.enterText(passwordFields.first, 'Exemple1');
      await t.enterText(passwordFields.at(1), 'Exemple3');
      await t.enterText(passwordFields.last, 'Exemple3');
      await t.pumpAndSettle();
      await t.enterText(passwordFields.at(1), 'Exemple2');
      await t.pumpAndSettle();
      await tap(t, 'Mettre à jour');
      expect(repository.changes, isEmpty);
      expect(
        find.text('Les mots de passe ne correspondent pas.'),
        findsOneWidget,
      );
      await t.enterText(passwordFields.last, 'Exemple2');
      await t.pumpAndSettle();
      repository.rejectPassword = true;
      await tap(t, 'Mettre à jour');
      expect(repository.changes, [('Exemple1', 'Exemple2')]);
      expect(passwordModal, findsOneWidget);
      await capture(t, key, 'mot-de-passe-erreur');
      repository.rejectPassword = false;
      await t.enterText(passwordFields.first, 'Exemple4');
      await t.pumpAndSettle();
      await tap(t, 'Mettre à jour');
      expect(repository.changes.last, ('Exemple4', 'Exemple2'));
      expect(passwordModal, findsNothing);
      expect(repository.edits, isEmpty);
      expect(find.text('Camille V.'), findsNWidgets(2));
      await tap(t, 'Enregistrer');
      await t.pump(const Duration(seconds: 3));
      expect(repository.edits, [('Camille V.', 'Du Vercors aux Bauges')]);
      expect(repository.invalidated, isTrue);
      expect(find.text('Mon profil'), findsOneWidget);
    },
  );

  testWidgets(
    'Nom obligatoire, description limitée et nouvel essai après échec',
    (t) async {
      await open(t);
      await t.enterText(profileFields.first, '   ');
      await t.enterText(profileFields.last, 'a' * 256);
      await tap(t, 'Enregistrer');
      expect(repository.edits, isEmpty);
      expect(find.text('Limite de 255 caractères.'), findsOneWidget);
      await t.enterText(profileFields.first, 'Camille V.');
      await t.enterText(profileFields.last, '');
      repository.rejectSave = true;
      await tap(t, 'Enregistrer');
      expect(find.text('Une erreur est survenue.'), findsOneWidget);
      expect(repository.invalidated, isFalse);
      repository.rejectSave = false;
      await tap(t, 'Enregistrer');
      await t.pump(const Duration(seconds: 5));
      expect(repository.edits, [('Camille V.', null), ('Camille V.', null)]);
      expect(repository.invalidated, isTrue);
      expect(find.text('Mon profil'), findsOneWidget);
    },
  );

  testWidgets(
    'Visibilité indépendante, navigation au clavier et critères de saisie',
    (t) async {
      final key = await open(t);
      await tap(t, 'Changer le mot de passe');
      await t.enterText(passwordFields.first, 'Exemple1');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      final inputs = find.descendant(
        of: passwordModal,
        matching: find.byType(EditableText),
      );
      expect(t.widget<EditableText>(inputs.at(1)).focusNode.hasFocus, isTrue);
      await t.tap(find.byTooltip('Afficher le mot de passe').at(1));
      await t.pumpAndSettle();
      expect(t.widgetList<EditableText>(inputs).map((w) => w.obscureText), [
        true,
        false,
        true,
      ]);
      await t.tap(find.byTooltip('Masquer le mot de passe'));
      for (final weak in ['Test9', 'exemple2', 'EXEMPLE2', 'Exemples']) {
        await t.enterText(passwordFields.at(1), weak);
        await t.enterText(passwordFields.last, weak);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        expect(repository.changes, isEmpty);
      }
      await t.enterText(passwordFields.at(1), 'Exemple2');
      await t.enterText(passwordFields.last, 'Exemple2');
      await t.pumpAndSettle();
      await capture(t, key, 'mot-de-passe-valide');
      t.view.physicalSize = const Size(640, 320);
      t.view.viewInsets = const FakeViewPadding(bottom: 190);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Confirmer le mot de passe'));
      await t.pumpAndSettle();
      await capture(t, key, 'mot-de-passe-paysage');
      expect(
        t.getBottomRight(passwordFields.last).dy,
        lessThanOrEqualTo(320 - 190),
      );
      expect(inputs.last.hitTestable(), findsOneWidget);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(repository.changes, [('Exemple1', 'Exemple2')]);
      expect(passwordModal, findsNothing);
    },
  );

  testWidgets(
    'Réinitialisation indisponible, retour sans perdre le brouillon',
    (t) async {
      await open(t);
      await t.enterText(profileFields.last, 'Sur la route');
      await tap(t, 'Changer le mot de passe');
      repository.unavailable = true;
      await tap(t, 'Mot de passe oublié ?');
      await tap(t, 'Envoyer');
      expect(
        find.textContaining('Réinitialisation indisponible'),
        findsOneWidget,
      );
      expect(passwordModal, findsOneWidget);
      await back(t);
      expect(find.text('Sur la route'), findsOneWidget);
    },
  );

  testWidgets(
    'Réinitialisation après confirmation uniquement, sans quitter le profil',
    (t) async {
      final key = await open(t);
      await t.enterText(profileFields.first, 'Camille V.');
      await t.pumpAndSettle();
      await tap(t, 'Changer le mot de passe');
      await tap(t, 'Mot de passe oublié ?');
      await capture(t, key, 'reinitialisation');
      await tap(t, 'Annuler');
      expect(repository.resets, isEmpty);
      await tap(t, 'Mot de passe oublié ?');
      await tap(t, 'Envoyer');
      await t.pump(const Duration(seconds: 3));
      expect(repository.resets, [_session.email]);
      expect(passwordModal, findsNothing);
      expect(find.text('Camille V.'), findsNWidgets(2));
      expect(repository.edits, isEmpty);
    },
  );
}
