import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:hollybike/cycling/cycle_profile.dart';

import 'dart:io';

import 'package:dio/dio.dart';

import '../journey/preview/preview_cache.dart';
import '../solo/solo_ride.dart';
import 'pack.dart' show Endpoint;
import 'journal_transfer.dart';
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
  String? _generalError;
  final _errors = <int, String>{};
  final _progress = <int, JournalProgress>{};
  JournalProgress? progressFor(SoloRide ride) => _progress[ride.id];
  File _progressFile(SoloRide ride) => File('${ride.dir.path}/upload.progress');
  String? get error =>
      _generalError ??
      (_errors.isEmpty
          ? null
          : 'Certaines balades n’ont pas pu être synchronisées. Copies locales conservées.');
  String? errorFor(SoloRide ride) =>
      _errors[ride.id] ??
      (ride.synced && !ride.missingTrack ? null : _generalError);
  Iterable<SoloRide> get failed =>
      _saved.where((r) => _errors.containsKey(r.id));

  // Local-only album for a ride deleted on a different device. Never uploaded.
  final _retained = <String, File>{};
  int get retainedPhotoCount => _retained.length;
  List<File> get retainedPhotos => _retained.values.toList(growable: false);
  Future<void> deleteRetained(File file) async {
    if (_closed || _retained[file.path] != file) return;
    if (await file.exists()) await file.delete();
    _retained.remove(file.path);
    if (!_closed) changed();
  }

  Future<void> _recoverPhotos(Directory album) async {
    var hasPhotos = false;
    await for (final entry in album.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (RegExp(r'^photo-\d+\.jpg$').hasMatch(name)) {
        hasPhotos = true;
        _retained[entry.path] = entry;
      } else {
        // Remove the deleted GPS data and ride metadata even after a crash.
        await entry.delete();
      }
    }
    if (!hasPhotos && await album.list(followLinks: false).isEmpty) {
      await album.delete();
    }
  }

  Iterable<SoloRide> get _saved =>
      rides.where((r) => r.owner == owner && r.saved);
  Iterable<SoloRide> get legacy => _saved.where((r) => r.revision == null);
  int get pending =>
      _deleting.length +
      _saved.where((r) => r.revision != null && !r.synced).length;

  File _marker(int id) => File('${root.path}/remove-$id');

  Future<void> readProgress() async {
    for (final ride in _saved.where((r) => !r.synced)) {
      final progress = await savedProgress(_progressFile(ride));
      if (progress != null) _progress[ride.id] = progress;
    }
  }

  Future<void> readRemovals() async {
    await for (final entry in root.list(followLinks: false)) {
      if (entry is Directory &&
          RegExp(
            r'^retained-\d+$',
          ).hasMatch(entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty))) {
        await _recoverPhotos(entry);
        continue;
      }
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
    await _discard(ride, localConfirmation: true);
    if (_deleting.isNotEmpty) unawaited(refresh(dirty: true));
  }

  Future<void> _discard(SoloRide ride, {bool localConfirmation = false}) async {
    if (_closed || !rides.contains(ride)) return;
    if (await ride.dir.exists()) {
      if (localConfirmation) {
        await ride.dir.delete(recursive: true);
      } else {
        // Rename first. An interrupted cleanup can never restore the track
        // or lose the local-only photos, including a concurrent new photo.
        final album = Directory('${root.path}/retained-${ride.id}');
        // Never merge unrelated files if a directory is already present.
        if (await album.exists()) {
          throw const FormatException(
            'Un album existe déjà pour cette balade.',
          );
        }
        await ride.dir.rename(album.path);
        await _recoverPhotos(album);
      }
    }
    if (!rides.remove(ride)) return;
    _errors.remove(ride.id);
    _progress.remove(ride.id);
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
      _generalError =
          'Stockage indisponible. Les balades restent sur ce téléphone.';
      if (!_closed) changed();
      return;
    }
    await refresh(dirty: true);
  }

  Future<void> retry(SoloRide ride) {
    if (_closed ||
        running ||
        !rides.contains(ride) ||
        ride.owner != owner ||
        !_errors.containsKey(ride.id)) {
      return Future.value();
    }
    return _job = _run(only: ride.id).whenComplete(() => _job = null);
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

  Future<void> _run({int? only}) async {
    running = true;
    changed();
    var offline = false;
    do {
      _repeat = false;
      if (only == null) _generalError = null;
      try {
        await _sync(only);
        if (only == null) _delay = 1;
      } catch (e) {
        if (_closed) return;
        offline =
            e is DioException &&
            (e.response == null || (e.response?.statusCode ?? 0) >= 500);
        _generalError = offline
            ? 'Connexion indisponible. Nouvel essai automatique.'
            : 'Synchronisation indisponible. Copie locale conservée.';
      }
      only = null;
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
  Future<void> _one(int id, Future<void> Function() task) async {
    try {
      await task();
      _errors.remove(id);
    } catch (e) {
      if (_closed ||
          e is StateError ||
          (e is DioException &&
              ![400, 409, 413].contains(e.response?.statusCode))) {
        rethrow;
      }
      _errors[id] = 'Cette balade n’a pas pu être synchronisée. La copie locale est conservée.';
    }
  }

  Future<void> _sync(int? only) async {
    for (final id in _deleting.toList()) {
      if (only != null && id != only) continue;
      final result = await _request('/$id/delete', {'owner': owner});
      _verify(result, id, deleted: true);
      await _marker(id).delete();
      _deleting.remove(id);
    }
    final local = {
      for (final r in rides)
        if (r.owner == owner && (only == null || only == r.id)) r.id: r,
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
        if (only != null && id != only) continue;
        final ride = local.remove(id);
        if (_deleting.contains(id) ||
            (ride != null &&
                (!ride.saved ||
                    ride.revision == null ||
                    !rides.contains(ride)))) {
          continue;
        }
        await _one(id, () async {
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
        await _one(ride.id, () => _push(ride));
      } else {
        // Missing from the index is not permission to erase a local copy.
        _errors[ride.id] = 'Sauvegarde introuvable. Copie locale conservée.';
      }
    }
  }

  static Future<JournalTransfer> _transfer(
    int owner,
    int id,
    String json,
    File marker,
  ) => Isolate.run(
    () => JournalTransfer(owner, utf8.encode(json), marker, personal: id),
  );

  Future<void> _push(SoloRide ride) async {
    final bike = ride.bike;
    final cycle = ride.cycle;
    final payload = await ride.privatePayload();
    if (!rides.contains(ride) || _deleting.contains(ride.id)) return;
    final Json ack;
    if (payload.length <= JournalTransfer.partBytes) {
      ack = await _request('/${ride.id}', payload);
    } else {
      final transfer = await _transfer(
        owner,
        ride.id,
        payload,
        _progressFile(ride),
      );
      ack = await transfer.send(
        api,
        active: () =>
            !_closed && rides.contains(ride) && !_deleting.contains(ride.id),
        changed: (progress) {
          _progress[ride.id] = progress;
          changed();
        },
      );
      _progress.remove(ride.id);
    }
    _verify(ack, ride.id, deleted: false);
    if (!rides.contains(ride) || _deleting.contains(ride.id)) return;
    await ride.acknowledge(ack['revision'], bike, remoteCycle: cycle);
    if (payload.length > JournalTransfer.partBytes) {
      try {
        await _progressFile(ride).delete();
      } on IOException {
        // A missing progress hint does not invalidate a confirmed ride.
      }
    }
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
      // Never undo a local activity or equipment change while pulling fixes.
      await existing.acknowledge(
        actual,
        body['bike'],
        pull: true,
        remoteCycle: CycleProfile.read(body),
      );
      if (!existing.synced) await _push(existing);
    }
    generation++;
  }

  void close() {
    _closed = true;
    _retry?.cancel();
  }
}
