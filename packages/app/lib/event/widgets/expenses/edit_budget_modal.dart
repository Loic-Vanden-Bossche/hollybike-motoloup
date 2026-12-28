/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/euros.dart';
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

    return GlassDialog(
      title: label,
      onClose: () => Navigator.of(context).pop(),
      body: Form(
        key: _formKey,
        child: TextFormField(
          controller: _budgetController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: buildGlassInputDecoration(
            context,
            labelText: 'Budget',
          ).copyWith(suffixText: '€', hintText: '25,50'),
          validator: (value) {
            if (euroCents(value) == null) {
              return 'Indiquez un budget comme 25,50 €';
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

    final budget = euroCents(_budgetController.text)!;

    widget.onBudgetChange(budget);
    Navigator.of(context).pop();
  }
}
