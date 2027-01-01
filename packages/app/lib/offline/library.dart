import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/notification/background/app_notifications.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';
import 'package:hollybike/positions/background/recording_progress.dart';
import 'package:hollybike/positions/background/ride_service.dart';
import 'package:hollybike/positions/service/ride_sharing.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/profile/rider/rider_service.dart';

import '../event/trip/trip.dart';
import '../solo/solo_ride.dart';
import '../solo/solo_plan.dart';
import 'pack.dart';
import 'personal_sync.dart';
import 'recording.dart';
import 'tiles.dart';

class OfflineLibrary extends ChangeNotifier {
  final Endpoint api;
  final Future<Directory> Function() directory;
  final StartGps gps;
  final StartGps? personalGps;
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
    this.personalGps,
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
          contentType: payload is FormData
              ? Headers.multipartFormDataContentType
              : Headers.jsonContentType,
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

  final soloRides = <SoloRide>[];
  StreamController<Position>? _localGps;
  Stream<Position> get personalPositions =>
      active?.isPersonal == true ? localPositions : const Stream.empty();
  Stream<Position> get localPositions =>
      _localGps?.stream ?? const Stream.empty();
  File get _profileFile => File('${root.path}/personal-owner');
  int? _owner;
  int? get personalOwner => _owner;
  PersonalSync? privateSync;
  Future<void>? _binding;
  Directory? _privateRoot;

