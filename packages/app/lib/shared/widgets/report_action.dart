import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:material_ui/material_ui.dart';

enum ReportAction {
  event('event', 'Signaler cet événement'),
  profile('user', 'Signaler ce profil'),
  photo('photo', 'Signaler cette photo');

  const ReportAction(this.kind, this.label);

  final String kind;
  final String label;

  PopupMenuItem<T> menuItem<T>(BuildContext context, T value) =>
      glassPopupMenuItem(
        value: value,
        icon: Icons.flag_outlined,
        label: label,
        color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .72),
      );

  static const _reasons = {
    'harassment': 'Harcèlement ou intimidation',
    'inappropriate': 'Contenu violent, haineux ou sexuel',
    'privacy': 'Atteinte à la vie privée',
    'spam': 'Spam ou fraude',
    'other': 'Autre abus',
  };

  Future<void> show(BuildContext context, int target) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(label),
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              'Choisissez un motif pour envoyer le signalement aux administrateurs de votre association.',
            ),
          ),
          for (final entry in _reasons.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, entry.key),
              child: Text(entry.value),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;
    try {
      await context.read<DioClient>().dio.post(
        '/reports',
        data: {'kind': kind, 'target': target, 'reason': reason},
      );
      if (context.mounted) {
        Toast.showSuccessToast(context, 'Signalement envoyé');
      }
    } catch (_) {
      if (context.mounted) {
        Toast.showErrorToast(
          context,
          'Échec du signalement. Réessayez plus tard.',
        );
      }
    }
  }
}
