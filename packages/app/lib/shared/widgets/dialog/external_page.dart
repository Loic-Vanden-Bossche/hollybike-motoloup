import 'package:flutter/services.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Keep the URL usable on devices with no compatible browser.
Future<void> openExternalPage(BuildContext context, Uri url) async {
  try {
    if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Offer the same fallback when Android cannot dispatch the intent.
  }
  if (!context.mounted) return;
  final copy = await showGlassConfirmationDialog(
    context: context,
    title: 'Ouvrez ce lien dans votre navigateur',
    content: SelectableText(url.toString()),
    confirmLabel: 'Copier le lien',
  );
  if (copy != true || !context.mounted) return;
  var message = 'Lien copié';
  try {
    await Clipboard.setData(ClipboardData(text: url.toString()));
  } on PlatformException {
    message = 'Copie impossible. Sélectionnez le lien manuellement.';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
