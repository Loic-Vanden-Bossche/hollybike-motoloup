import 'repayments.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/event_status_state.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import 'expense_balance.dart';
import 'expense_scope.dart';

class PersonalBalance extends StatefulWidget {
  final EventDetails details;
  final SessionKey session;
  const PersonalBalance._(this.details, this.session);

  static PersonalBalance? forEvent(BuildContext context, EventDetails details) {
    if (details.callerParticipation == null ||
        details.event.status != EventStatusState.finished) {
      return null;
    }
    final session = context.read<AuthBloc?>()?.state.authSession?.key;
    return session == null ? null : PersonalBalance._(details, session);
  }

  @override
  State<PersonalBalance> createState() => _PersonalBalanceState();
}

class _PersonalBalanceState extends State<PersonalBalance> {
  late Future<ExpenseStatement?> _request = _load();

  Future<ExpenseStatement?> _load() => ExpenseBalance.load(
    context.read<EventRepository>(),
    widget.details.event.id,
    session: widget.session,
  );

  @override
  void didUpdateWidget(PersonalBalance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.details, oldWidget.details) ||
        widget.session != oldWidget.session) {
      _request = _load();
    }
  }

  void _open(ExpenseStatement statement) {
    if (statement.tracking) {
      openRepayments(context, widget.details.event.id).then((_) {
        if (mounted) setState(() => _request = _load());
      });
      return;
    }
    final session = widget.session;
    showRideSheet<void>(
      context: context,
      builder: (_) => ExpenseScope(
        session: session,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            const RideSheetHeader(
              title: 'Mes remboursements',
              icon: Icons.receipt_long_rounded,
            ),
            ExpenseBalance(data: statement, personalOnly: true),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    if (session != widget.session) return const SizedBox.shrink();
    return FutureBuilder<ExpenseStatement?>(
      future: _request,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final data = snapshot.data;
        final mine =
            !loading &&
            data != null &&
            data.me == widget.details.callerParticipation!.userId;
        return ContentReveal(
          ready: !loading,
          resize: true,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Chargement de mon solde',
                  ),
                )
              : !mine
              ? RideAction(
                  icon: Icons.refresh_rounded,
                  label: 'Solde indisponible',
                  detail: const Text('Réessayer'),
                  onTap: () => setState(() {
                    _request = _load();
                  }),
                )
              : RideAction(
                  icon: Icons.account_balance_wallet_outlined,
                  label: data.balanceLabel,
                  detail: Text(
                    data.net == 0
                        ? 'Mes remboursements'
                        : '${formatEventMoney(data.net.abs())} · Mes remboursements',
                  ),
                  onTap: () => _open(data),
                ),
        );
      },
    );
  }
}
