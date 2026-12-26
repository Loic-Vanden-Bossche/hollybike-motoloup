/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/widgets/expenses/currency_input.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_dialog.dart';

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
    return CurrencyInputFormatter.defaultFormat(widget.budget!.toString());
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

    return GlassDialog(
      title: label,
      onClose: () => Navigator.of(context).pop(),
      body: Form(
        key: _formKey,
        child: TextFormField(
          controller: _budgetController,
          keyboardType: TextInputType.number,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            CurrencyInputFormatter(),
          ],
          decoration: buildGlassInputDecoration(context, labelText: 'Budget'),
          validator: (value) {
            if (CurrencyInputFormatter.cents(value) == null) {
              return 'Veuillez entrer un budget';
            }
            return null;
          },
        ),
      ),
      actions: [
        if (widget.onRemove case final remove?)
          TextButton(
            onPressed: () {
              remove();
              Navigator.of(context).pop();
            },
            child: const Text('Retirer le budget'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _onSubmit, child: Text(confirmLabel)),
      ],
    );
  }

  void _onSubmit() {
    if (!_formKey.currentState!.validate()) return;

    final budget = int.parse(
      _budgetController.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );

    widget.onBudgetChange(budget);
    Navigator.of(context).pop();
  }
}
