/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/shared/widgets/gradient_progress_bar.dart';

class BudgetProgress extends StatelessWidget {
  final List<EventExpense> expenses;
  final int? budget;
  final int totalExpenses;
  final bool animateStart;

  const BudgetProgress({
    super.key,
    required this.expenses,
    required this.budget,
    required this.totalExpenses,
    this.animateStart = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // ── Header row: label + budget cap ──────────────────────────
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            Text(
              _expensesLabel(),
              style: TextStyle(
                color: scheme.onPrimary.withValues(alpha: 0.50),
                fontSize: 9,
                fontVariations: const [FontVariation.weight(700)],
                letterSpacing: 1.2,
              ),
            ),
            _buildBudgetCap(context, scheme),
          ],
        ),
        const SizedBox(height: 6),
        // ── Hero amount ──────────────────────────────────────────────
        Text(
          formatEventMoney(totalExpenses),
          style: TextStyle(
            color: scheme.onPrimary,
            fontSize: 22,
            fontVariations: const [FontVariation.weight(750)],
            height: 1.0,
          ),
        ),
        const SizedBox(height: 8),
        // ── Progress bar ─────────────────────────────────────────────
        GradientProgressBar(
          animateStart: animateStart,
          maxValue: (budget ?? 0) > 0 ? budget!.toDouble() : 1,
          value: budget == null ? 0 : totalExpenses.toDouble(),
          colors: scheme.isClub
              ? [scheme.secondary, scheme.scheduled, scheme.copper]
              : [
                  Colors.green.shade400,
                  Colors.yellow.shade400,
                  Colors.red.shade400,
                ],
        ),
      ],
    );
  }

  Widget _buildBudgetCap(BuildContext context, ColorScheme scheme) {
    if (budget == null) {
      return Text(
        'Sans limite',
        style: TextStyle(
          color: scheme.onPrimary.withValues(alpha: 0.38),
          fontSize: 9,
          fontVariations: const [FontVariation.weight(600)],
          letterSpacing: 0.5,
        ),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Budget · ',
            style: TextStyle(
              color: scheme.onPrimary.withValues(alpha: 0.45),
              fontSize: 9,
              fontVariations: const [FontVariation.weight(600)],
            ),
          ),
          TextSpan(
            text: formatEventMoney(budget!),
            style: TextStyle(
              color: scheme.onPrimary.withValues(alpha: 0.75),
              fontSize: 9,
              fontVariations: const [FontVariation.weight(700)],
            ),
          ),
        ],
      ),
    );
  }

  String _expensesLabel() {
    if (expenses.isEmpty) return 'AUCUNE DÉPENSE';
    if (expenses.length == 1) return '1 DÉPENSE';
    return '${expenses.length} DÉPENSES';
  }
}
