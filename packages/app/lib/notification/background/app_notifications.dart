import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';

import '../../auth/types/auth_session.dart';
import '../../auth/services/auth_persistence.dart';
import '../ride_settings.dart';
import 'notice_badge.dart';
import 'notice_ledger.dart';
import 'notification_nav_intent.dart';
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
  static Future<void>? _ready;
  static Future<void> Function(NoticeTap)? _onTap;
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

  static Future<void> init({Future<void> Function(NoticeTap)? onTap}) async {
    if (onTap != null) _onTap = onTap;
    try {
      await (_ready ??= _initialize());
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  static Future<NoticeTap?> launchTap() async {
    if (_launchHandled) return null;
    final details = await plugin.getNotificationAppLaunchDetails();
    _launchHandled = true;
    final response = details?.notificationResponse;
    return details?.didNotificationLaunchApp == true && response != null
        ? NoticeTap.local(response)
        : null;
  }

  static Future<void> _initialize() async {
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_hollybike'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final tap = NoticeTap.local(response);
        if (tap != null) _onTap?.call(tap);
      },
    );
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannelGroup(
      const AndroidNotificationChannelGroup(pushGroup, 'Sorties du club'),
    );
    for (final category in alertCategories.keys) {
      await android?.createNotificationChannel(pushChannel(category));
    }
  }

  /// The registered installation ID requires a durable, account-bound renderer.
  static Future<String?> activate(SessionKey owner) => _write(() async {
    try {
      final current = await PushProfile.read();
      if (current != null && current.belongsTo(owner)) {
        // Migrate old bindings without rotating the server's presentation ID.
        if (current.scope != PushProfile.localScope(owner)) {
          await current.save(verified: owner);
        }
        return current.id;
      }
      if (current != null) {
        await _clearBinding(current.scope);
      }
      final next = PushProfile.create(owner);
      await next.save();
      return next.id;
    } catch (_) {
      return null;
    }
  });

  static Future<void> _clearBinding(String? scope) async {
    await PushProfile.clear();
    try {
      if (scope != null) {
        await NoticeLedger.access(scope, (ledger) async => ledger.clear());
      }
    } catch (_) {
      // The old scope can no longer resolve taps once the account changes.
    } finally {
      await _dismiss();
      await plugin.cancel(id: -444, tag: 'ride_pause');
    }
  }

  static Future<void> detach({bool signOut = true, SessionKey? session}) async {
    _onTap = null;
    if (!signOut) return;
    await _write(() async {
      try {
        await _clearBinding(
          session != null
              ? PushProfile.localScope(session)
              : (await PushProfile.read())?.scope,
        );
      } catch (_) {
        await _dismiss();
      }
    });
  }

  // Start alongside the ledger read. Never block delivery on a slow decoder.
  static Future<NoticeBadge?> _badge(String scope, String kind) =>
      NoticeBadge.load(
        scope,
        kind,
      ).timeout(const Duration(milliseconds: 60), onTimeout: () => null);

  static Future<void> show(
    Map<String, dynamic> data, {
    SessionKey? verified,
    int? resolvedEvent,
  }) async {
    await init();
    final profile = await PushProfile.read();
    if (profile == null || (verified != null && !profile.belongsTo(verified))) {
      return;
    }
    if (data['presentation_id'] == null && verified != null) {
      // Foreground messages from older installations have a verified receipt.
      if (!profile.enabled || profile.muted.contains(data['category'])) return;
    } else if (!profile.accepts(data)) {
      return;
    }
    final pending = _badge(
      profile.scope,
      PushCard.badgeFor(data, profile.discreet),
    );
    await NoticeLedger.access(profile.scope, (ledger) async {
      final artwork = await pending;
      final current = await PushProfile.read();
      if (current == null ||
          current.id != profile.id ||
          !current.enabled ||
          current.muted.contains(data['category'])) {
        return;
      }
      final card = PushCard.from(
        data,
        now: DateTime.now(),
        discreet: current.discreet,
        artwork: artwork,
      );
      if (card == null || ledger.delivered(card.tap.id)) return;
      if (data['category'] == 'recap') {
        // Discreet FCM messages intentionally omit event_id. Do not guess or
        // display a second card. Resolve them against the authenticated inbox.
        final event = verified != null && resolvedEvent != null
            ? resolvedEvent
            : int.tryParse('${data['event_id']}');
        if (event == null || event <= 0) {
          ledger.defer(card.tap.id, card.tap.receipt);
          return;
        }
        await _summary(
          ledger.slot(event: event),
          current,
          remote: card,
          artwork: artwork,
        );
      } else {
        await plugin.show(
          id: card.tap.id,
          title: card.title,
          body: card.body,
          payload: card.tap.payload,
          notificationDetails: NotificationDetails(android: card.android),
        );
        await _checkPosted(current, card.tap.id, card.android);
      }
      ledger.remember(card.tap.id);
    });
  }

  // Pausing stops the location service. A dismissible, static card opens
  // the exact private draft, where the rider can resume or finish safely.
  static Future<void> pauseCard(
    SessionKey session,
    int solo,
    int owner, {
    required int meters,
    required int seconds,
  }) => _write(() async {
    try {
      if ((await AuthPersistence().currentSession)?.key != session ||
          (await RideSettings.read()).enabled('guiding')) {
        return;
      }
      await init();
      await NoticeLedger.access(PushProfile.localScope(session), (
        ledger,
      ) async {
        final slot = ledger.slot(solo: solo, owner: owner);
        if (slot.published) return;
        final profile = await _localProfile();
        if (profile != null && !profile.belongsTo(session)) return;
        final discreet = profile?.discreet ?? true;
        await plugin.show(
          id: -444,
          payload: SavedTap(slot.key, paused: true).payload,
          title: 'Balade en pause',
          body: discreet
              ? 'Ouvrez HollyBike pour reprendre.'
              : SummaryCard.metrics(meters: meters, seconds: seconds),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'tracking_channel',
              'Enregistrement GPS',
              tag: 'ride_pause',
              icon: 'ic_stat_hollybike',
              importance: Importance.low,
              channelAction: AndroidNotificationChannelAction.createIfNotExists,
              visibility: NotificationVisibility.secret,
              playSound: false,
              enableVibration: false,
              onlyAlertOnce: true,
              timeoutAfter: 86400000,
              actions: [
                AndroidNotificationAction(
                  'draft',
                  'Reprendre ou terminer',
                  showsUserInterface: true,
                ),
              ],
            ),
          ),
        );
      });
    } catch (_) {
      // The draft remains accessible from the home screen.
    }
  });

  static Future<void> clearPause() => _write(() async {
    try {
      await plugin.cancel(id: -444, tag: 'ride_pause');
    } catch (_) {
      // Optional local shortcut.
    }
  });

  /// Called only after committing a successful recording. Notification errors
  /// cannot invalidate a save, request permission, or retry the upload.
  static Future<void> saved(
    SessionKey? session, {
    int? event,
    int? solo,
    int? owner,
    num? meters,
    num? seconds,
    num? ascent,
  }) async {
    if (session == null ||
        (event == null) == (solo == null) ||
        (event != null && event <= 0) ||
        (solo != null && (solo <= 0 || owner == null || owner <= 0))) {
      return;
    }
    try {
      if (!await RideSettings.summaryEnabled()) return;
      if ((await AuthPersistence().currentSession)?.key != session) return;
      await init();
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.areNotificationsEnabled() != true) return;
      final scope = PushProfile.localScope(session);
      final pending = event == null ? null : _badge(scope, 'recap');
      await NoticeLedger.access(scope, (ledger) async {
        final artwork = await pending;
        final current = await _localProfile();
        if (current != null && !current.belongsTo(session)) return;
        if (event != null && current != null) {
          if (!current.enabled || current.muted.contains('recap')) return;
          if (current.quiet) {
            final minute = await const MethodChannel('com.hollybike/system')
                .invokeMethod<int>('localMinute', current.zone);
            if (minute == null || current.quietAt(minute)) return;
          }
        }
        if ((await AuthPersistence().currentSession)?.key != session) return;
        final slot = ledger.slot(
          event: event,
          solo: solo,
          owner: solo == null ? null : owner,
        );
        await _summary(
          slot,
          current,
          session: session,
          artwork: artwork,
          metrics: SummaryCard.metrics(
            meters: meters,
            seconds: seconds,
            ascent: ascent,
          ),
        );
      });
    } catch (_) {
      // The durable ride stays available in the user's history.
    }
  }

  // Local and self-hosted journeys do not depend on Firebase. With no
  // preference snapshot available, show only a generic private message.
  static Future<PushProfile?> _localProfile() async {
    try {
      return await PushProfile.read();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _summary(
    SummarySlot slot,
    PushProfile? profile, {
    SessionKey? session,
    PushCard? remote,
    String? metrics,
    NoticeBadge? artwork,
  }) async {
    final existing = slot.published
        ? await plugin.getActiveNotifications()
        : const <ActiveNotification>[];
    final card = SummaryCard.prepare(
      slot,
      active: existing,
      metrics: metrics,
      remote: remote,
      discreet: profile?.discreet ?? true,
      artwork: artwork,
    );
    if (card == null) return;
    await plugin.show(
      id: slot.id,
      title: card.title,
      body: card.body,
      payload: card.tap.payload,
      notificationDetails: NotificationDetails(android: card.android),
    );
    if (session != null &&
        (await AuthPersistence().currentSession)?.key != session) {
      await plugin.cancel(id: slot.id, tag: slot.tag);
      return;
    }
    if (profile == null) return;
    await _checkPosted(
      profile,
      slot.id,
      card.android,
      personal: slot.solo != null,
    );
  }

  static Future<void> _checkPosted(
    PushProfile profile,
    int id,
    AndroidNotificationDetails android, {
    bool personal = false,
  }) async {
    final latest = await PushProfile.read();
    if (latest == null ||
        latest.id != profile.id ||
        (!personal &&
            (!latest.enabled ||
                latest.muted.any((c) => android.channelId == 'rides_$c'))) ||
        (latest.discreet && !profile.discreet)) {
      await plugin.cancel(id: id, tag: android.tag);
    }
  }

  static Future<SavedDestination?> resolveSaved(
    SessionKey session,
    SavedTap tap,
  ) async {
    final profile = await _localProfile();
    if (profile != null && !profile.belongsTo(session)) return null;
    return NoticeLedger.access<SavedDestination?>(
      PushProfile.localScope(session),
      (ledger) async {
        final slot = ledger.summaries[tap.key];
        // An upgraded card must now be opened with the server receipt.
        if (slot == null ||
            slot.saved == tap.paused ||
            slot.notice != null ||
            tap.paused && slot.solo == null) {
          return null;
        }
        return (
          session: session,
          event: slot.event,
          solo: slot.solo,
          owner: slot.owner,
          paused: tap.paused,
        );
      },
    );
  }

  static Future<Map<int, String>> pendingRecaps(SessionKey session) async {
    final profile = await PushProfile.read();
    if (profile == null ||
        !profile.belongsTo(session) ||
        !profile.enabled ||
        profile.muted.contains('recap')) {
      return {};
    }
    return NoticeLedger.access(
      profile.scope,
      (ledger) async => Map.of(ledger.pending),
    );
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
      final summaryTags = <String>{};
      if (only != null || through != null) {
        final profile = await PushProfile.read();
        if (profile != null) {
          summaryTags.addAll(
            await NoticeLedger.access(
              profile.scope,
              (ledger) async => ledger.read(only: only, through: through),
            ),
          );
        }
      }
      for (final entry in await plugin.getActiveNotifications()) {
        final id = rideId(entry);
        final summary =
            entry.id != null && entry.tag?.startsWith('ride_summary_') == true;
        if (summary &&
            (only != null || through != null) &&
            !summaryTags.contains(entry.tag)) {
          continue;
        }
        if ((!summary &&
                (id == null ||
                    (only != null && only != id) ||
                    (through != null && id > through))) ||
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
