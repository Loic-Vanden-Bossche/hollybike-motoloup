import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

/// The same server is shown before sign-in and before requesting a reset link.
class AuthServerField extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;

  const AuthServerField({
    super.key,
    required this.controller,
    this.enabled = true,
  });

  @override
  State<AuthServerField> createState() => _AuthServerFieldState();
}

class _AuthServerFieldState extends State<AuthServerField> {
  final _field = GlobalKey<FormFieldState<String>>();
  late bool _editing = widget.controller.text.trim().isEmpty;

  void _confirm() {
    if (_field.currentState?.validate() != true) return;
    widget.controller.text = widget.controller.text.trim();
    setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_editing) {
      return TextFormField(
        key: _field,
        enabled: widget.enabled,
        controller: widget.controller,
        autofocus: _editing,
        keyboardType: TextInputType.url,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onEditingComplete: _confirm,
        validator: (value) => (value ?? '').trim().isEmpty
            ? 'Indiquez le serveur de votre club.'
            : null,
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Adresse du serveur',
          suffixIcon: IconButton(
            tooltip: 'Valider le serveur',
            onPressed: widget.enabled ? _confirm : null,
            icon: const Icon(Icons.check_rounded),
          ),
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Serveur',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            Text(
              widget.controller.text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimary,
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: widget.enabled
              ? () => setState(() => _editing = true)
              : null,
          child: const Text('Modifier'),
        ),
      ],
    );
  }
}
