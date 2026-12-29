import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/services/event/event_repository.dart';

import 'add_expense_modal.dart';

import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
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
    final cents = await showModalBottomSheet<({int amount, int at})>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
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
            Text(
              'Avancé · ${formatEventMoney(data.paid)}     Ma part · ${formatEventMoney(data.share)}',
            ),
            const Text(
              'Les virements se font en dehors de HollyBike. Seuls les montants reçus et confirmés modifient le solde.',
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
              for (final e in data.entries)
                Text(
                  '${e.name}\nAvancé · ${formatEventMoney(e.paid)}     Ma part · ${formatEventMoney(e.share)}',
                ),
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(
              'Déclarer un envoi',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              'À ${widget.name} · ${formatEventMoney(widget.maximum)} à envoyer',
            ),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration:
                  buildGlassInputDecoration(
                    context,
                    labelText: 'Montant envoyé',
                  ).copyWith(
                    suffixText: '€',
                    errorText: valid ? null : 'Saisissez un montant positif dans la limite indiquée.',
                  ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(DateFormat('dd/MM/yyyy').format(day)),
              onPressed: () async {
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
              Text(
                'Après cet envoi · ${formatEventMoney(widget.maximum - cents)} à envoyer',
              ),
            const Text(
              'Déclarez seulement un paiement déjà effectué en dehors de HollyBike.',
            ),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () => Navigator.pop(context, (
                      amount: cents,
                      at: day.millisecondsSinceEpoch,
                    )),
              child: const Text('Confirmer l’envoi'),
            ),
          ],
        ),
      ),
    );
  }
}
