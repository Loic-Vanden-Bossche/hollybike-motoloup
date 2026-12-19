import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../inbox.dart';

class AppNotifications {
  static final plugin = FlutterLocalNotificationsPlugin();
  static const trackingChannelId = 'tracking_channel';
  static Future<void>? _ready;
  static Future<void> Function(String?)? _onTap;
  static bool _launchHandled = false;

  static Future<void> init({
    Future<void> Function(String? payload)? onTapPayload,
  }) async {
    if (onTapPayload != null) _onTap = onTapPayload;
    try {
      await (_ready ??= _initialize());
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  static Future<String?> launchPayload() async {
    if (_launchHandled) return null;
    final details = await plugin.getNotificationAppLaunchDetails();
    _launchHandled = true;
    return details?.didNotificationLaunchApp == true
        ? details?.notificationResponse?.payload
        : null;
  }

  static Future<void> _initialize() async {
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_hollybike'),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload != null) _onTap?.call(response.payload);
      },
    );
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        trackingChannelId,
        'Suivi GPS',
        description: 'Localisation en arrière-plan',
        importance: Importance.low,
      ),
    );
    for (final entry in alertCategories.entries) {
      await android?.createNotificationChannel(
        AndroidNotificationChannel(
          'rides_${entry.key}',
          entry.value,
          importance: _importance(entry.key),
        ),
      );
    }
  }

  static Importance _importance(String category) =>
      const {'registration', 'changes', 'hour'}.contains(category)
      ? Importance.high
      : Importance.defaultImportance;

  static Future<void> showOneShot({
    required int id,
    required String category,
    required String title,
    required String body,
    required String payload,
  }) async {
    final importance = _importance(category);
    await plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'rides_$category',
          alertCategories[category]!,
          tag: 'ride_$id',
          importance: importance,
          priority: importance == Importance.high
              ? Priority.high
              : Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(body),
          onlyAlertOnce: true,
        ),
      ),
    );
  }
}
