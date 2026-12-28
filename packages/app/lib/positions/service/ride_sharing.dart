import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The UI and the GPS isolate verify the same member's deadline.
/// A rescheduled ride must never inherit an earlier permission.
class RideSharing {
  final SessionKey session;
  final int event;
  final String _prefix;
  bool _denied = false;

  RideSharing(this.session, this.event)
    : _prefix = 'ride.share.${accountFolder(session)}.$event';

  Future<void> prepare({
    required String journal,
    required int start,
    required int? end,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefix.$start';
      // The event's end may already include an organiser's extension. A
      // provisional upper bound (timestamp 0) never authorises live sharing.
      await prefs.reload();
      if (!prefs.containsKey(key)) {
        final fallback = end ?? start + const Duration(hours: 4).inMilliseconds;
        if (!await prefs.setStringList(key, ['$fallback', '0'])) return;
      }
      await prefs.setInt('$_prefix.$journal', start);
    } catch (_) {
      // A missing binding disables live sends, never the local recording.
    }
  }

  /// Also called on reconnect, independently of whether Group is on screen.
  Future<bool> refresh(DioClient client, String journal, int owner) async {
    try {
      final response = await client.dio.get<Map<String, dynamic>>(
        '/events/$event/group',
        options: Options(
          extra: {AuthInterceptor.sessionKey: session},
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final group = response.data!;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final start = prefs.getInt('$_prefix.$journal');
      if (start == null ||
          group['self'] != owner ||
          group['start'] != start ||
          group['phase'] != 'Now') {
        _denied = true;
        return false;
      }
      final verified = await observe(
        start: start,
        now: group['now'],
        finish: group['finish'],
        originalFinish: group['originalFinish'],
        sharingUntil: group['sharingUntil'],
      );
      if (verified) _denied = false;
      return verified;
    } on DioException catch (error) {
      if (const {401, 403, 404}.contains(error.response?.statusCode)) {
        _denied = true;
      }
      return false;
    } catch (_) {
      // With no verified entry, a network error leaves the journal local.
      return false;
    }
  }

  Future<bool> observe({
    required int start,
    required int now,
    required int finish,
    required int originalFinish,
    required int sharingUntil,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final key = '$_prefix.$start';
      final previous = prefs.getStringList(key);
      var until = sharingUntil > finish ? finish : sharingUntil;
      if (previous != null) {
        final last = int.parse(previous[0]);
        final observed = int.parse(previous[1]);
        if (now < observed) return true;
        // Only a personal extension confirmed by the server can lengthen it.
        if (until > last && (until <= originalFinish || now == observed)) {
          until = last;
        }
      }
      return await prefs.setStringList(key, ['$until', '$now']);
    } catch (_) {
      // Keep the board usable. The server independently checks each live fix.
      return false;
    }
  }

  Future<bool> permits(String journal, DateTime fix, {DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final start = prefs.getInt('$_prefix.$journal');
      if (start == null) return false;
      final entry = prefs.getStringList('$_prefix.$start');
      if (entry == null) return false;
      final until = int.parse(entry.first);
      final verified = int.parse(entry[1]);
      if (verified <= 0 || verified >= until) return false;
      final sent = now ?? DateTime.now();
      return !_denied &&
          sent.millisecondsSinceEpoch < until &&
          fix.millisecondsSinceEpoch < until &&
          sent.difference(fix).abs() <= const Duration(seconds: 30);
    } catch (_) {
      return false;
    }
  }
}
