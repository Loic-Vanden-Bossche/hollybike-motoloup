/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_event.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/widgets/expenses/edit_budget_modal.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';

enum ExpensesModalAction { editBudget, addBudget, downloadCSV, removeBudget }

class ExpensesModalHeader extends StatelessWidget {
  final VoidCallback? onAdd;
  final int? budget;
  final List<EventExpense> expenses;
  final String eventName;

  const ExpensesModalHeader({
    super.key,
    this.budget,
    required this.onAdd,
    required this.expenses,
    required this.eventName,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Options menu
        GlassPopupMenuButton<ExpensesModalAction>(
          icon: const GlassPopupMenuTriggerIcon(icon: Icons.tune_rounded),
          onSelected: (value) {
            _onModalActionSelected(context, value, budget, eventName);
          },
          itemBuilder: (context) {
            return _buildBudgetActions(context, scheme, budget, expenses);
          },
        ),
        Expanded(
          child: Text(
            'Dépenses',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        TextButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Ajouter'),
        ),
      ],
    );
  }

  void _onModalActionSelected(
    BuildContext context,
    ExpensesModalAction action,
    int? budget,
    String eventName,
  ) {
    switch (action) {
      case ExpensesModalAction.addBudget:
        showDialog(
          context: context,
          builder: (_) {
            return EditBudgetModal(
              onBudgetChange: (budget) {
                context.read<EventExpensesBloc>().add(
                  EditBudget(budget: budget, successMessage: 'Budget ajouté.'),
                );
              },
              addMode: true,
            );
          },
        );
        break;
      case ExpensesModalAction.removeBudget:
        context.read<EventExpensesBloc>().add(
          EditBudget(budget: null, successMessage: 'Budget supprimé.'),
        );
        break;
      case ExpensesModalAction.editBudget:
        showDialog(
          context: context,
          builder: (_) {
            return EditBudgetModal(
              budget: budget,
              onBudgetChange: (budget) {
                context.read<EventExpensesBloc>().add(
                  EditBudget(budget: budget, successMessage: 'Budget modifié.'),
                );
              },
            );
          },
        );
        break;
      case ExpensesModalAction.downloadCSV:
        context.read<EventExpensesBloc>().add(DownloadReport());
        break;
    }
  }

  List<PopupMenuItem<ExpensesModalAction>> _buildBudgetActions(
    BuildContext context,
    ColorScheme scheme,
    int? budget,
    List<EventExpense> expenses,
  ) {
    final hasBudget = budget != null;

    final actions = <PopupMenuItem<ExpensesModalAction>>[
      hasBudget
          ? glassPopupMenuItem(
              value: ExpensesModalAction.editBudget,
              icon: Icons.edit_outlined,
              label: 'Modifier le budget',
            )
          : glassPopupMenuItem(
              value: ExpensesModalAction.addBudget,
              icon: Icons.savings_outlined,
              label: 'Ajouter un budget',
            ),
    ];

    if (hasBudget) {
      actions.add(
        glassPopupMenuItem(
          value: ExpensesModalAction.removeBudget,
          icon: Icons.remove_circle_outline_rounded,
          label: 'Supprimer le budget',
          color: scheme.error,
        ),
      );
    }

    if (expenses.isNotEmpty) {
      actions.add(
        glassPopupMenuItem(
          value: ExpensesModalAction.downloadCSV,
          icon: Icons.download_outlined,
          label: 'Télécharger le CSV',
        ),
      );
    }

    return actions;
  }
}
