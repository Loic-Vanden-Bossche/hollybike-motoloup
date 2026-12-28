import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The crossing strip of the badge is repeated on each roadbook cover.
class ClubDateBand extends StatelessWidget {
  const ClubDateBand(this.date, {super.key, this.showYear = false});

  final DateTime date;
  final bool showYear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = date.toLocal();
    final day = DateFormat(showYear ? 'EEE d MMM y' : 'EEE d MMM', 'fr_FR');
    final hour = DateFormat("H 'h' mm", 'fr_FR');
    const ink = Color(0xff101112);
    final accent = theme.colorScheme.secondaryFixed;
    final legible =
        (accent.computeLuminance() + .05) / (ink.computeLuminance() + .05) >=
        4.5;
    final type = theme.textTheme.titleMedium!.copyWith(
      color: Colors.white,
      letterSpacing: .3,
      height: 1.24,
    );
    const rule = BorderSide(color: Colors.white);
    const lines = BoxDecoration(
      border: Border(top: rule, bottom: rule),
    );
    return ColoredBox(
      color: ink,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: lines,
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Container(
          decoration: lines,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            children: [
              Text(day.format(local).toUpperCase(), style: type),
              Text(
                hour.format(local),
                style: legible ? type.copyWith(color: accent) : type,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
