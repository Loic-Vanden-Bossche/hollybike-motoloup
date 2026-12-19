import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:material_ui/material_ui.dart';

class ExpenseBalance extends StatelessWidget {
  final ExpenseStatement data;
  const ExpenseBalance({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final net = data.paid - data.share;
    final personal = data.transfers.where(
      (p) => p.from == data.me || p.to == data.me,
    );
    final accent = net < 0 ? scheme.onPrimary : scheme.secondary;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);

    Widget row(String label, int amount, {IconData? icon}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 19, color: accent),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              formatEventMoney(amount),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    return AnimatedSize(
      duration: duration,
      alignment: Alignment.topCenter,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              scheme.secondary.withValues(alpha: .13),
              scheme.primaryContainer,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.secondary.withValues(alpha: .3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              net > 0
                  ? 'À recevoir'
                  : net < 0
                  ? 'À rembourser'
                  : data.entries.isEmpty
                  ? 'Mon bilan'
                  : 'Comptes équilibrés',
              style: TextStyle(color: accent, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            if (data.entries.isEmpty)
              const Text('Aucune dépense ne vous concerne pour le moment.')
            else ...[
              AnimatedSwitcher(
                duration: duration,
                child: Align(
                  key: ValueKey(net),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatEventMoney(net.abs()),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  Text('Avancé · ${formatEventMoney(data.paid)}'),
                  Text('Ma part · ${formatEventMoney(data.share)}'),
                ],
              ),
            ],
            if (personal.isNotEmpty) ...[
              const Divider(height: 24),
              for (final p in personal)
                row(
                  p.from == data.me
                      ? 'À ${data.name(p.to)}'
                      : 'De ${data.name(p.from)}',
                  p.amount,
                  icon: p.from == data.me
                      ? Icons.north_east_rounded
                      : Icons.south_west_rounded,
                ),
            ],
            if (data.entries.isNotEmpty)
              ExpansionTile(
                title: const Text('Mes dépenses'),
                tilePadding: EdgeInsets.zero,
                children: [
                  for (final item in data.entries)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (item.paid != 0) row('Avancé', item.paid),
                        row('Ma part', item.share),
                        const SizedBox(height: 8),
                      ],
                    ),
                ],
              ),
            if (data.manager && data.transfers.isNotEmpty)
              ExpansionTile(
                title: Text('Virements du groupe · ${data.transfers.length}'),
                tilePadding: EdgeInsets.zero,
                children: [
                  for (final p in data.transfers)
                    row('${data.name(p.from)} → ${data.name(p.to)}', p.amount),
                ],
              ),
            if (data.transfers.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Propositions après compensation. Les virements se font en dehors de HollyBike.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
