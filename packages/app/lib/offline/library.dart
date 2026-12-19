import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/profile/rider/rider_service.dart';

import 'pack.dart';
import 'recording.dart';
import 'tiles.dart';

class OfflineLibrary extends ChangeNotifier {
  final Endpoint api;
  final Future<Directory> Function() directory;
  final StartGps gps;
  final Future<bool> Function() live;
  final VoidCallback? close;
  final Fetch? fetch;
  final SessionKey? session;
  final Future<int> Function(int)? bikeFor;
  final Future<void> Function(int)? onSent;
  OfflineLibrary({
    required this.api,
    required this.directory,
    required this.live,
    this.gps = startLocalGps,
    this.close,
    this.fetch,
    this.session,
    this.bikeFor,
    this.onSent,
  });

  factory OfflineLibrary.forUser(
    DioClient client,
    SessionKey session,
    BackgroundLocationFacade facade, {
    Future<void> Function(int)? onSent,
  }) {
    final token = CancelToken();
    Future<Json> send(String path, [Object? payload]) async {
      if ((await client.authPersistence?.currentSession)?.key != session) {
        throw StateError('Compte modifié');
      }
      final response = await client.dio.request<Json>(
        path,
        data: payload,
        cancelToken: token,
        options: Options(
          method: payload == null ? 'GET' : 'POST',
          contentType: 'application/json',
          extra: {AuthInterceptor.sessionKey: session},
          receiveTimeout: const Duration(seconds: 40),
          sendTimeout: const Duration(seconds: 30),
          connectTimeout: const Duration(seconds: 12),
        ),
      );
      return response.data!;
    }

    return OfflineLibrary(
      api: send,
      close: token.cancel,
      live: facade.isTrackingRunning,
      session: session,
      bikeFor: (owner) async {
        final rider = RiderService(client, session, owner);
        try {
          final book = await rider.load().timeout(const Duration(seconds: 3));
          return book.active?.id ?? 0;
        } catch (_) {
          return departureBike(session, owner);
        } finally {
          rider.close();
        }
      },
      onSent: onSent,
      directory: () => recordingRoot(session),
    );
  }

  final packs = <int, Pack>{};
  final recordings = <Recording>[];
  final errors = <Recording, String>{};
  final completed = <(int, int?)>{};
  late final Directory root;
  int? downloading;
  String? message;
  bool ready = false, closed = false, _canceled = false, starting = false;
  String task = '';
  double progress = 0;
  PublicFiles? _files;
  Recording? active, sending;
  StreamSubscription<Position>? _stream;
  Future<void> _writing = Future.value();
  Timer? _timer;
  bool _syncing = false;
  void _update() {
    if (!closed) notifyListeners();
  }

  final _initialized = Completer<void>();
  Future<void> get initialized => _initialized.future;
  Future<void> restore() async {
    try {
      await _restore();
    } finally {
      if (!_initialized.isCompleted) _initialized.complete();
    }
  }

