import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';

import 'add_expense_modal.dart';
import 'expense_balance.dart';

import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

Future<void> openRepayments(BuildContext context, int event, {String? day}) =>
    openClubPage(context, (api) {
      final path = '/events/$event/expenses';
      return ClubPage(
        title: 'Mes remboursements',
        conflict: 'Le solde a changé. Vérifiez les derniers envois.',
        request: ([change]) => change?['action'] == 'reload'
            ? api.at('$path/balance')()
            : api.at(change == null ? '$path/balance' : '$path/payments')(
                change,
              ),
        content: (data, send) => Repayments(
          data: ExpenseStatement.fromJson(data),
          send: send,
          day: day,
          event: event,
        ),
      );
    });

class Repayments extends StatelessWidget {
  final ExpenseStatement data;
  final ClubSubmit send;
  final String? day;
  final int? event;
  const Repayments({
    super.key,
    required this.data,
    required this.send,
    this.day,
    this.event,
  });

  String date(int t) =>
      DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(t));

  Future<void> _record(BuildContext context, Repayment transfer) async {
    final cents = await showRideSheet<({int amount, int at})>(
      context: context,
      builder: (context) =>
          _TransferForm(name: data.name(transfer.to), maximum: transfer.amount),
    );
    if (cents != null && context.mounted) {
      await send({
        'action': 'send',
        'to': transfer.to,
        'amount': cents.amount,
        'at': cents.at,
        'requestId':
            'android-${data.me}-${DateTime.now().microsecondsSinceEpoch}',
      });
    }
  }

  Future<void> _confirm(BuildContext context, JsonMap p, bool receive) async {
    final amount = formatEventMoney(p['amount']);
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: receive ? 'Confirmer la réception' : 'Annuler la déclaration',
      message: receive
          ? 'Avez-vous reçu $amount de ${data.name(p['from'])} ? Une fois validé, ce règlement restera dans votre historique.'
          : 'Supprimer la déclaration de $amount à ${data.name(p['to'])} ? Cette action ne peut pas annuler un virement bancaire.',
      confirmLabel: receive ? 'J’ai reçu le règlement' : 'Annuler cet envoi',
      cancelLabel: receive ? 'Annuler' : 'Garder la déclaration',
      destructiveConfirm: !receive,
    );
    if (ok == true && context.mounted) {
      await send({'action': receive ? 'receive' : 'cancel', 'id': p['id']});
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = data.me;
    final mine = data.payments.where((p) => p['from'] == me || p['to'] == me);
    final waiting = mine.where((p) => p['received'] == null);
    final done = mine.where((p) => p['received'] != null);
    final scheme = Theme.of(context).colorScheme;
    String label(JsonMap p) => p['from'] == me
        ? 'À ${data.name(p['to'])}'
        : 'De ${data.name(p['from'])}';
    return ClubList(
      children: [
        ClubCard(
          data.balanceLabel,
          icon: Icons.account_balance_wallet_outlined,
          highlighted: true,
          children: [
            Text(
              formatEventMoney(data.net.abs()),
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            ExpenseShares(paid: data.paid, share: data.share),
            Text(
              'Le solde change lorsque le destinataire confirme la réception du paiement.',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
        if (data.manager && event != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.add_card_rounded),
            label: const Text('Ajouter une dépense'),
            onPressed: () async {
              final repository = context.read<EventRepository>();
              final saved = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => AddExpenseModal(
                    statement: data,
                    day: day,
                    save: (draft) => repository.saveExpense(event!, draft),
                  ),
                ),
              );
              if (saved == true && context.mounted) {
                await send({'action': 'reload'});
              }
            },
          ),
        for (final p in waiting)
          ClubCard(
            'Envoyé · ${formatEventMoney(p['amount'])}',
            icon: Icons.schedule_rounded,
            children: [
              Text('${label(p)} · ${date(p['at'])}'),
              if (p['to'] == me)
                FilledButton(
                  onPressed: () => _confirm(context, p, true),
                  child: const Text('Confirmer la réception'),
                )
              else ...[
                const Text('En attente de confirmation du destinataire.'),
                TextButton(
                  onPressed: () => _confirm(context, p, false),
                  child: const Text('Annuler la déclaration'),
                ),
              ],
            ],
          ),
        for (final t in data.myTransfers)
          ClubCard(
            t.from == me ? 'À envoyer' : 'À recevoir',
            icon: t.from == me ? Icons.north_east : Icons.south_west,
            children: [
              Text(
                '${t.from == me ? data.name(t.to) : data.name(t.from)} · ${formatEventMoney(t.amount)}',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: scheme.secondary),
              ),
              if (waiting.isNotEmpty)
                const Text(
                  'Les envois en attente sont déjà déduits de cette proposition.',
                ),
              if (t.from == me && data.active.contains(t.to))
                FilledButton(
                  onPressed: () => _record(context, t),
                  child: const Text('Déclarer un envoi'),
                ),
            ],
          ),
        if (done.isNotEmpty)
          ClubCard(
            'Règlements confirmés',
            icon: Icons.done_all_rounded,
            children: [
              for (final p in done)
                Text(
                  '${label(p)} · ${formatEventMoney(p['amount'])}\nReçu le ${date(p['received'])} · envoi du ${date(p['at'])}${data.myTransfers.any((t) => t.from == p['from'] && t.to == p['to']) ? ' · Partiel' : ''}',
                ),
            ],
          ),
        if (data.entries.isNotEmpty)
          ClubCard(
            'Mes dépenses',
            icon: Icons.receipt_long_rounded,
            children: [
              for (final (i, e) in data.entries.indexed) ...[
                if (i > 0) const Divider(height: 1),
                Text(e.name, style: Theme.of(context).textTheme.titleSmall),
                ExpenseShares(paid: e.paid, share: e.share),
              ],
            ],
          ),
      ],
    );
  }
}

