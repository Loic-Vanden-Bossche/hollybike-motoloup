import 'package:hollybike/profile/rider/logbook.dart' show kilometers;
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_plan.dart';
import 'solo_trace.dart';

/// Both trip preparation and a destination chosen during a free ride send
/// exactly these options to the leg calculator.
class SoloRouteSettings extends StatelessWidget {
  const SoloRouteSettings({
    super.key,
    required this.options,
    required this.onChanged,
  });

  final SoloRouteOptions options;
  final ValueChanged<SoloRouteOptions>? onChanged;

  void _update({bool? winding, bool? avoidHighways, bool? avoidTolls}) {
    onChanged?.call(
      SoloRouteOptions(
        winding: winding ?? options.winding,
        avoidHighways: avoidHighways ?? options.avoidHighways,
        avoidTolls: avoidTolls ?? options.avoidTolls,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final gap = MediaQuery.textScalerOf(context).scale(13) > 18 ? 6.0 : 0.0;
    return Column(
      spacing: gap,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Profil de route', style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: gap,
          children: [
            for (final winding in [false, true])
              ChoiceChip(
                label: Text(winding ? 'Sinueux' : 'Rapide'),
                selected: options.winding == winding,
                onSelected: enabled
                    ? (selected) {
                        if (selected) _update(winding: winding);
                      }
                    : null,
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: gap,
          children: [
            FilterChip(
              label: const Text('Sans péage'),
              selected: options.avoidTolls,
              onSelected: enabled ? (v) => _update(avoidTolls: v) : null,
            ),
            FilterChip(
              label: const Text('Sans autoroute'),
              selected: options.avoidHighways,
              onSelected: enabled ? (v) => _update(avoidHighways: v) : null,
            ),
          ],
        ),
      ],
    );
  }
}

class SoloLoopChoices extends StatelessWidget {
  const SoloLoopChoices({
    super.key,
    required this.plans,
    required this.selected,
    required this.onSelect,
  });

  final List<SoloPlan> plans;
  final SoloPlan? selected;
  final ValueChanged<SoloPlan>? onSelect;

  String _summary(SoloPlan plan) {
    final target = plan.targetKm!;
    final delta = plan.meters - target * 1000;
    final amount = delta.abs() < 1000
        ? '${delta.abs()} m'
        : kilometers(delta.abs());
    final gap = delta == 0
        ? 'Objectif atteint'
        : '${delta < 0 ? '−' : '+'}$amount';
    return '${kilometers(plan.meters)} · ${soloDuration(plan.seconds)}\n$gap · Objectif $target km';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          plans.length == 1 ? 'Boucle proposée' : 'Comparer les boucles',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final plan in plans)
          RideSheetOption(
            title: 'Via ${plan.via}',
            subtitle: _summary(plan),
            selected: selected == plan,
            onTap: onSelect == null || plan == selected
                ? null
                : () => onSelect!(plan),
          ),
      ],
    );
  }
}
