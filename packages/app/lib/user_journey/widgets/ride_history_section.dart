import 'package:material_ui/material_ui.dart';

class RideHistorySection extends StatelessWidget {
  final String label;
  final bool first;
  const RideHistorySection(this.label, {super.key, required this.first});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(top: first ? 4 : 12, bottom: 10),
      child: LayoutBuilder(
        builder: (_, box) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .92),
              child: Semantics(
                header: true,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: c.onPrimaryContainer),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Divider(color: c.outlineVariant.withValues(alpha: .44)),
            ),
          ],
        ),
      ),
    );
  }
}
