import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:material_ui/material_ui.dart';

class ReportButton extends StatelessWidget {
  final String kind;
  final int target;
  final String label;

  const ReportButton({
    super.key,
    required this.kind,
    required this.target,
    required this.label,
  });

  static const reasons = {
    'harassment': 'Harcèlement ou intimidation',
    'inappropriate': 'Contenu violent, haineux ou sexuel',
    'privacy': 'Atteinte à la vie privée',
    'spam': 'Spam ou fraude',
    'other': 'Autre abus',
  };

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.flag_outlined, size: 18),
    label: Text(label, textAlign: TextAlign.center),
    onPressed: () async {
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
            for (final entry in reasons.entries)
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
    },
  );
}
