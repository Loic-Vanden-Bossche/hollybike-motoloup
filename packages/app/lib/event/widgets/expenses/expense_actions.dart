/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_bloc.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_photo_dialog.dart';

import '../../bloc/event_expenses_bloc/event_expenses_event.dart';
import 'expenses_image_picker_modal.dart';

enum ExpenseAction { edit, delete, addProof, seeProof }

class ExpenseActions extends StatelessWidget {
  final EventExpense expense;
  final VoidCallback? onEdit;

  const ExpenseActions({
    super.key,
    required this.expense,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPopupMenuButton<ExpenseAction>(
      tooltip: 'Actions de la dépense · ${expense.name}',
      onSelected: (value) => _onSelected(context, value),
      itemBuilder: (context) {
        return _buildExpenseActions(context, expense);
      },
    );
  }

  List<PopupMenuItem<ExpenseAction>> _buildExpenseActions(
    BuildContext context,
    EventExpense expense,
  ) {
    final actions = <PopupMenuItem<ExpenseAction>>[
      if (onEdit != null)
        glassPopupMenuItem(
          value: ExpenseAction.edit,
          icon: Icons.edit_outlined,
          label: 'Modifier la dépense',
        ),
    ];

    if (expense.proof != null) {
      actions.add(
        glassPopupMenuItem(
          value: ExpenseAction.seeProof,
          icon: Icons.photo_album_rounded,
          label: 'Voir le justificatif',
        ),
      );
    }

    actions.addAll([
      glassPopupMenuItem(
        value: ExpenseAction.addProof,
        icon: Icons.photo_album_rounded,
        label: expense.proof == null
            ? 'Ajouter un justificatif'
            : 'Modifier le justificatif',
      ),
      glassPopupMenuItem(
        value: ExpenseAction.delete,
        color: Theme.of(context).colorScheme.error,
        icon: Icons.delete,
        label: 'Supprimer',
      ),
    ]);

    return actions;
  }

  void _onSelected(BuildContext context, ExpenseAction value) {
    switch (value) {
      case ExpenseAction.edit:
        onEdit?.call();
        break;
      case ExpenseAction.delete:
        _onDelete(context);
        break;
      case ExpenseAction.addProof:
        _onAddProof(context);
        break;
      case ExpenseAction.seeProof:
        _onSeeProof(context);
        break;
    }
  }

  Future<void> _onDelete(BuildContext context) async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Supprimer la dépense ?',
      message:
          '« ${expense.name} » sera retirée du budget et les remboursements seront recalculés.',
      confirmLabel: 'Supprimer',
      destructiveConfirm: true,
    );
    if (confirmed == true && context.mounted) {
      context.read<EventExpensesBloc>().add(
        DeleteExpense(expenseId: expense.id),
      );
    }
  }

  void _onAddProof(BuildContext context) {
    final bloc = context.read<EventExpensesBloc>();
    showPhotoSheet<void>(
      context,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: ExpensesImagePickerModal(
          expenseId: expense.id,
          isEditingExpense: expense.proof != null,
        ),
      ),
    );
  }

  void _onSeeProof(BuildContext context) {
    if (expense.proof == null) {
      return;
    }

    showDialog<void>(
      context: context,
      builder: (_) => RidePhotoDialog(
        image: NetworkImage(expense.proof!),
        title: 'Justificatif',
      ),
    );
  }
}
