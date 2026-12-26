import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_bloc.dart';
import 'package:hollybike/event/bloc/event_participations_bloc/event_participations_event.dart';
import 'package:hollybike/event/types/participation/event_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/event/widgets/participations/event_participation_card.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:material_ui/material_ui.dart';

import 'visual_helpers.dart';

class _ParticipationBloc extends Fake implements EventParticipationBloc {
  final actions = <EventParticipationsEvent>[];

  @override
  void add(EventParticipationsEvent event) => actions.add(event);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  loadVisualFonts();

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('Gestion des participants · $width px · texte ×$scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 760);
      addTearDown(tester.view.reset);
      final bloc = _ParticipationBloc();
      final trigger = find.byTooltip('Actions participant');

      Future<void> render({
        bool owner = false,
        bool self = false,
        bool manager = true,
        EventRole role = EventRole.member,
      }) async {
        await tester.pumpWidget(
          RepositoryProvider<EventParticipationBloc>.value(
            value: bloc,
            child: MaterialApp(
              theme: scale == 1 ? HollyTheme.dark : HollyTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: EventParticipationCard(
                  eventId: 18,
                  eventName: 'Les cols du Dauphiné',
                  participation: EventParticipation(
                    user: MinimalUser.empty().copyWith(
                      id: 12,
                      username: 'Camille',
                    ),
                    joinedDateTime: DateTime(2026, 12, 16),
                    journey: null,
                    role: role,
                  ),
                  isOwner: owner,
                  isCurrentUser: self,
                  isCurrentUserOrganizer: manager,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> open(String label) async {
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('Les cols du Dauphiné'), findsOneWidget);
        expect(find.textContaining(RegExp('^Camille ')), findsOneWidget);
        expect(bloc.actions, isEmpty);
      }

      Future<void> answer(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await render(manager: false);
      expect(trigger, findsNothing);
      await render(owner: true);
      expect(trigger, findsNothing);
      await render(self: true);
      expect(trigger, findsNothing);
      await render();
      await open('Retirer de la sortie');
      await answer('Annuler');
      expect(bloc.actions, isEmpty);

      await open('Nommer organisateur de la sortie');
      await render(manager: false);
      await answer('Nommer');
      expect(bloc.actions, isEmpty);

      await render();
      await open('Nommer organisateur de la sortie');
      expect(find.textContaining('gérer les inscriptions'), findsOneWidget);
      expect(find.textContaining('Serre-file'), findsOneWidget);
      await answer('Nommer');
      expect((bloc.actions.single as PromoteEventParticipant).userId, 12);
      bloc.actions.clear();

      await render(role: EventRole.organizer);
      expect(find.text('Organisateur de la sortie'), findsOneWidget);
      await open('Retirer les droits d’organisation');
      expect(find.textContaining('restera dans le groupe'), findsOneWidget);
      await answer('Retirer les droits');
      expect((bloc.actions.single as DemoteEventParticipant).userId, 12);
      bloc.actions.clear();

      await open('Retirer de la sortie');
      expect(find.textContaining('En cas de réinscription'), findsOneWidget);
      await answer('Désinscrire');
      expect((bloc.actions.single as RemoveEventParticipant).userId, 12);
      expect(tester.takeException(), isNull);
    });
  }
}
