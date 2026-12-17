import 'package:material_ui/material_ui.dart';

import 'glass_input_decoration.dart';

class GlassPickerField extends StatelessWidget {
  final String text;
  final String labelText;
  final IconData icon;
  final VoidCallback onTap;
  final double height;
  final double width;

  const GlassPickerField({
    super.key,
    required this.text,
    required this.labelText,
    required this.icon,
    required this.onTap,
    this.height = 56,
    this.width = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: SizedBox(
              width: width,
              child: InputDecorator(
                decoration: buildGlassInputDecoration(
                  context,
                  labelText: labelText,
                  suffixIcon: Icon(
                    icon,
                    color: scheme.onPrimary.withValues(alpha: .78),
                    size: 18,
                  ),
                ),
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: scheme.onPrimary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
