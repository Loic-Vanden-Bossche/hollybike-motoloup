import 'repayments.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_bloc.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_event.dart';
import 'package:hollybike/event/bloc/event_details_bloc/event_details_state.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_state.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import 'add_expense_modal.dart';
import 'budget_progress.dart';
import 'expense_balance.dart';
import 'expense_card.dart';
import 'expense_scope.dart';
import 'expenses_modal_header.dart';

class ExpensesModal extends StatefulWidget {
  final SessionKey session;
  const ExpensesModal({super.key, required this.session});

  @override
  State<ExpensesModal> createState() => _ExpensesModalState();
}

class _ExpensesModalState extends State<ExpensesModal> {
  late final bloc = context.read<EventExpensesBloc>();
  late Future<ExpenseStatement?> _statement = _load();

  Future<ExpenseStatement?> _load() => ExpenseBalance.load(
    bloc.eventRepository,
    bloc.eventId,
    session: widget.session,
  );

  void _reloadStatement() {
    final updated = _load();
    setState(() {
      _statement = updated;
    });
  }

  Future<void> _refresh() async {
    context.read<EventDetailsBloc>().add(LoadEventDetails());
    _reloadStatement();
    await _statement;
  }

  Future<void> _edit(
    ExpenseStatement statement, [
    EventExpense? expense,
  ]) async {
    final session = widget.session;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ExpenseScope(
          session: session,
          child: AddExpenseModal(
            statement: statement,
            expense: expense,
            save: (draft) => bloc.eventRepository.saveExpense(
              bloc.eventId,
              draft,
              id: expense?.id,
            ),
          ),
        ),
      ),
    );
    if (saved == true && mounted) {
      _reloadStatement();
      Toast.showSuccessToast(
        context,
        expense == null ? 'Dépense ajoutée.' : 'Dépense modifiée.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BlocListener<EventExpensesBloc, EventExpensesState>(
      listener: (context, state) {
        if (state is EventExpensesOperationSuccess) {
          _reloadStatement();
          Toast.showSuccessToast(context, state.successMessage);
        }
        if (state is EventExpensesOperationFailure) {
          Toast.showErrorToast(context, state.errorMessage);
        }
      },
      child: FractionallySizedBox(
        heightFactor: .9,
        child: Material(
          color: scheme.primaryContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BlocBuilder<EventDetailsBloc, EventDetailsState>(
                builder: (context, state) {
                  final details = state.eventDetails;
                  final expenses = details?.expenses;
                  return FutureBuilder<ExpenseStatement?>(
                    future: _statement,
                    builder: (context, snapshot) {
                      final loading =
                          snapshot.connectionState != ConnectionState.done;
                      final caller = details?.callerParticipation?.userId;
                      final statement =
                          loading ||
                              (caller != null && snapshot.data?.me != caller)
                          ? null
                          : snapshot.data;
                      final canEdit = statement != null && statement.manager;
                      return Column(
                        children: [
                          const SizedBox(height: 12),
                          Container(
                            height: 4,
                            width: 44,
                            decoration: BoxDecoration(
                              color: scheme.onPrimaryContainer.withValues(
                                alpha: .4,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (expenses != null && details != null)
                            ExpensesModalHeader(
                              budget: details.event.budget,
                              eventName: details.event.name,
                              expenses: expenses,
                              onAdd: canEdit ? () => _edit(statement) : null,
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Mes remboursements',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(Icons.close),
                                  tooltip: 'Fermer',
                                ),
                              ],
                            ),
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _refresh,
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 24,
                                ),
                                children: [
                                  ContentReveal(
                                    ready: !loading,
                                    resize: true,
                                    child: loading
                                        ? const LinearProgressIndicator()
                                        : statement == null
                                        ? OutlinedButton.icon(
                                            onPressed: _refresh,
                                            icon: const Icon(Icons.refresh),
                                            label: const Text(
                                              'Bilan indisponible · Réessayer',
                                            ),
                                          )
                                        : ExpenseBalance(data: statement),
                                  ),
                                  if (!loading && statement?.tracking == true)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.payments_outlined),
                                      onPressed: () async {
                                        await openRepayments(
                                          context,
                                          bloc.eventId,
                                        );
                                        if (mounted) _reloadStatement();
                                      },
                                      label: const Text(
                                        'Suivre mes remboursements',
                                      ),
                                    ),
                                  if (expenses != null && details != null) ...[
                                    const SizedBox(height: 20),
                                    BudgetProgress(
                                      expenses: expenses,
                                      budget: details.event.budget,
                                      totalExpenses: details.totalExpense ?? 0,
                                      animateStart: false,
                                    ),
                                    const SizedBox(height: 16),
                                    if (expenses.isEmpty)
                                      const Text(
                                        'Ajoutez votre première dépense pour commencer.',
                                      ),
                                    for (final expense in expenses)
                                      ExpenseCard(
                                        key: ValueKey(expense.id),
                                        expense: expense,
                                        statement: statement,
                                        onEdit: canEdit
                                            ? () => _edit(statement, expense)
                                            : null,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
