import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../auth/types/auth_session.dart';
import 'push_card.dart';
import 'push_profile.dart';

/// Mixed messages from a pre-upgrade server already have a system card.
/// Data-only messages need no network, credentials or UI engine to display.
@pragma('vm:entry-point')
Future<void> showBackgroundPush(RemoteMessage message) async {
  if (message.notification != null || message.data['presentation_id'] == null) {
    return;
  }
  try {
    await AppNotifications.show(message.data);
  } catch (_) {
    // The durable inbox remains the source of truth if Android cannot post.
  }
}

class AppNotifications {
  static final plugin = FlutterLocalNotificationsPlugin();
  static const trackingChannelId = 'tracking_channel';
  static Future<void>? _ready;
  static Future<void> Function(PushTap)? _onTap;
  static bool _launchHandled = false;

  // Only the UI isolate changes the binding. Serialize preference updates
  // with logout so a slow write cannot resurrect the previous account.
  static Future<void>? _writes;
  static Future<T> _write<T>(Future<T> Function() update) {
    final result = (_writes ?? Future<void>.value()).then((_) => update());
    final pending = result.then<void>((_) {}, onError: (Object _) {});
    _writes = pending;
    pending.whenComplete(() {
      if (identical(_writes, pending)) _writes = null;
    });
    return result;
  }

  static Future<void> init({Future<void> Function(PushTap)? onTap}) async {
    if (onTap != null) _onTap = onTap;
    try {
      await (_ready ??= _initialize());
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  static Future<PushTap?> launchTap() async {
    if (_launchHandled) return null;
    final details = await plugin.getNotificationAppLaunchDetails();
    _launchHandled = true;
    final response = details?.notificationResponse;
    return details?.didNotificationLaunchApp == true && response != null
        ? PushTap.local(response)
        : null;
  }

  static Future<void> _initialize() async {
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_hollybike'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final tap = PushTap.local(response);
        if (tap != null) _onTap?.call(tap);
      },
    );
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        trackingChannelId,
        'Enregistrement GPS',
        description:
            'Trajets du club, balades personnelles et suivi hors connexion',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      ),
    );
    await android?.createNotificationChannelGroup(
      const AndroidNotificationChannelGroup(pushGroup, 'Sorties du club'),
    );
    for (final category in alertCategories.keys) {
      await android?.createNotificationChannel(pushChannel(category));
    }
  }

  /// Falling back to legacy FCM delivery is preferable to opting into data
  /// messages if the device cannot persist the binding.
  static Future<String?> activate(SessionKey owner) => _write(() async {
    try {
      final current = await PushProfile.read();
      if (current != null && current.belongsTo(owner)) return current.id;
      if (current != null) {
        await PushProfile.clear();
        await _dismiss();
      }
      final next = PushProfile.create(owner);
      await next.save();
      return next.id;
    } catch (_) {
      return null;
    }
  });

  static Future<void> detach({bool signOut = true}) async {
    _onTap = null;
    if (!signOut) return;
    await _write(() async {
      try {
        await PushProfile.clear();
      } catch (_) {
        // Continue clearing the visible cards if preferences are unavailable.
      }
      await _dismiss();
    });
  }

  static Future<void> show(
    Map<String, dynamic> data, {
    SessionKey? verified,
  }) async {
    // Let the platform channels start before reading the session and privacy
    // preferences. They may change while a background engine is starting.
    await init();
    final profile = await PushProfile.read();
    if (verified != null && profile != null && !profile.belongsTo(verified)) {
      return;
    }
    final legacy = data['presentation_id'] == null && verified != null;
    if (legacy) {
      if (profile != null &&
          (!profile.enabled || profile.muted.contains(data['category']))) {
        return;
      }
    } else if (profile == null || !profile.accepts(data)) {
      return;
    }
    final card = PushCard.from(
      data,
      now: DateTime.now(),
      discreet: profile?.discreet ?? false,
    );
    if (card == null) return;
    await plugin.show(
      id: card.tap.id,
      title: card.title,
      body: card.body,
      payload: card.tap.payload,
      notificationDetails: NotificationDetails(android: card.android),
    );
    if (profile != null) {
      final latest = await PushProfile.read();
      if (latest == null ||
          latest.id != profile.id ||
          !latest.enabled ||
          latest.muted.contains(data['category']) ||
          (latest.discreet && !profile.discreet)) {
        await plugin.cancel(id: card.tap.id, tag: card.android.tag);
      }
    }
  }

  static Future<void> syncInbox(
    SessionKey owner,
    String action, {
    int? id,
    int? through,
    Map<String, dynamic>? settings,
  }) => _write(() async {
    try {
      final profile = await PushProfile.read();
      if (profile != null && !profile.belongsTo(owner)) return;
      if (settings != null && (action == 'settings' || action == 'snapshot')) {
        if (profile == null && action == 'snapshot') return;
        final next = profile?.withSettings(settings);
        if (next != null && next.sameSettings(profile!)) return;
        await next?.save();
        if (next == null || next.discreet || !next.enabled) {
          await _dismiss();
        } else if (next.muted.isNotEmpty) {
          await _dismiss(
            channels: {for (final key in next.muted) 'rides_$key'},
          );
        }
      } else if (action == 'all' && through != null) {
        await _dismiss(through: through);
      } else if ((action == 'read' || action == 'open') && id != null) {
        await _dismiss(only: id);
      }
    } catch (_) {
      // A local settings or notification failure cannot undo a server receipt.
    }
  });

  // Never cancelAll: a live recording and guidance share a separate, untagged
  // service notification. A legacy Firebase card can use id zero with the tag.
  static Future<void> _dismiss({
    int? only,
    int? through,
    Set<String>? channels,
  }) async {
    try {
      for (final entry in await plugin.getActiveNotifications()) {
        final id = rideId(entry);
        if (id == null ||
            (only != null && only != id) ||
            (through != null && id > through) ||
            (channels != null && !channels.contains(entry.channelId))) {
          continue;
        }
        await plugin.cancel(id: entry.id!, tag: entry.tag);
      }
    } catch (_) {
      // Android notifications may be disabled or the platform unavailable.
    }
  }

  static int? rideId(ActiveNotification entry) {
    final tag = entry.tag;
    if (entry.id == null || tag == null || !tag.startsWith('ride_')) {
      return null;
    }
    final id = int.tryParse(tag.substring(5));
    return id != null && id > 0 ? id : null;
  }
}