  Future<void> _readPersonal(Directory dir, int? owner) async {
    final entries = await dir
        .list(followLinks: false)
        .where(
          (entry) =>
              entry is Directory &&
              RegExp(
                r'^solo-\d+$',
              ).hasMatch(entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty)),
        )
        .cast<Directory>()
        .toList();
    entries.sort((a, b) => b.path.compareTo(a.path));
    for (final entry in entries) {
      if (closed) return;
      try {
        final ride = await SoloRide.read(entry, repair: _managed == null);
        if (owner == null || ride.owner == owner) soloRides.add(ride);
      } catch (_) {
        message = 'Une balade personnelle illisible a été conservée.';
      }
    }
  }

  // Club drafts live in the session directory. A fresh login may assign
  // a new device ID. Keep only a pointer under the verified server/user
  // directory, never a duplicate track or a token.
  String? _pausedFile;
  Recording? get pausedClub => recordings
      .where((log) => !log.pending && log.filename == _pausedFile)
      .firstOrNull;

  Future<bool> rememberPause(Recording log) async {
    final key = session;
    if (closed || starting || active != null || log.pending) return false;
    if (key == null) return true;
    final owner = log.isPersonal ? personalOwner : log.meta['owner'];
    if (owner is! int ||
        owner <= 0 ||
        (personalOwner != null && owner != personalOwner) ||
        (!log.isPersonal && !recordings.contains(log))) {
      return false;
    }
    try {
      final dir = personalRoot(root, key, owner);
      final marker = File('${dir.path}/paused-club');
      if (log.isPersonal) {
        if (await marker.exists()) await marker.delete();
        _pausedFile = null;
      } else {
        await dir.create(recursive: true);
        final temp = File('${marker.path}.next');
        await temp.writeAsString(
          '${accountFolder(key)}/${log.filename}',
          flush: true,
        );
        await temp.rename(marker.path);
        _pausedFile = log.filename;
      }
      return !closed && active == null;
    } on IOException {
      return false;
    }
  }

  Future<void> _restorePause(Directory dir, int owner) async {
    final marker = File('${dir.path}/paused-club');
    try {
      if (!await marker.exists()) return;
      final path = await marker.readAsString();
      if (!RegExp(r'^[a-f0-9]{64}/gps-\d+\.open$').hasMatch(path)) return;
      final name = path.split('/').last;
      _pausedFile = name;
      if (path == '${accountFolder(session!)}/$name' || pausedClub != null) {
        return;
      }
      final source = File('${root.parent.path}/$path');
      final target = File('${root.path}/$name');
      if (!await source.exists() || await target.exists()) return;
      final log = await Recording.read(source, repair: false);
      if (closed ||
          log.isPersonal ||
          log.meta['owner'] != owner ||
          journal(log.event, log.step) != null) {
        return;
      }
      // Move only the verified, explicitly paused draft. Never migrate
      // queued uploads, other event data or another member's recording.
      final resumed = await log.moveDraft(target);
      recordings.insert(0, resumed);
      await rememberPause(resumed);
    } on IOException {
      message = 'Reprise de la balade indisponible.';
    } on FormatException {
      message = 'Journal GPS illisible. Le fichier a été conservé.';
    }
  }

  Future<void> _bind(int owner) async {
    final dir = personalRoot(root, session!, owner);
    await dir.create(recursive: true);
    final sync = PersonalSync(dir, owner, soloRides, api, _update);
    await sync.readRemovals();
    await _readPersonal(dir, owner);
    await sync.readProgress();
    if (!closed) await _restorePause(dir, owner);
    if (closed) return;
    _privateRoot = dir;
    _owner = owner;
    privateSync = sync;
    _update();
    if (ready) unawaited(sync.refresh());
  }

  Future<bool> bindProfile(int owner) async {
    await initialized;
    if (closed || !ready || owner <= 0) return false;
    if (session == null) return true;
    try {
      if (_owner == null) {
        await (_binding ??= () async {
          final temp = File('${_profileFile.path}.next');
          await temp.writeAsString(owner.toString(), flush: true);
          await temp.rename(_profileFile.path);
          await _bind(owner);
        }());
      }
      return !closed && _owner == owner;
    } on IOException {
      _binding = null;
      return false;
    }
  }

  SoloRide? get personal => soloRides.where((r) => !r.saved).firstOrNull;
  // A ride deleted on another device can leave local photos without a track.
  bool get hasPersonalHistory =>
      !closed &&
      (soloRides.any((ride) => ride.saved) ||
          (privateSync?.retainedPhotoCount ?? 0) > 0);

  final packs = <int, Pack>{};
  final dayPacks = <(int, String), Pack>{};
  final _tripRevisions = <int, int>{};

  void _rememberRevision(int event, int? revision) {
    if (revision != null && revision > (_tripRevisions[event] ?? 0)) {
      _tripRevisions[event] = revision;
    }
  }

  bool outdatedTrip(Pack pack) =>
      (_tripRevisions[pack.id] ?? 0) > (pack.trip?.revision ?? 0);

  Future<TripPlan> tripFor(EventDetails details, [Object? edit]) async {
    final id = details.event.id;
    final result = TripPlan.fromJson(await api('/events/$id/trip', edit));
    if (closed || result.self != details.callerParticipation?.userId) {
      throw StateError('Compte modifié');
    }
    _rememberRevision(id, result.revision);
    _update();
    return result;
  }

  String? downloadingDay;
  Pack? copyOf(int event, String? day) =>
      day == null ? packs[event] : dayPacks[(event, day)];
  void _store(Pack pack) {
    _rememberRevision(pack.id, pack.trip?.revision);
    if (pack.day case final date?) {
      dayPacks[(pack.id, date)] = pack;
    } else {
      packs[pack.id] = pack;
    }
  }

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
  final conflicts = <Recording>{};
  StreamSubscription<Position>? _stream;
  String? _managed;
  bool get _useService =>
      Platform.isAndroid && session != null && gps == startLocalGps;
  String _journalName(Recording log) => log.isPersonal
      ? log.file.path.substring(root.parent.path.length + 1)
      : log.filename;

  Future<void> _attachJournal(Recording log, {String? existing}) async {
    final solo = log.isPersonal ? personal : null;
    BackgroundLocationFacade.localRecording = true;
    active = log;
    _localGps = StreamController<Position>.broadcast();
    final pending = <List<int>>[];
    var loading = existing != null;
    void append(List<int> fix) {
      if (log.fixes.isNotEmpty && fix.first <= log.fixes.last.first) return;
      log.fixes.add(fix);
      solo?.update();
    }

    try {
      _managed = await RideService.bindRecording(
        {
          'account': accountFolder(session!),
          'journal': _journalName(log),
          'personal': log.isPersonal,
          'owner': ?solo?.owner,
          'event': log.event,
        },
        existing: existing,
        sample: (p) {
          if (!closed &&
              active == log &&
              p.accuracy >= 0 &&
              p.accuracy < 150 &&
              DateTime.now().difference(p.timestamp).abs() <
                  const Duration(minutes: 1)) {
            _localGps?.add(p);
          }
        },
        written: (fix) {
          if (closed || active != log) return;
          if (loading) {
            pending.add(fix);
          } else {
            append(fix);
            _update();
          }
        },
        full: () => _interrupted(Recording.fullMessage),
        failed: () {
          _writeFailed = true;
          _interrupted(
            'Écriture GPS interrompue. Vérifiez le journal avant de reprendre.',
          );
        },
      );
      if (existing != null) {
        final copy = await Recording.read(log.file, repair: false);
        for (final fix in copy.fixes.skip(log.fixes.length)) {
          append(fix);
        }
        for (final fix in pending) {
          append(fix);
        }
        loading = false;
      }
      if (closed || active != log) await _stop();
    } catch (_) {
      await _stop();
      rethrow;
    }
  }

  Future<void> _writing = Future.value();
  bool _writeFailed = false;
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
      final liveLog = _useService
          ? await RideService.lookup('peekLocal', accountFolder(session!))
          : null;
      _managed = liveLog?['id'];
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
            if (copyOf(pack.id, pack.day) != null) {
              await entry.delete(recursive: true);
            } else {
              _store(pack);
            }
          }
        } else if (entry is File &&
            RegExp(r'^gps-\d+\.(open|ready)$').hasMatch(name)) {
          try {
            recordings.add(
              await Recording.read(entry, repair: !tracking && liveLog == null),
            );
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
      // A fresh login may issue a new device ID. Reopen a private journal
      // offline only if this exact session has already verified the profile.
      if (session == null) {
        await _readPersonal(root, null);
      } else if (await _profileFile.exists()) {
        final owner = int.tryParse(await _profileFile.readAsString());
        if (owner != null && owner > 0) await _bind(owner);
      }
      if (liveLog != null && !closed) {
        final journal = [...recordings, ?personal?.journal]
            .where((entry) => _journalName(entry) == liveLog['journal'])
            .firstOrNull;
        if (journal != null) {
          try {
            await _attachJournal(journal, existing: liveLog['id']);
          } catch (_) {
            message =
                'Reprise GPS indisponible. Le journal reste sur le téléphone.';
          }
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

  // A journal has its own files and identifies its original route. Updating
  // or removing a map must never erase, retarget or send the journal.
  bool canChangeMap(int event) =>
      !closed &&
      !starting &&
      active?.event != event &&
      !recordings.any(
        (log) => log.event == event && log.shared && !log.pending,
      );

  Future<void> download(int event, {String? day}) async {
    if (!ready || closed || downloading != null || !canChangeMap(event)) {
      return;
    }
    downloading = event;
    downloadingDay = day;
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
      ).build(stage, details, day: day);
      status('Sauvegarde', 1);
      final old = copyOf(event, day);
      if (old != null &&
          !pack.complete &&
          (old.complete || pack.missing.any((m) => !old.missing.contains(m)))) {
        message = 'Mise à jour incomplète. Copie précédente conservée.';
        return;
      }
      // The public road network has its own date and coverage. Copy it
      // before replacing a pack, even if the new route later needs an extension.
      if (old != null && old.owner == pack.owner) {
        final network = File('${old.dir.path}/rescue.bin');
        if (await network.exists()) {
          await network.copy('${stage.path}/rescue.bin');
          status('Sauvegarde', 1);
        }
      }
      final dest = await stage.rename('${root.path}/ride-$stamp');
      _store(Pack(dest, pack.data));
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
      downloadingDay = null;
      _update();
    }
  }

  Future<void> remove(Pack pack) async {
    if (downloading == pack.id ||
        !canChangeMap(pack.id) ||
        copyOf(pack.id, pack.day) != pack) {
      return;
    }
    try {
      await pack.dir.delete(recursive: true);
      if (pack.day case final date?) {
        dayPacks.remove((pack.id, date));
      } else {
        packs.remove(pack.id);
      }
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

  Future<Recording> prepareLive(
    EventDetails details, {
    CycleProfile? cycle,
  }) async {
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
      if (previous == null && (cycle?.activity ?? 'moto') != details.activity) {
        throw StateError('Choisissez la monture de cette étape.');
      }
      final open = sharedDraft(id);
      if (open != null && open != previous) {
        throw StateError('Terminez le trajet précédent dans Hors connexion.');
      }
      final route = details.currentJourney?.id;
      if (previous != null &&
          (!previous.shared ||
              previous.pending ||
              previous.meta['owner'] != owner ||
              (previous.meta['activity'] ?? 'moto') != details.activity ||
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
            cycle: cycle?.toJson(),
            bike: cycle != null
                ? 0
                : await (bikeFor?.call(owner) ?? departureBike(key, owner)),
            route: route,
            revision: details.event.updatedAt.millisecondsSinceEpoch,
          );
      if (closed) throw StateError('Compte modifié');
      if (previous == null) recordings.add(log);
      await RideSharing(key, id).prepare(
        journal: log.filename,
        start: details.event.startDate.millisecondsSinceEpoch,
        end: details.event.endDate?.millisecondsSinceEpoch,
      );
      if (closed) throw StateError('Compte modifié');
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
        log.refreshFrom(copy);
      } on IOException {
        continue;
      }
    }
    _update();
  }

  Future<void> startPersonal(int owner, SoloPlan plan, String title) async {
    if (!ready ||
        closed ||
        starting ||
        active != null ||
        personal != null ||
        owner <= 0) {
      return;
    }
    await _startLocal(0, null, () async {
      if (!await bindProfile(owner) || personal != null) {
        throw const FormatException('Carnet privé indisponible.');
      }
      final key = session;
      final bike = plan.cycle != null
          ? 0
          : key == null
          ? await bikeFor?.call(owner)
          : await departureBike(key, owner);
      if (closed) throw StateError('Compte modifié');
      final ride = await SoloRide.begin(
        _privateRoot ?? root,
        owner,
        bike == 0 ? null : bike,
        plan,
        title,
      );
      soloRides.insert(0, ride);
      return ride.journal!;
    }, solo: true);
  }

  Future<void> resumePersonal(SoloRide ride) async {
    if (closed || starting || active != null || ride != personal || ride.full) {
      return;
    }
    final log = ride.journal!;
    await _startLocal(
      0,
      null,
      () async {
        await ride.markResume();
        return log;
      },
      resume: log,
      solo: true,
    );
  }

  Future<void> pausePersonal(SoloRide ride) async {
    final log = ride.journal;
    if (ride == personal &&
        log != null &&
        await pauseRecording(log) &&
        _useService &&
        !closed) {
      unawaited(
        AppNotifications.pauseCard(
          session!,
          ride.id,
          ride.owner,
          meters: ride.meters,
          seconds: ride.seconds,
        ),
      );
    }
  }

  /// Keep the .open journal under the original account. Never seal or upload
  /// a ride just because its owner wants to switch accounts.
  Future<bool> pauseRecording(Recording log) async {
    if (closed || starting || active != log) return false;
    starting = true;
    _update();
    try {
      await _stop();
      return !_writeFailed && !closed;
    } finally {
      starting = false;
      _update();
    }
  }

  Future<void> savePersonal(SoloRide ride, {String? title}) async {
    if (closed || starting || ride != personal) return;
    starting = true;
    try {
      if (active == ride.journal) {
        await _stop();
        if (_writeFailed || closed) return;
      }
      await ride.complete(title: title);
      if (privateSync case final sync?) {
        sync.generation++;
        unawaited(sync.refresh(dirty: true));
      }
      if (_useService) unawaited(AppNotifications.clearPause());
      unawaited(
        AppNotifications.saved(
          session,
          solo: ride.id,
          owner: ride.owner,
          meters: ride.meters,
          seconds: ride.seconds,
          ascent: ride.ascent,
        ),
      );
      message = null;
    } finally {
      starting = false;
      _update();
    }
  }

  Future<void> removePersonal(SoloRide ride) async {
    if (closed || starting || !soloRides.contains(ride)) return;
    starting = true;
    try {
      if (!ride.saved && active == ride.journal) await _stop();
      if (privateSync case final sync?) {
        await sync.forget(ride);
      } else {
        await ride.dir.delete(recursive: true);
        soloRides.remove(ride);
        if (ride.saved) {
          unawaited(PreviewCache.shared.forget(ride.previewIdentity));
        }
      }
      if (!ride.saved && _useService) unawaited(AppNotifications.clearPause());
    } finally {
      starting = false;
      _update();
    }
  }

  Future<void> start(Pack pack, int index, {CycleProfile? cycle}) async {
    if (pack.rest) return;
    if (pack.steps.isNotEmpty && (index < 0 || index >= pack.steps.length)) {
      return;
    }
    final step = pack.steps.isEmpty ? null : pack.steps[index];
    final id = step?['id'] as int?;
    if ((cycle?.activity ?? 'moto') !=
        (step?['activity'] ?? pack.data['activity'] ?? 'moto')) {
      message = 'Choisissez la monture de cette étape.';
      _update();
      return;
    }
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
        cycle: cycle?.toJson(),
        bike: cycle != null
            ? 0
            : session == null
            ? null
            : await departureBike(session!, pack.owner),
      ),
    );
  }

  // A journal survives removal of the map pack and later itinerary edits.
  // Local resume never grants permission to share positions with the group.
  Future<void> resumeLocal(Recording log) async {
    if (!recordings.contains(log) || log.pending || log.full) {
      return;
    }
    await _startLocal(log.event, log.step, () async => log, resume: log);
  }

  Future<void> _startLocal(
    int event,
    int? id,
    Future<Recording> Function() open, {
    Recording? resume,
    bool solo = false,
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
      if (_useService) await authorizeLocalGps();
      final stream = _useService
          ? null
          : await (solo ? personalGps ?? gps : gps)();
      if (closed) return;
      if (resume != null) {
        final copy = await Recording.read(resume.file);
        resume.refreshFrom(copy);
        await resume.startSection();
      }
      final log = await open();
      if (closed) return;
      if (!solo && resume == null) recordings.add(log);
      _writeFailed = false;
      if (stream == null) {
        await _attachJournal(log);
        unawaited(AppNotifications.clearPause());
        return;
      }
      active = log;
      _localGps = StreamController<Position>.broadcast();
      log.startMotion();
      _stream = stream.listen(
        (position) {
          if (active != log || closed) return;
          if (position.accuracy >= 0 &&
              position.accuracy < 150 &&
              DateTime.now().difference(position.timestamp).abs() <
                  const Duration(minutes: 1)) {
            _localGps?.add(position);
          }
          _writing = _writing
              .then((_) async {
                if (log.full) return;
                // Guidance uses every fix, while the durable journal keeps
                // its existing five-second budget for long rides.
                if (log.fixes.isNotEmpty &&
                    position.timestamp.millisecondsSinceEpoch -
                            log.fixes.last.first <
                        4500) {
                  return;
                }
                if (DateTime.now().difference(position.timestamp).abs() >
                    const Duration(minutes: 2)) {
                  return;
                }
                if (await log.append(position)) {
                  if (solo) personal?.update();
                  _update();
                }
                if (log.full) _interrupted(Recording.fullMessage);
              })
              .catchError((Object error) {
                _writeFailed = true;
                message =
                    'Écriture GPS interrompue. Vérifiez l’espace disponible.';
                _interrupted(message!);
              });
        },
        onError: (_) =>
            _interrupted('Signal GPS interrompu. Reprenez le trajet.'),
        onDone: () {
          if (active == log) _interrupted('Enregistrement interrompu.');
        },
      );
    } catch (e) {
      await active?.stopMotion();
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
    if (closed || active == null) return;
    message = text;
    starting = true;
    unawaited(
      _stop().whenComplete(() {
        starting = false;
        _update();
      }),
    );
    _update();
  }

  Future<void> _stop() async {
    final log = active;
    final id = _managed;
    _managed = null;
    active = null;
    unawaited(_localGps?.close());
    _localGps = null;
    final s = _stream;
    _stream = null;
    try {
      await log?.stopMotion();
      if (id != null && log != null) {
        await RideService.stopRecording(id);
        // Include writes which were in flight when Stop was pressed.
        final copy = await Recording.read(log.file, repair: false);
        log.fixes.addAll(copy.fixes.skip(log.fixes.length));
        if (log.isPersonal) personal?.update();
      }
      await s?.cancel();
    } catch (_) {
      _writeFailed = true;
      message = 'Arrêt du GPS non confirmé. Vérifiez la balade.';
    } finally {
      await _writing;
      BackgroundLocationFacade.localRecording = false;
    }
  }

  Future<void> finish(Recording log) async {
    if (log.isPersonal || log.pending || starting || closed) return;
    starting = true;
    try {
      if (log == active) {
        await _stop();
        if (_writeFailed || closed) return;
      }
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
      final stats = RecordingProgress().take(
        sealed.fixes,
        breaks: sealed.gaps.toSet(),
      );
      unawaited(
        AppNotifications.saved(
          session,
          event: sealed.event,
          meters: stats == null ? null : (stats['distance'] as num) * 1000,
          seconds: stats == null ? null : (stats['durationMs'] as int) ~/ 1000,
          ascent: stats?['ascentMeters'] as num?,
        ),
      );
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

  Future<EventDetails> compareJournal(Recording log) async {
    if (closed || !recordings.contains(log)) throw StateError('Compte modifié');
    final details = EventDetails.fromJson(
      await api('/events/${log.event}/details'),
    );
    if (closed ||
        !recordings.contains(log) ||
        details.event.id != log.event ||
        details.callerParticipation?.userId != log.meta['owner']) {
      throw StateError('Compte modifié');
    }
    return details;
  }

  Future<void> discard(Recording log) async {
    if (log.isPersonal ||
        log == sending ||
        starting ||
        (log.shared && await live())) {
      return;
    }
    try {
      recordings.remove(log);
      if (log == active) await _stop();
      await log.erase();
      errors.remove(log);
      conflicts.remove(log);
      message = null;
    } on IOException {
      recordings.add(log);
      message = 'Suppression impossible.';
    }
    _update();
  }

  Future<void> sync({bool manual = false, Recording? only}) async {
    if (closed || !ready) return;
    final personal = only == null ? privateSync?.refresh() : null;
    if (_syncing) {
      await personal;
      return;
    }
    _timer?.cancel();
    _syncing = true;
    try {
      for (final log in recordings.toList()) {
        if (!log.pending ||
            only != null && only != log ||
            closed ||
            !recordings.contains(log) ||
            (!manual && errors.containsKey(log))) {
          continue;
        }
        sending = log;
        errors.remove(log);
        conflicts.remove(log);
        _update();
        try {
          await log.sync(
            api,
            () => !closed && recordings.contains(log),
            _update,
          );
          if (closed) return;
          await File('${root.path}/sent-${log.event}-${log.step ?? 0}')
              .create();
          completed.add((log.event, log.step));
          await log.erase();
          recordings.remove(log);
          if (onSent != null) {
            unawaited(onSent!(log.event).catchError((Object _) {}));
          }
          message = 'Trajet synchronisé · Retrouvez-le dans votre carnet.';
        } catch (e) {
          final status = e is DioException ? e.response?.statusCode : null;
          if ([400, 403, 404, 409, 413].contains(status)) {
            if (status == 409) conflicts.add(log);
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
    await personal;
  }

  @override
  void dispose() {
    closed = true;
    privateSync?.close();
    cancel();
    close?.call();
    _timer?.cancel();
    if (active != null) unawaited(_stop());
    super.dispose();
  }
}
