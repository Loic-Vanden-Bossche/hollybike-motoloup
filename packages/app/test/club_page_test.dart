import 'dart:async';

import 'package:dio/dio.dart' show DioException, RequestOptions, Response;
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'event/visual_helpers.dart';

void main() {
  loadVisualFonts();

  for (final (theme, name) in [
    (HollyTheme.light, 'clair'),
    (HollyTheme.dark, 'sombre'),
  ]) {
    testWidgets('Erreur, reprise et perte de droits · $name', (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final response = Completer<JsonMap>();
      var attempts = 0;
      final options = RequestOptions(path: '/club');
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          builder: (context, child) => RepaintBoundary(
            key: key,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(name == 'clair' ? 2 : 1),
              ),
              child: child!,
            ),
          ),
          home: ClubPage(
            title: 'Ma saison',
            request: ([change]) async {
              switch (++attempts) {
                case 1:
                  throw Exception();
                case 2:
                  return {'day': 'Sortie du samedi'};
                case 3:
                  return response.future;
                default:
                  throw DioException(
                    requestOptions: options,
                    response: Response(
                      requestOptions: options,
                      statusCode: 403,
                    ),
                  );
              }
            },
            content: (data, _) => ClubList(
              children: [
                ClubCard(
                  data['day'],
                  children: const [Text('Données personnelles')],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chargement impossible'), findsOneWidget);
      await capture(tester, key, 'audit-reprise-$name');
      await tester.ensureVisible(find.text('Réessayer'));
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      final record = find.text('SORTIE DU SAMEDI');
      final before = tester.getTopLeft(record);
      await tester.tap(find.byTooltip('Actualiser'));
      await tester.pump();
      expect(tester.getTopLeft(record), before);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      response.completeError(Exception());
      await tester.pumpAndSettle();
      expect(find.textContaining('Dernière actualisation'), findsOneWidget);
      expect(record, findsOneWidget);
      await tester.tap(find.byTooltip('Actualiser'));
      await tester.pumpAndSettle();
      expect(find.text('Accès indisponible'), findsOneWidget);
      expect(record, findsNothing);
      expect(find.text('Données personnelles'), findsNothing);
      expect(find.textContaining('Dernière actualisation'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
