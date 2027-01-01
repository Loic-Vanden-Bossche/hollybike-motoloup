import 'package:flutter/services.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:material_ui/material_ui.dart';

class ExpenseBalance extends StatelessWidget {
  final ExpenseStatement data;
  final bool personalOnly;
  const ExpenseBalance({
    super.key,
    required this.data,
    this.personalOnly = false,
  });

  // A retry can fail before the next frame attaches the FutureBuilder.
  static Future<ExpenseStatement?> load(
    EventRepository repository,
    int eventId, {
    required SessionKey session,
  }) async {
    try {
      return await repository.expenseStatement(eventId, session: session);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final net = data.net;
    final personal = data.myTransfers;
    final myName = data.members[data.me];
    final group = !personalOnly && data.manager && data.transfers.isNotEmpty;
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

    final content = Container(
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
            data.balanceLabel,
            style: TextStyle(color: accent, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          if (data.entries.isEmpty && net == 0)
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
            ExpenseShares(paid: data.paid, share: data.share),
            if (myName != null &&
                myName.trim().isNotEmpty &&
                personal.any((p) => p.to == data.me))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _CopyButton(
                  key: ValueKey(myName),
                  icon: Icons.person_outline_rounded,
                  label: 'Copier mon nom',
                  value: myName,
                  feedback: 'Nom copié',
                ),
              ),
          ],
          if (data.payments.any(
            (p) =>
                p['received'] == null &&
                (p['from'] == data.me || p['to'] == data.me),
          ))
            const Text(
              'Envoi en attente de confirmation. Les propositions en tiennent compte.',
            ),
          if (personal.isNotEmpty) ...[
            for (final p in personal) ...[
              const Divider(height: 24),
              row(
                p.from == data.me
                    ? 'À ${data.name(p.to)}'
                    : 'De ${data.name(p.from)}',
                p.amount,
                icon: p.from == data.me
                    ? Icons.north_east_rounded
                    : Icons.south_west_rounded,
              ),
              Wrap(
                key: ValueKey(p),
                spacing: 8,
                children: [
                  _CopyButton(
                    icon: Icons.copy_rounded,
                    label: 'Copier le montant',
                    // Keep both cents, without a currency sign or thousands separator.
                    value:
                        '${p.amount ~/ 100},${(p.amount % 100).toString().padLeft(2, '0')}',
                    feedback: 'Montant copié',
                  ),
                  if (p.from == data.me)
                    if (data.members[p.to] case final recipient?
                        when recipient.trim().isNotEmpty)
                      _CopyButton(
                        icon: Icons.person_outline_rounded,
                        label: 'Copier le destinataire',
                        value: recipient,
                        feedback: 'Destinataire copié',
                      ),
                ],
              ),
            ],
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
          if (group)
            ExpansionTile(
              title: Text('Virements du groupe · ${data.transfers.length}'),
              tilePadding: EdgeInsets.zero,
              children: [
                for (final p in data.transfers)
                  row('${data.name(p.from)} → ${data.name(p.to)}', p.amount),
              ],
            ),
          if (personal.isNotEmpty || group) ...[
            const SizedBox(height: 6),
            Text(
              'Propositions après compensation. Les virements se font en dehors de HollyBike.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
    if (duration == Duration.zero) return content;
    return AnimatedSize(
      duration: duration,
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}

class ExpenseShares extends StatelessWidget {
  final int paid, share;
  const ExpenseShares({super.key, required this.paid, required this.share});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 24,
      runSpacing: 8,
      children: [
        for (final (label, amount) in [('Avancé', paid), ('Ma part', share)])
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              Text(formatEventMoney(amount), style: theme.textTheme.titleSmall),
            ],
          ),
      ],
    );
  }
}

class _CopyButton extends StatefulWidget {
  final IconData icon;
  final String label, value, feedback;

  const _CopyButton({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.feedback,
  });

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  String? _feedback;

  Future<void> _copy() async {
    String result;
    try {
      await Clipboard.setData(ClipboardData(text: widget.value));
      result = widget.feedback;
    } catch (_) {
      result = 'Copie impossible. Réessayez.';
    }
    if (mounted) setState(() => _feedback = result);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        onPressed: _copy,
        icon: Icon(widget.icon, size: 18),
        label: Text(widget.label),
      ),
      if (_feedback != null)
        Semantics(
          liveRegion: true,
          child: Text(_feedback!, style: Theme.of(context).textTheme.bodySmall),
        ),
    ],
  );
}