  Future<void> _restore() async {
    try {
      final tracking = await live().catchError((_) => true);
      root = await directory();
      await root.create(recursive: true);
      final dirs = (await root.list(followLinks: false).toList())
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final entry in dirs) {
        if (closed) return;
        final name = entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
        if (entry is Directory && RegExp(r'^stage-\d+$').hasMatch(name)) {
          await entry.delete(recursive: true);
        } else if (entry is Directory && RegExp(r'^ride-\d+$').hasMatch(name)) {
          final pack = await Pack.open(entry);
          if (pack != null) {
            if (packs.containsKey(pack.id)) {
              await entry.delete(recursive: true);
            } else {
              packs[pack.id] = pack;
            }
          }
        } else if (entry is File &&
            RegExp(r'^gps-\d+\.(open|ready)$').hasMatch(name)) {
          try {
            recordings.add(await Recording.read(entry, repair: !tracking));
          } catch (_) {
            message =
                'Un journal GPS illisible a été conservé sur le téléphone.';
          }
        } else if (entry is File && RegExp(r'^sent-\d+-\d+$').hasMatch(name)) {
          final parts = name.split('-');
          completed.add((
            int.parse(parts[1]),
            parts[2] == '0' ? null : int.parse(parts[2]),
          ));
        }
      }
      ready = true;
    } catch (_) {
      message = 'Accès au stockage indisponible.';
    }
    _update();
    if (ready) unawaited(sync());
  }

  void cancel() {
    _canceled = true;
    _files?.close();
  }

  Future<void> download(int event) async {
    if (!ready ||
        closed ||
        downloading != null ||
        starting ||
        recordings.any((r) => r.event == event)) {
      return;
    }
    downloading = event;
    _canceled = false;
    message = null;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final stage = Directory('${root.path}/stage-$stamp');
    final files = _files = PublicFiles();
    void status(String label, double fraction) {
      if (_canceled || closed) throw StateError('Annulé');
      task = label;
      progress = fraction;
      _update();
    }

    try {
      status('Rendez-vous et étapes', 0);
      final details = EventDetails.fromJson(
        await api('/events/$event/details'),
      );
      if (details.event.id != event) throw const FormatException();
      final owner = details.callerParticipation?.userId;
      if (owner != null && bikeFor != null) await bikeFor!(owner);
      status('Préparation', .03);
      final pack = await PackDownload(
        api,
        fetch ?? files.read,
        status,
      ).build(stage, details);
      status('Sauvegarde', 1);
      final old = packs[event];
      if (old != null &&
          !pack.complete &&
          (old.complete || pack.missing.any((m) => !old.missing.contains(m)))) {
        message = 'Mise à jour incomplète. Copie précédente conservée.';
        return;
      }
      final dest = await stage.rename('${root.path}/ride-$stamp');
      packs[event] = Pack(dest, pack.data);
      if (old != null) {
        try {
          if (await old.dir.exists()) await old.dir.delete(recursive: true);
        } on IOException {
          // Restore keeps the newest committed version after a cleanup failure.
        }
      }
      message = pack.complete
          ? 'Balade enregistrée sur ce téléphone.'
          : 'Copie partielle · ${pack.missing.join(' · ')}';
    } catch (_) {
      message = _canceled ? 'Téléchargement annulé.' : 'Téléchargement impossible. Vérifiez le réseau, votre inscription et l’espace disponible.';
    } finally {
      files.close();
      _files = null;
      try {
        if (await stage.exists()) await stage.delete(recursive: true);
      } on IOException {
        /* Reclaimed on restart. */
      }
      downloading = null;
      _update();
    }
  }

  Future<void> remove(Pack pack) async {
    if (downloading == pack.id || recordings.any((r) => r.event == pack.id)) {
      return;
    }
    try {
      await pack.dir.delete(recursive: true);
      packs.remove(pack.id);
      message = null;
    } on IOException {
      message = 'Suppression impossible.';
    }
    _update();
  }

  Recording? journal(int event, int? step) =>
      recordings.where((r) => r.event == event && r.step == step).firstOrNull;

  Recording? sharedDraft(int event) => recordings
      .where((r) => r.event == event && r.shared && !r.pending)
      .firstOrNull;

  Future<Recording> prepareLive(EventDetails details) async {
    final key = session;
    final owner = details.callerParticipation?.userId;
    if (closed ||
        !ready ||
        starting ||
        active != null ||
        owner == null ||
        key == null) {
      throw StateError('GPS non disponible');
    }
    starting = true;
    try {
      if (await live() || closed) throw StateError('GPS déjà en cours');
      final id = details.event.id, step = details.currentStepId;
      final previous = journal(id, step);
      final open = sharedDraft(id);
      if (open != null && open != previous) {
        throw StateError('Terminez le trajet précédent dans Hors connexion.');
      }
      final route = details.currentJourney?.id;
      if (previous != null &&
          (!previous.shared ||
              previous.pending ||
              previous.meta['owner'] != owner ||
              previous.meta['route'] != route)) {
        throw StateError('Terminez le trajet précédent dans Hors connexion.');
      }
      final log =
          previous ??
          await Recording.begin(
            root,
            owner,
            id,
            step,
            details.event.name,
            shared: true,
            bike: await (bikeFor?.call(owner) ?? departureBike(key, owner)),
            route: route,
            revision: details.event.updatedAt.millisecondsSinceEpoch,
          );
      if (closed) throw StateError('Compte modifié');
      if (previous == null) recordings.add(log);
      await log.select(key);
      return log;
    } finally {
      starting = false;
      _update();
    }
  }

  // The Android foreground service writes this same file in a second isolate.
  Future<void> reloadLive() async {
    if (!ready || closed) return;
    for (final log in recordings.toList()) {
      if (!log.shared || log.pending || log == active) continue;
      try {
        final copy = await Recording.read(log.file, repair: false);
        if (!recordings.contains(log) || closed || log == active) continue;
        log.fixes
          ..clear()
          ..addAll(copy.fixes);
      } on IOException {
        continue;
      }
    }
    _update();
  }

  Future<void> start(Pack pack, int index) async {
    if (pack.steps.isNotEmpty && (index < 0 || index >= pack.steps.length)) {
      return;
    }
    final step = pack.steps.isEmpty ? null : pack.steps[index];
    final id = step?['id'] as int?;
    if (step?['locked'] == true) {
      message = 'Un enregistrement existe déjà pour cette étape.';
      _update();
      return;
    }
    await _startLocal(
      pack.id,
      id,
      () async => Recording.begin(
        root,
        pack.owner,
        pack.id,
        id,
        step?['name'] ?? pack.title,
        route: step?['route'],
        revision: pack.data['revision'] as int?,
        bike: session == null
            ? null
            : await departureBike(session!, pack.owner),
      ),
    );
  }

  // A journal survives removal of the map pack and later itinerary edits.
  // Local resume never grants permission to share positions with the group.
  Future<void> resumeLocal(Recording log) async {
    if (!recordings.contains(log) || log.pending || log.fixes.length >= 16000) {
      return;
    }
    await _startLocal(log.event, log.step, () async => log, resume: log);
  }

  Future<void> _startLocal(
    int event,
    int? id,
    Future<Recording> Function() open, {
    Recording? resume,
  }) async {
    if (closed || starting || active != null || downloading == event) return;
    starting = true;
    message = null;
    _update();
    try {
      if (completed.contains((event, id)) ||
          recordings.any(
            (r) => r.event == event && r.step == id && r != resume,
          )) {
        throw const FormatException(
          'Un enregistrement existe déjà pour cette étape.',
        );
      }
      if (await live()) {
        throw const FormatException(
          'Arrêtez le suivi en direct avant de démarrer le GPS local.',
        );
      }
      if (closed) return;
      BackgroundLocationFacade.localRecording = true;
      final stream = await gps();
      if (closed) return;
      if (resume != null) {
        final copy = await Recording.read(resume.file);
        resume.fixes
          ..clear()
          ..addAll(copy.fixes);
      }
      final log = await open();
      if (closed) return;
      if (resume == null) recordings.add(log);
      active = log;
      _stream = stream.listen(
        (position) {
          if (active != log || closed) return;
          _writing = _writing
              .then((_) async {
                if (DateTime.now().difference(position.timestamp).abs() >
                    const Duration(minutes: 2)) {
                  return;
                }
                if (await log.append(position)) _update();
                if (log.fixes.length >= 16000) {
                  _interrupted(
                    'Limite de 16 000 points atteinte. Terminez le trajet.',
                  );
                }
              })
              .catchError(
                (Object error) => _interrupted(
                  'Écriture GPS interrompue. Vérifiez l’espace disponible.',
                ),
              );
        },
        onError: (_) =>
            _interrupted('Signal GPS interrompu. Reprenez le trajet.'),
        onDone: () {
          if (active == log) _interrupted('Enregistrement interrompu.');
        },
      );
    } catch (e) {
      active = null;
      message = e is FormatException
          ? e.message
          : 'Impossible de démarrer le GPS.';
    } finally {
      if (active == null) BackgroundLocationFacade.localRecording = false;
      starting = false;
      _update();
    }
  }

  void _interrupted(String text) {
    message = text;
    unawaited(_stop());
    _update();
  }

  Future<void> _stop() async {
    active = null;
    final s = _stream;
    _stream = null;
    await s?.cancel();
    await _writing;
    BackgroundLocationFacade.localRecording = false;
  }

  Future<void> finish(Recording log) async {
    if (log.pending || starting || closed) return;
    starting = true;
    try {
      if (log == active) await _stop();
      if (log.shared) {
        if (await live()) {
          message = 'Arrêtez le partage en direct avant de terminer.';
          return;
        }
        await reloadLive();
      }
      if (log.fixes.length < 2) {
        message = 'Deux points GPS au minimum sont nécessaires.';
        return;
      }
      final sealed = await log.finish();
      recordings[recordings.indexOf(log)] = sealed;
      message =
          'Trajet conservé sur le téléphone en attendant la synchronisation.';
      unawaited(sync());
    } on IOException {
      message = 'Impossible de terminer le trajet. Réessayez.';
    } finally {
      starting = false;
      _update();
    }
  }

  Future<void> discard(Recording log) async {
    if (log == sending || starting || (log.shared && await live())) return;
    try {
      recordings.remove(log);
      if (log == active) await _stop();
      await log.file.delete();
      errors.remove(log);
      message = null;
    } on IOException {
      recordings.add(log);
      message = 'Suppression impossible.';
    }
    _update();
  }

  Future<void> sync({bool manual = false}) async {
    if (closed || !ready || _syncing) return;
    _timer?.cancel();
    _syncing = true;
    try {
      for (final log in recordings.toList()) {
        if (!log.pending ||
            closed ||
            !recordings.contains(log) ||
            (!manual && errors.containsKey(log))) {
          continue;
        }
        sending = log;
        errors.remove(log);
        _update();
        try {
          await log.upload((content) => api('/rider/recordings', content));
          if (closed) return;
          await File('${root.path}/sent-${log.event}-${log.step ?? 0}')
              .create();
          completed.add((log.event, log.step));
          await log.file.delete();
          recordings.remove(log);
          if (onSent != null) {
            unawaited(onSent!(log.event).catchError((Object _) {}));
          }
          message = 'Trajet synchronisé · Retrouvez-le dans votre carnet.';
        } catch (e) {
          final status = e is DioException ? e.response?.statusCode : null;
          if ([400, 403, 404, 409, 413].contains(status)) {
            errors[log] = status == 409
                ? 'Étape modifiée ou trajet déjà enregistré. Copie locale conservée.'
                : 'Envoi refusé. Vérifiez votre inscription ou exportez le GPX.';
          } else {
            message = 'En attente du réseau. Nouvel essai automatique.';
            break;
          }
        } finally {
          sending = null;
          _update();
        }
      }
    } finally {
      _syncing = false;
      if (!closed &&
          recordings.any((r) => r.pending && !errors.containsKey(r))) {
        _timer = Timer(const Duration(minutes: 1), sync);
      }
    }
  }

  @override
  void dispose() {
    closed = true;
    cancel();
    close?.call();
    _timer?.cancel();
    if (active != null) unawaited(_stop());
    super.dispose();
  }
}
