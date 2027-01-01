import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/widgets/event_loading_profile_picture.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/shared/widgets/loading_placeholders/gradient_loading_placeholder.dart';
import 'package:hollybike/shared/widgets/profile_pictures/default_profile_picture.dart';
import 'package:hollybike/shared/widgets/profile_pictures/future_profile_picture.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final theme = HollyTheme.club(Brightness.dark, const {
    'accent': '#D591FF',
    'action': '#FF8EA3',
  });

  Widget scene(Widget child) => MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('Un profil manquant ou en erreur reprend le casque du club', (
    t,
  ) async {
    final request = Completer<Profile>();
    await t.pumpWidget(
      scene(
        Row(
          children: [
            FutureProfilePicture(profile: request.future),
            const UserProfilePicture(url: '  ', radius: 21),
            ProfilePicture(
              user: MinimalUser.empty().copyWith(profilePicture: ''),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(DefaultProfilePicture), findsNWidgets(2));
    expect(find.byType(GradientLoadingPlaceholder), findsOneWidget);
    request.completeError(StateError('Profil indisponible'));
    await t.pumpAndSettle();
    expect(find.byType(GradientLoadingPlaceholder), findsNothing);
    expect(find.byType(DefaultProfilePicture), findsNWidgets(3));
  });

  testWidgets(
    'Le fichier choisi reste en couleur et une erreur affiche le casque',
    (t) async {
      Future<void> waitFor(bool Function() done) async {
        for (var i = 0; i < 50 && !done(); i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pump();
        }
        expect(done(), isTrue);
      }

      final user = MinimalUser.empty();
      await t.pumpWidget(
        scene(
          ProfilePicture(
            user: user,
            file: File(DefaultProfilePicture.asset.assetName),
          ),
        ),
      );
      final image = t.widget<Image>(find.byType(Image));
      await waitFor(
        () => t.widget<RawImage>(find.byType(RawImage)).image != null,
      );
      expect(find.byType(DefaultProfilePicture), findsNothing);
      expect(find.byType(ColorFiltered), findsNothing);
      expect(image.color, isNull);
      await t.pumpWidget(
        scene(ProfilePicture(user: user, file: File('profil-introuvable.jpg'))),
      );
      await waitFor(
        () => find.byType(DefaultProfilePicture).evaluate().isNotEmpty,
      );
      expect(find.byType(DefaultProfilePicture), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Les états de chargement et vides utilisent la palette sans mouvement',
    (t) async {
      await t.pumpWidget(
        scene(
          const Column(
            children: [
              UserProfilePicture(radius: 21, isLoading: true),
              EmptyStatePlaceholder(title: 'Aucune photo'),
            ],
          ),
        ),
      );
      final shimmer = t.widget<Container>(
        find.descendant(
          of: find.byType(GradientLoadingPlaceholder),
          matching: find.byType(Container),
        ),
      );
      final gradient = (shimmer.decoration! as BoxDecoration).gradient!;
      final c = theme.colorScheme;
      expect(gradient.colors.first.withAlpha(255), c.secondary);
      expect(gradient.colors[1].withAlpha(255), c.copper);
      expect(
        t.widget<Icon>(find.byIcon(Icons.photo_library_outlined)).color,
        c.onSecondaryContainer,
      );
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
