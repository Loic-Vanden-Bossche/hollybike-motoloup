import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/event/widgets/expenses/expense_actions.dart';
import 'package:material_ui/material_ui.dart';

class ExpenseCard extends StatelessWidget {
  final EventExpense expense;
  final ExpenseStatement? statement;
  final VoidCallback? onEdit;

  const ExpenseCard({
    super.key,
    required this.expense,
    required this.statement,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final split = expense.split;
    final mode = split?.mode ?? SplitMode.budget;
    final payer = split?.payer;
    final caption = TextStyle(color: scheme.onPrimaryContainer, fontSize: 13);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: scheme.primary.withValues(alpha: .55),
        border: Border.all(color: scheme.onPrimary.withValues(alpha: .09)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onEdit,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Text(
                          expense.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          formatEventMoney(expense.amount),
                          style: TextStyle(
                            color: scheme.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        mode.label,
                        if (split != null && split.shares.length > 1)
                          '${split.shares.length} personnes',
                      ].join(' · '),
                      style: caption,
                    ),
                    if (payer != null && statement != null)
                      Text(
                        'Payé par ${statement!.name(payer)}',
                        style: caption,
                      ),
                    if (expense.proof != null)
                      Row(
                        children: [
                          Icon(
                            Icons.receipt_long_rounded,
                            size: 16,
                            color: scheme.secondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text('Justificatif joint', style: caption),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          ExpenseActions(expense: expense, onEdit: onEdit),
        ],
      ),
    );
  }
}
