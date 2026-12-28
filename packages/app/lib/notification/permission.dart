import 'dart:async';

import 'package:permission_handler/permission_handler.dart';

/// All user-initiated Android prompts feed the same reconciliation path.
/// The UI isolate never waits for a network request before starting GPS.
abstract final class NotificationAccess {
  static final _changes = StreamController<void>.broadcast();
  static Stream<void> get changes => _changes.stream;

  static Future<PermissionStatus> request() async {
    final result = await Permission.notification.request();
    check();
    return result;
  }

  static void check() => _changes.add(null);
}
