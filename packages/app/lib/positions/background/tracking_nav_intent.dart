import 'dart:async';

import 'package:flutter/services.dart';

typedef LocalRecordingTap = ({String id, bool change});

/// Bridges Android notification taps to Flutter navigation.
///
/// Shared recording interactions:
///   • Body tap → navigate to the event details page.
///   • "Terminer mon trajet" action button → navigate to event details AND
///     auto-trigger the terminate-journey confirmation dialog.
///
/// Both interactions work for warm starts (app already running) and cold
/// starts (app launched from scratch by the notification tap):
///
///   Warm start: MainActivity calls invokeMethod on this channel, which
///   triggers the handler registered in [initialize].
///
///   Cold start: MainActivity stores the pending intent data.  [checkPendingNavIntent]
///   pulls it after the first frame so the router is ready to navigate.
///
/// Local taps are validated against the service owner and restored journal.
class TrackingNavIntent {
  static const _channel = MethodChannel('com.hollybike/nav_intent');
  static final _controller = StreamController<int>.broadcast();
  static final _local = StreamController<LocalRecordingTap>.broadcast();
  static Stream<LocalRecordingTap> get local => _local.stream;

  static ({int event, String owner})? _pending;

  static void _shared(Object? event, Object? owner) {
    if (event is! int || event <= 0) return;
    _pending = owner is String && owner.isNotEmpty
        ? (event: event, owner: owner)
        : null;
    _controller.add(event);
  }

  /// Check both before showing the dialog and after the rider confirms.
  /// The same event can acquire a different recording while a dialog is open.
  static Future<bool> canFinish(int event, String owner) async {
    try {
      return await _channel.invokeMethod<bool>('canFinishShared', {
            'eventId': event,
            'owner': owner,
          }) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Must be called once from main() after WidgetsFlutterBinding.ensureInitialized().
  static void initialize() {
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (call.method == 'openLocalRecording' && args is Map) {
        final id = args['id'];
        if (id is String && id.isNotEmpty) {
          _local.add((id: id, change: args['change'] == true));
        }
        return null;
      }
      if (call.method == 'terminateTrackingJourney' && args is Map) {
        _shared(args['eventId'], args['owner']);
      } else if (call.method == 'openTrackingEvent') {
        _shared(args, null);
      }
      return null;
    });
  }

  /// Pulls any pending intent stored by MainActivity during a cold-start tap.
  /// Call this after the first frame (from addPostFrameCallback) so the router
  /// has finished its initial navigation before we push a new route.
  static Future<void> checkPendingNavIntent() async {
    try {
      final result = await _channel.invokeMethod<Map>('getPendingNavIntent');
      if (result == null) return;

      if (result['id'] case final String id) {
        _local.add((id: id, change: result['change'] == true));
        return;
      }
      _shared(result['eventId'], result['owner']);
    } catch (_) {
      // Platform channel not available (e.g. in tests or on iOS).
    }
  }

  static bool wantsToFinish(int event) => _pending?.event == event;

  static String? consumePendingTerminate(int event) {
    if (!wantsToFinish(event)) return null;
    final owner = _pending?.owner;
    _pending = null;
    return owner;
  }

  /// Emits the event ID for every notification tap (open or terminate).
  /// App subscribes to this stream and navigates to EventDetailsRoute.
  static void resume(int event) => _shared(event, null);

  static Stream<int> get stream => _controller.stream;
}
