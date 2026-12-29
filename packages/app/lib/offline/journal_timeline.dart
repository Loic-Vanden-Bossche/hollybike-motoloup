import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Actual timestamps on either side of a pause or lost GPS signal, in ms.
typedef JournalGap = (int, int);

class JournalTimeline extends StatelessWidget {
  final List<JournalGap> gaps;
  final bool compact;
  const JournalTimeline({super.key, required this.gaps, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (gaps.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final time = DateFormat('dd/MM · HH:mm');
    String stamp(int ms) =>
        time.format(DateTime.fromMillisecondsSinceEpoch(ms));
    String range(JournalGap gap) => '${stamp(gap.$1)} → ${stamp(gap.$2)}';
    final label =
        '${gaps.length} interruption${gaps.length == 1 ? '' : 's'} GPS';
    void details() {
      showRideSheet<void>(
        context: context,
        builder: (context) => ListView.builder(
          shrinkWrap: true,
          itemCount: gaps.length + 1,
          itemBuilder: (_, i) => i == 0
              ? RideSheetHeader(
                  title: label,
                  subtitle: 'Le tracé s’arrête au dernier point connu et reprend au suivant.',
                  icon: Icons.timeline_rounded,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(range(gaps[i - 1])),
                ),
        ),
      );
    }

    if (compact) {
      return TextButton.icon(
        onPressed: details,
        icon: const Icon(Icons.timeline_rounded),
        label: Text(label),
      );
    }
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.tertiary,
          ),
        ),
        for (final gap in gaps.take(2))
          Text(range(gap), style: theme.textTheme.bodySmall),
        if (gaps.length > 2)
          TextButton(
            onPressed: details,
            child: const Text('Voir les interruptions'),
          ),
      ],
    );
  }
}
