import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import '../../solo/solo_ride.dart';
import 'logbook.dart';
import 'maintenance/maintenance.dart';

abstract interface class RiderSource implements MaintenanceSource {
  Future<Logbook> load([RiderJson? edit]);
  Future<List<RiderJson>> outlines(List<int> ids);
  void close();
}

abstract interface class LocalJournal {
  Future<Logbook> localBook();
}

class RiderService implements RiderSource, LocalJournal {
  RiderService(
    this.client,
    this.session,
    this.owner, {
    this.privateRides = const [],
    this.library,
  });
  final List<SoloRide> privateRides;
  final OfflineLibrary? library;

  OfflineLibrary? get verifiedLibrary {
    final lib = library;
    if (lib == null ||
        lib.closed ||
        lib.session != session ||
        lib.personalOwner != owner) {
      return null;
    }
    return lib;
  }

  Iterable<SoloRide> get _local {
    final rides = library == null
        ? privateRides
        : verifiedLibrary?.soloRides ?? const <SoloRide>[];
    return rides.where((r) => r.owner == owner && r.saved);
  }

  @override
  Future<Logbook> localBook() async {
    await library?.initialized;
    await _check();
    return Logbook.local(owner, _local.map((r) => r.record));
  }

  Future<UserJourney> details(int id) async {
    if (id <= 0) throw ArgumentError.value(id);
    final journey = UserJourney.fromJson(
      await _send<RiderJson>('/user-journeys/$id'),
    );
    if (journey.id != id) throw const FormatException('Trajet inconnu');
    return journey;
  }

  final DioClient client;
  final SessionKey session;
  final int owner;
  final _cancel = CancelToken();

  Future<void> _check() async {
    if ((await client.authPersistence?.currentSession)?.key != session ||
        _cancel.isCancelled) {
      throw StateError('Le compte a changé.');
    }
  }

  Future<T> _send<T>(String path, {RiderJson? edit, List<int>? ids}) async {
    await _check();
    final response = await client.dio.request<T>(
      path,
      options: Options(
        method: edit == null ? 'GET' : 'POST',
        extra: {AuthInterceptor.sessionKey: session},
      ),
      data: edit,
      cancelToken: _cancel,
      queryParameters: {
        if (path == '/rider') 'garage': 2,
        if (ids != null) 'ids': ids.join(','),
      },
    );
    await _check();
    return response.data!;
  }

  Future<void> correctLocal(RiderJson change) async {
    await _check();
    final ride = _local.firstWhere((r) => -r.id == change['journey']);
    await ride.correct(
      CycleProfile.read(change),
      motorcycle: change['bike'] == 0 ? null : change['bike'],
    );
    if (verifiedLibrary?.privateSync case final sync?) {
      sync.generation++;
      unawaited(sync.refresh(dirty: true));
    }
  }

  @override
  Future<Logbook> load([RiderJson? edit]) async {
    if (edit?['action'] == 'correct' && edit!['journey'] < 0) {
      await correctLocal(edit);
      return localBook();
    }
    // Keep private IDs and coordinates out of all association requests,
    // including bike changes and map outlines.
    final assignment = edit?['action'] == 'assign'
        ? edit!['journey'] as int
        : null;
    final personal = assignment != null && assignment < 0;
    final data = await _send<RiderJson>('/rider', edit: personal ? null : edit);
    if (personal) {
      if (data['owner'] != owner) throw StateError('Ce profil a changé.');
      await _local.firstWhere((r) => r.id == -assignment).assign(edit!['bike']);
      if (verifiedLibrary?.privateSync case final sync?) {
        sync.generation++;
        unawaited(sync.refresh(dirty: true));
      }
    }
    final book = Logbook.fromJson(data);
    if (book.owner != owner) throw StateError('Ce profil a changé.');
    final prefs = FuelPreferences('fuel.${session.host}.$owner');
    try {
      final values = fuelForBike(
        book.active,
        await prefs.read(),
        force: edit?['action'] == 'select',
      );
      if (values != null) await prefs.save(values);
    } catch (_) {
      // Local storage may be unavailable. The server mutation has already succeeded.
    }
    await _check();
    return withPersonal(book);
  }

  Logbook withPersonal(Logbook book) =>
      Logbook.withPersonal(book, _local.map((ride) => ride.record));

  @override
  Future<MaintenanceBook?> maintenance([int? bike, RiderJson? change]) async {
    final data = await _send<RiderJson>(
      bike == null ? '/rider/maintenance' : '/rider/maintenance/$bike',
      edit: change,
    );
    if (data['owner'] != owner) throw StateError('Ce profil a changé.');
    final book = data['book'] as RiderJson?;
    if (book == null) return null;
    if (bike != null && book['bike'] != bike) {
      throw StateError('Moto introuvable.');
    }
    return withMileage(MaintenanceBook.fromJson(book));
  }

  MaintenanceBook withMileage(MaintenanceBook book) {
    final measured = book.measured;
    final meters = _local
        .where(
          (r) =>
              r.bike == book.bike &&
              (measured == null || r.date.isAfter(measured)),
        )
        .fold<int>(0, (m, r) => m + r.meters);
    return book.withLocalMeters(meters);
  }

  @override
  Future<Uint8List> invoice(int bike, int id, String type) async {
    final document = await _send<RiderJson>(
      '/rider/maintenance/$bike/invoice/$id',
    );
    if (document['type'] != type) throw StateError('Facture modifiée.');
    return base64Decode(document['data']);
  }

  @override
  Future<List<RiderJson>> outlines(List<int> ids) async {
    await _check();
    final remote = ids.where((id) => id > 0).toList();
    final result = <RiderJson>[];
    if (remote.isNotEmpty) {
      try {
        result.addAll(
          (await _send<List<dynamic>>(
            '/rider/outlines',
            ids: remote,
          )).cast<RiderJson>(),
        );
      } on DioException {
        // A failed club batch must not hide this phone's routes.
        if (remote.length == ids.length) rethrow;
        await _check();
      }
    }
    for (final ride in _local.where((r) => ids.contains(-r.id)).toList()) {
      try {
        result.add(await ride.outline());
      } on Exception {
        continue;
      }
    }
    await _check();
    return result;
  }

  @override
  void close() => _cancel.cancel();
}
