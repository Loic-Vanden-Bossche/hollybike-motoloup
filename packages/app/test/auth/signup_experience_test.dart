import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/widgets/password_requirements.dart';
import 'package:hollybike/search/widgets/search_profile_card/search_profile_card.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Les quatre critères partagés suivent la saisie', (tester) async {
    Future<void> render(String password) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PasswordRequirements(password: password)),
      ),
    );
    await render('lettres');
    expect(find.bySemanticsLabel('Requis'), findsNWidgets(3));
    expect(validPassword('lettres'), isFalse);
    await render('Lettres1');
    expect(find.bySemanticsLabel('Validé'), findsNWidgets(4));
    expect(validPassword('Lettres1'), isTrue);
  });

  testWidgets('Des noms proches restent lisibles avec le texte agrandi', (
    tester,
  ) async {
    final names = ['Jean-Christophe Olivier', 'Jean-Christophe Olivet'];
    var previous = 0.0;
    for (final scale in [1.0, 1.5, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: HollyTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Builder(
                builder: (context) => SizedBox(
                  height: SearchProfileCard.cardHeight(context),
                  child: Row(
                    children: [
                      for (final (index, name) in names.indexed)
                        SearchProfileCard(
                          profile: MinimalUser.empty().copyWith(
                            id: index + 1,
                            username: name,
                            role: index == 0 ? 'Ouvreur' : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final width = tester.getSize(find.byType(SearchProfileCard).first).width;
      expect(width, greaterThan(previous));
      previous = width;
      expect(find.text('Rider'), findsNothing);
      expect(find.text('Ouvreur'), findsOneWidget);
      for (final name in names) {
        expect(tester.widget<Text>(find.text(name)).maxLines, 2);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
