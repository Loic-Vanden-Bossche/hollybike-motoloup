import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:material_ui/material_ui.dart';

/// The navigator can keep a sheet or the expense editor alive after the
/// event page has stopped rendering for the previous account.
class ExpenseScope extends StatelessWidget {
  final SessionKey session;
  final Widget child;

  const ExpenseScope({super.key, required this.session, required this.child});

  @override
  Widget build(BuildContext context) {
    final active = context.select((AuthBloc? b) => b?.state.authSession?.key);
    if (active == session) return child;
    return Material(
      child: SafeArea(
        child: TextButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
          label: const Text('Compte modifié · Fermer'),
        ),
      ),
    );
  }
}
