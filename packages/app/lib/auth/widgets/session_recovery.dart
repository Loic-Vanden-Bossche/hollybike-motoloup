import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

class SessionRecovery extends StatelessWidget {
  final bool canReconnect;

  const SessionRecovery({super.key, required this.canReconnect});

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: 'Se reconnecter ?',
      message:
          'Les sessions enregistrées sur ce téléphone seront supprimées. '
          'Vous devrez vous reconnecter à chaque compte. '
          'Vos balades et photos locales seront conservées.',
      confirmLabel: 'Se reconnecter',
      destructiveConfirm: true,
    );
    if (confirmed == true && context.mounted) {
      context.read<AuthBloc>().add(AuthRestore.reconnect());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.lock_outline,
              color: theme.colorScheme.secondary,
              size: 40,
            ),
            const SizedBox(height: 16),
            Text(
              'Session indisponible',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              canReconnect
                  ? 'HollyBike ne peut plus lire la session enregistrée. '
                        'Cela peut arriver après une réinstallation. '
                        'Réessayez ou reconnectez-vous.'
                  : 'Déverrouillez votre téléphone et réessayez. '
                        'Si le problème persiste, redémarrez votre téléphone.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.read<AuthBloc>().add(AuthRestore()),
              child: const Text('Réessayer'),
            ),
            if (canReconnect) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _confirm(context),
                child: const Text('Se reconnecter'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
