import 'package:material_ui/material_ui.dart';

List<(String, bool)> _rules(String value) => [
  ('8 caractères min.', value.length >= 8),
  ('1 majuscule', value != value.toLowerCase()),
  ('1 minuscule', value != value.toUpperCase()),
  ('1 chiffre', value.contains(RegExp(r'\d'))),
];

bool validPassword(String value) => _rules(value).every((rule) => rule.$2);

class PasswordRequirements extends StatelessWidget {
  const PasswordRequirements({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final paired =
            width >= 300 * MediaQuery.textScalerOf(context).scale(13) / 13;
        return Wrap(
          runSpacing: 8,
          children: [
            for (final (label, valid) in _rules(password))
              SizedBox(
                width: paired ? width / 2 : width,
                child: Row(
                  children: [
                    Icon(
                      valid
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                      color: valid
                          ? scheme.secondary
                          : scheme.onPrimaryContainer,
                      semanticLabel: valid ? 'Validé' : 'Requis',
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: valid
                              ? scheme.secondary
                              : scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
