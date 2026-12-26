/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/widgets/expenses/empty_preview_expenses_card.dart';
import 'package:hollybike/event/widgets/expenses/expenses_preview_card_content.dart';

import 'expense_scope.dart';
import 'expenses_modal.dart';

class ExpensesPreviewCard extends StatelessWidget {
  final EventDetails eventDetails;

  const ExpensesPreviewCard({super.key, required this.eventDetails});

  @override
  Widget build(BuildContext context) {
    if (eventDetails.expenses == null || eventDetails.totalExpense == null) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: expensesHeight(context),
      width: double.infinity,
      child: _buildExpenses(
        context,
        eventDetails.expenses!,
        eventDetails.event.budget,
        eventDetails.totalExpense!,
      ),
    );
  }

  double? expensesHeight(BuildContext context) =>
      eventDetails.expenses!.isEmpty && eventDetails.event.budget == null
      ? 110 * MediaQuery.textScalerOf(context).scale(1)
      : null;

  Widget _buildExpenses(
    BuildContext context,
    List<EventExpense> expenses,
    int? budget,
    int totalExpenses,
  ) {
    if (expenses.isEmpty && budget == null) {
      return EmptyPreviewExpensesCard(
        onTap: () => open(context, eventDetails.event.id),
      );
    }

    return ExpensesPreviewCardContent(
      expenses: expenses,
      budget: budget,
      totalExpenses: totalExpenses,
      onTap: () => open(context, eventDetails.event.id),
    );
  }

  static void open(BuildContext context, int eventId) {
    final session = context.read<AuthBloc?>()?.state.authSession?.key;
    if (session == null) return;
    final event = context.read<EventDetailsBloc>();
    showModalBottomSheet(
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      context: context,
      builder: (_) {
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: event),
            BlocProvider(
              create: (context) => EventExpensesBloc(
                eventId: eventId,
                eventRepository: RepositoryProvider.of<EventRepository>(
                  context,
                ),
              ),
            ),
          ],
          child: ExpenseScope(
            session: session,
            child: ExpensesModal(session: session),
          ),
        );
      },
    );
  }
}
