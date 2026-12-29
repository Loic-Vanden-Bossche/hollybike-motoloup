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
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text('Avancé · ${formatEventMoney(data.paid)}'),
                Text('Ma part · ${formatEventMoney(data.share)}'),
              ],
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
              _CopyTransfer(
                key: ValueKey(p),
                transfer: p,
                recipient: data.members[p.to],
                incoming: p.to == data.me,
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

class _CopyTransfer extends StatefulWidget {
  final Repayment transfer;
  final String? recipient;
  final bool incoming;

  const _CopyTransfer({
    super.key,
    required this.transfer,
    required this.recipient,
    required this.incoming,
  });

  @override
  State<_CopyTransfer> createState() => _CopyTransferState();
}

class _CopyTransferState extends State<_CopyTransfer> {
  String? _feedback;

  Future<void> _copy(String text, String success) async {
    String result;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      result = success;
    } catch (_) {
      result = 'Copie impossible. Réessayez.';
    }
    if (mounted) setState(() => _feedback = result);
  }

  @override
  Widget build(BuildContext context) {
    final cents = widget.transfer.amount;
    final recipient = widget.recipient;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copier le montant'),
              // Keep both cents, without a currency sign or thousands separator.
              onPressed: () => _copy(
                '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}',
                'Montant copié',
              ),
            ),
            if (recipient != null && recipient.trim().isNotEmpty)
              TextButton.icon(
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: Text(
                  widget.incoming ? 'Copier mon nom' : 'Copier le destinataire',
                ),
                onPressed: () => _copy(recipient, 'Destinataire copié'),
              ),
          ],
        ),
        if (_feedback != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _feedback!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
