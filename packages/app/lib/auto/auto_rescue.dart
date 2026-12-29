import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/pack.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/offline/rescue/shortcuts.dart';

import 'auto_fuel.dart';
import 'auto_tracks.dart';

typedef RescueLoader = Future<List<LocalChoice>> Function(
  Map identity,
  GuideSession guide,
  bool stops,
);

Future<List<LocalChoice>> _load(
  Map identity,
  GuideSession session,
  bool stops,
) async {
  final account = identity['account'];
  if (account is! String || identity['event'] is! int) return [];
  final auth = AuthPersistence.isolated(background: true);
  final key = (await auth.currentSession)?.key;
  if (key == null || accountFolder(key) != account) return [];
  final root = await recordingRoot(key);
  final tracks = await autoTracks(root, account);
  final track = tracks
      .where(
        (t) =>
            t.pack.id == identity['event'] &&
            (identity['step'] == null || t.step['id'] == identity['step']),
      )
      .firstOrNull;
  if (track == null || (await auth.currentSession)?.key != key) return [];
  final result = stops
      ? await localStops(track.pack, session, await savedAutoFuel(key, root))
      : await localReturns(track.pack, session);
  if ((await auth.currentSession)?.key != key) return [];
  return result;
}

/// Only opaque, short-lived choices cross the host bridge. Both engines use
/// the same stop check and the original guidance session keeps its journal.
class AutoRescue {
  final RescueLoader load;
  AutoRescue({this.load = _load});
  int _revision = 0, _expires = 0;
  Object? _route;
  Set<String> _blocked = {};
  final _choices = <String, LocalChoice>{};

  void close() {
    _revision++;
    _choices.clear();
    _route = null;
  }

  Future<void> run(
    String action, {
    required Map identity,
    required GuideSession guide,
    required bool Function() stopped,
    required int Function() now,
    required void Function(Map<String, Object>) send,
    required void Function() launched,
  }) async {
    if (action == 'autoLocalClose') {
      close();
      return;
    }
    if (identity['simulation'] == true || guide.original.cycling) return;
    void message(String text) => send({'message': text});
    if (!stopped() || !guide.localReady(now())) {
      close();
      message('À l’arrêt, attendez une position fiable.');
      return;
    }
    if (action == 'autoLocalCancel') {
      close();
      if (guide.leaveLocal(now())) {
        launched();
        send({'launched': true});
      } else {
        message('Aucun détour en cours.');
      }
      return;
    }
    if (action.startsWith('autoLocalGo:')) {
      final choice = _choices[action.substring('autoLocalGo:'.length)];
      final route = choice?.route;
      if (choice == null ||
          route == null ||
          now() > _expires ||
          _route != guide.current ||
          _blocked.length != guide.blocked.length ||
          !_blocked.containsAll(guide.blocked) ||
          !guide.followLocal(route, choice.target, now())) {
        close();
        message('Choix périmé. Relancez le calcul.');
        return;
      }
      close();
      launched();
      send({'launched': true});
      return;
    }
    close();
    if (guide.local) {
      send({'active': true});
      return;
    }
    final revision = _revision;
    _route = guide.current;
    _blocked = {...guide.blocked};
    try {
      final choices = await load(identity, guide, action == 'autoLocalStops');
      if (revision != _revision) return;
      if (!stopped() || _route != guide.current || !guide.localReady(now())) {
        close();
        message('Position à confirmer');
        return;
      }
      if (choices.isEmpty) {
        message('Aucune liaison disponible dans la zone enregistrée.');
        return;
      }
      _expires = now() + 60000;
      final rows = <Map<String, Object>>[];
      for (final choice in choices.take(4)) {
        final code = '$revision-${rows.length}';
        final route = choice.route;
        if (route != null) _choices[code] = choice;
        final check = choice.checked.toLocal();
        final details = route == null
            ? choice.problem ?? 'Liaison indisponible'
            : [
                guideDistance(route.length),
                '${(choice.seconds / 60).ceil()} min',
                if (choice.extraSeconds > 0)
                  '+${(choice.extraSeconds / 60).ceil()} min',
                if (choice.skipped.isNotEmpty)
                  'Sans ${choice.skipped.join(", ")}',
                'Données du ${check.day}/${check.month}/${check.year}',
              ].join(' · ');
        rows.add({
          'title': choice.name,
          'detail': details,
          if (route != null) 'key': code,
        });
      }
      send({'choices': rows});
    } catch (_) {
      if (_revision == revision) {
        message('Copie indisponible. Gardez le tracé de référence.');
      }
    }
  }
}
