import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../journey/preview/preview_cache.dart';
import '../solo/solo_ride.dart';
import 'pack.dart' show Endpoint;
import 'tiles.dart' show Json;

/// One instance per authenticated library. The directory is keyed by host
/// and verified owner, independent of login/device rotation. The index never
/// contains GPS samples. Only changed rides need a full transfer.
class PersonalSync {
  PersonalSync(this.root, this.owner, this.rides, this.api, this.changed);

  final Directory root;
  final int owner;
  final List<SoloRide> rides;
  final Endpoint api;
  final void Function() changed;

  static const _url = '/rider/personal';
  final _deleting = <int>{};
  bool _closed = false, _repeat = false;
  Future<void>? _job;
  Timer? _retry;
  int _delay = 1;
  int generation = 0;
  bool running = false;
  String? error;

  Iterable<SoloRide> get _saved =>
      rides.where((r) => r.owner == owner && r.saved);
  Iterable<SoloRide> get legacy => _saved.where((r) => r.revision == null);
  int get pending =>
      _deleting.length +
      _saved.where((r) => r.revision != null && !r.synced).length;

  File _marker(int id) => File('${root.path}/remove-$id');

  Future<void> readRemovals() async {
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! File) continue;
      final id = int.tryParse(
        RegExp(r'^remove-(\d+)$')
                .firstMatch(entry.uri.pathSegments.last)
                ?.group(1) ??
            '',
      );
      if (id == null || id <= 0) continue;
      _deleting.add(id);
      // A crash between writing the removal intent and erasing the files.
      final dir = Directory('${root.path}/solo-$id');
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }

  /// Persist intent before removing local data. Even a first upload whose
  /// response was lost must not reappear after going back online.
  Future<void> forget(SoloRide ride) async {
    if (_closed || ride.owner != owner || !rides.contains(ride)) return;
    if (ride.revision != null && ride.saved) {
      await _marker(ride.id).writeAsString('', flush: true);
      _deleting.add(ride.id);
    }
    await _discard(ride);
    if (_deleting.isNotEmpty) unawaited(refresh(dirty: true));
  }

  Future<void> _discard(SoloRide ride) async {
    if (await ride.dir.exists()) await ride.dir.delete(recursive: true);
    if (!rides.remove(ride)) return;
    if (ride.saved) unawaited(PreviewCache.shared.forget(ride.previewIdentity));
    generation++;
    if (!_closed) changed();
  }

  /// No blanket opt-in flag. Only the journals in the reviewed set are
  /// authorised. The permission survives network failure and app restarts.
  Future<void> importLegacy(List<SoloRide> selected) async {
    try {
      for (final ride in selected) {
        if (_closed) return;
        if (ride.owner == owner &&
            ride.saved &&
            rides.contains(ride) &&
            ride.revision == null) {
          await ride.approveImport();
        }
      }
    } on IOException {
      error = 'Stockage indisponible. Les balades restent sur ce téléphone.';
      if (!_closed) changed();
      return;
    }
    await refresh(dirty: true);
  }

  Future<void> refresh({bool dirty = false}) {
    if (_closed) return Future.value();
    if (_job != null) {
      _repeat |= dirty;
      return _job!;
    }
    _retry?.cancel();
    return _job = _run().whenComplete(() => _job = null);
  }

  Future<void> _run() async {
    running = true;
    changed();
    var offline = false;
    do {
      _repeat = false;
      error = null;
      try {
        await _sync();
        _delay = 1;
      } catch (e) {
        if (_closed) return;
        offline =
            e is DioException &&
            (e.response == null || (e.response?.statusCode ?? 0) >= 500);
        error = offline
            ? 'Connexion indisponible. Nouvel essai automatique.'
            : 'Synchronisation indisponible. Copie locale conservée.';
      }
    } while (!_closed && _repeat && !offline);
    if (_closed) return;
    if (offline) {
      _retry = Timer(Duration(minutes: _delay), refresh);
      if (_delay < 16) _delay *= 2;
    }
    running = false;
    changed();
  }

  Future<Json> _request(String path, [Object? body]) async {
    if (_closed) throw StateError('Session fermée');
    final response = await api('$_url$path', body);
    if (_closed || response['owner'] != owner) {
      throw StateError('Compte modifié');
    }
    return response;
  }

  void _verify(Json data, int id, {required bool deleted}) {
    if (data['id'] != id ||
        data['deleted'] != deleted ||
        data['revision'] is! int ||
        data['revision'] < 1) {
      throw const FormatException('Réponse de synchronisation incorrecte');
    }
  }

  // A single unreadable recording must not prevent the rest of the migration.
  Future<void> _one(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      if (_closed ||
          e is StateError ||
          (e is DioException &&
              ![400, 409, 413].contains(e.response?.statusCode))) {
        rethrow;
      }
      error = 'Certaines balades n’ont pas pu être synchronisées. Copies locales conservées.';
    }
  }

  Future<void> _sync() async {
    for (final id in _deleting.toList()) {
      final result = await _request('/$id/delete', {'owner': owner});
      _verify(result, id, deleted: true);
      await _marker(id).delete();
      _deleting.remove(id);
    }
    final local = {
      for (final r in rides)
        if (r.owner == owner) r.id: r,
    };
    var after = 0;
    while (!_closed) {
      final page = await _request('?after=$after');
      final rows = page['rides'] as List;
      if (page['more'] is! bool || (rows.isEmpty && page['more'] == true)) {
        throw const FormatException();
      }
      for (final row in rows.cast<Json>()) {
        final id = row['id'] as int;
        final revision = row['revision'] as int;
        if (id <= after || revision < 1 || row['deleted'] is! bool) {
          throw const FormatException();
        }
        after = id;
        final ride = local.remove(id);
        if (_deleting.contains(id) ||
            (ride != null &&
                (!ride.saved ||
                    ride.revision == null ||
                    !rides.contains(ride)))) {
          continue;
        }
        await _one(() async {
          if (row['deleted'] == true) {
            if (ride?.revision == 0) {
              throw const FormatException('Identifiant déjà supprimé');
            }
            if (ride != null) await _discard(ride);
          } else if (ride == null ||
              revision > ride.revision! ||
              ride.missingTrack) {
            await _pull(id, revision, ride);
          } else if (!ride.synced) {
            await _push(ride);
          }
        });
      }
      if (page['more'] == false) break;
    }
    for (final ride in local.values) {
      if (_closed) return;
      if (!ride.saved || ride.revision == null || !rides.contains(ride)) {
        continue;
      }
      if (ride.revision == 0) {
        await _one(() => _push(ride));
      } else {
        // Missing from the index is not permission to erase a local copy.
        error = 'Sauvegarde introuvable. Copie locale conservée.';
      }
    }
  }

  Future<void> _push(SoloRide ride) async {
    final bike = ride.bike;
    final payload = await ride.privatePayload();
    if (!rides.contains(ride) || _deleting.contains(ride.id)) return;
    final ack = await _request('/${ride.id}', payload);
    _verify(ack, ride.id, deleted: false);
    if (!rides.contains(ride) || _deleting.contains(ride.id)) return;
    await ride.acknowledge(ack['revision'], bike);
    if (!ride.synced) _repeat = true;
  }

  Future<void> _pull(int id, int revision, SoloRide? existing) async {
    final data = await _request('/$id');
    if (_deleting.contains(id)) return;
    if (data['deleted'] == true) {
      _verify(data, id, deleted: true);
      if (existing?.revision == 0) throw const FormatException();
      if (existing != null && rides.contains(existing)) {
        await _discard(existing);
      }
      return;
    }
    _verify(data, id, deleted: false);
    final actual = data['revision'] as int;
    if (actual < revision) throw const FormatException();
    final body = data['ride'] as Json;
    if (existing == null) {
      final ride = await SoloRide.restorePrivate(root, owner, id, actual, body);
      if (_closed) return;
      rides.add(ride);
      rides.sort((a, b) => b.id.compareTo(a.id));
    } else {
      if (existing.revision == 0 && !await existing.matchesPrivate(body)) {
        throw const FormatException('Enregistrement différent');
      }
      if (_closed || !rides.contains(existing)) return;
      if (existing.missingTrack) await existing.restoreTrack(actual, body);
      // Recorded data is immutable. Merge the only editable field, preserving
      // any local reassignment made while this download was in flight.
      await existing.acknowledge(actual, body['bike'], pull: true);
      if (!existing.synced) await _push(existing);
    }
    generation++;
  }

  void close() {
    _closed = true;
    _retry?.cancel();
  }
}
