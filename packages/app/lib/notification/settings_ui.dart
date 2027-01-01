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

class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.secondary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