class _TransferForm extends StatefulWidget {
  final String name;
  final int maximum;
  const _TransferForm({required this.name, required this.maximum});
  @override
  State<_TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<_TransferForm> {
  late final amount = TextEditingController(
    text: editableEuros(widget.maximum),
  );
  DateTime day = DateTime.now();
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cents = euroCents(amount.text) ?? 0;
    final valid = cents > 0 && cents <= widget.maximum;
    final theme = Theme.of(context);
    final remaining = widget.maximum - cents;
    final limit = formatEventMoney(widget.maximum);
    return RideSheetForm(
      title: 'Déclarer un envoi',
      subtitle: 'À ${widget.name} · $limit à envoyer',
      icon: Icons.north_east_rounded,
      footer: FilledButton(
        onPressed: !valid
            ? null
            : () {
                if (ModalRoute.isCurrentOf(context) == true) {
                  Navigator.pop(context, (
                    amount: cents,
                    at: day.millisecondsSinceEpoch,
                  ));
                }
              },
        child: const Text('Confirmer l’envoi', textAlign: TextAlign.center),
      ),
      children: [
        TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Montant envoyé',
            suffixText: '€',
            prefixIcon: const Icon(Icons.payments_outlined),
            errorText: valid
                ? null
                : cents > widget.maximum
                ? 'Le montant ne peut pas dépasser $limit.'
                : 'Saisissez un montant positif avec deux décimales au maximum.',
          ),
        ),
        GlassPickerField(
          labelText: 'Date du paiement',
          text: DateFormat('dd/MM/yyyy').format(day),
          icon: Icons.calendar_today_outlined,
          onTap: () async {
            final selected = await showDatePicker(
              context: context,
              initialDate: day,
              firstDate: DateTime(2000),
              lastDate: DateTime.now(),
            );
            if (mounted && selected != null) setState(() => day = selected);
          },
        ),
        if (valid)
          Semantics(
            liveRegion: true,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: theme.colorScheme.secondaryContainer,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  const Text('Reste à envoyer'),
                  Text(
                    formatEventMoney(remaining),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Text(
          'Déclarez uniquement un paiement déjà effectué. HollyBike ne transfère pas d’argent.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
      ],
    );
  }
}
