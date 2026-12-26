import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

/// OEM versions may lack a specific channel screen or even the app shortcut.
Future<void> openNotificationSettings(
  BuildContext context, [
  String? channel,
]) async {
  for (final target in [?channel, null]) {
    if (!context.mounted) return;
    try {
      final opened = await const MethodChannel('com.hollybike/system')
          .invokeMethod<bool>('notificationSettings', target);
      if (opened == true) return;
    } on PlatformException {
      continue;
    } on MissingPluginException {
      break;
    }
  }
  if (!context.mounted) return;
  try {
    if (await openAppSettings()) return;
  } catch (_) {
    // The settings activity may be unavailable.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Impossible d’ouvrir les réglages Android.'),
      ),
    );
  }
}

class SettingsPanel extends StatelessWidget {
  const SettingsPanel(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.outline.withValues(alpha: .18)),
      ),
      child: Column(children: children),
    );
  }
}

class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 0, 10),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
