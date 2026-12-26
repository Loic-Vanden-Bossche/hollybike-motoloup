import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'holly_link.dart';

bool canShareLink(BuildContext context) =>
    HollyLink.hosted(context.read<AuthBloc?>()?.state.authSession?.host);

/// Share only stable club URLs. Do not send signed media URLs, coordinates,
/// names, or the user's local recordings to the system share sheet.
Future<void> shareLink(BuildContext context, Uri uri) async {
  if (!canShareLink(context) || uri.host != HollyLink.site) return;
  final text = uri.toString();
  try {
    final result = await SharePlus.instance.share(ShareParams(text: text));
    if (result.status != ShareResultStatus.unavailable) return;
  } on PlatformException {
    // Let the user copy the link when the system has no share target.
  } on MissingPluginException {
    // Same fallback on unsupported platforms.
  }
  if (!context.mounted) return;
  final copy = await showGlassConfirmationDialog(
    context: context,
    title: 'Partager le lien',
    content: SelectableText(text),
    cancelLabel: 'Fermer',
    confirmLabel: 'Copier le lien',
  );
  if (copy == true) await Clipboard.setData(ClipboardData(text: text));
}
