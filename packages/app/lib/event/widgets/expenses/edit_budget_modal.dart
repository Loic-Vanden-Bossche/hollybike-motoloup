/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';

Future<bool?> confirmBudgetRemoval(BuildContext context) =>
    showGlassConfirmationDialog(
      context: context,
      title: 'Retirer le budget ?',
      message: 'La sortie n’aura plus de budget prévisionnel. Les dépenses enregistrées resteront disponibles.',
      confirmLabel: 'Retirer',
      destructiveConfirm: true,
    );

class EditBudgetModal extends StatefulWidget {
  final bool addMode;
  final int? budget;
  final VoidCallback? onRemove;

  final void Function(int budget) onBudgetChange;

  const EditBudgetModal({
    super.key,
    required this.onBudgetChange,
    this.addMode = false,
    this.budget,
    this.onRemove,
  });

  @override
  State<EditBudgetModal> createState() => _EditBudgetModalState();
}

class _EditBudgetModalState extends State<EditBudgetModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _budgetController;

  @override
  void initState() {
    super.initState();
    _budgetController = TextEditingController(text: _getDefaultBudget());
  }

  String _getDefaultBudget() {
    if (widget.addMode || widget.budget == null) {
      return '';
    }
    return editableEuros(widget.budget);
  }

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.addMode ? 'Ajouter un budget' : 'Modifier le budget';
    final confirmLabel = widget.addMode ? 'Ajouter' : 'Modifier';

    return Form(
      key: _formKey,
      child: RideSheetForm(
        title: label,
        icon: Icons.savings_outlined,
        footer: FilledButton.icon(
          onPressed: _onSubmit,
          icon: const Icon(Icons.check_rounded),
          label: Text(confirmLabel),
        ),
        children: [
          TextFormField(
            controller: _budgetController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _onSubmit(),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: buildGlassInputDecoration(context, labelText: 'Budget')
                .copyWith(
                  suffixText: '€',
                  hintText: '25,50',
                  prefixIcon: const Icon(Icons.payments_outlined),
                ),
            validator: (value) => euroCents(value) == null
                ? 'Indiquez un budget comme 25,50 €'
                : null,
          ),
          if (widget.onRemove case final remove?)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              icon: const Icon(Icons.remove_circle_outline_rounded),
              label: const Text('Retirer le budget'),
              onPressed: () async {
                FocusScope.of(context).unfocus();
                final confirmed = await confirmBudgetRemoval(context);
                if (confirmed != true || !context.mounted) return;
                remove();
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }

  void _onSubmit() {
    if (ModalRoute.isCurrentOf(context) != true ||
        !_formKey.currentState!.validate()) {
      return;
    }

    final budget = euroCents(_budgetController.text)!;

    widget.onBudgetChange(budget);
    Navigator.of(context).pop();
  }
}
