import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import '../../solo/solo_ride.dart';
import 'logbook.dart';

abstract interface class RiderSource {
  Future<Logbook> load([RiderJson? edit]);
  Future<List<RiderJson>> outlines(List<int> ids);
  void close();
}

class RiderService implements RiderSource {
  RiderService(
    this.client,
    this.session,
    this.owner, {
    this.privateRides = const [],
  });
  final List<SoloRide> privateRides;

  Iterable<SoloRide> get _local =>
      privateRides.where((r) => r.owner == owner && r.saved);
  final DioClient client;
  final SessionKey session;
  final int owner;
  final _cancel = CancelToken();

  Future<void> _check() async {
    if (_cancel.isCancelled ||
        (await client.authPersistence?.currentSession)?.key != session) {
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
      queryParameters: ids == null ? null : {'ids': ids.join(',')},
    );
    await _check();
    return response.data!;
  }

  @override
  Future<Logbook> load([RiderJson? edit]) async {
    // Negative IDs exist only on this phone. No private ID or coordinates
    // are sent to the association, even for bike changes and map outlines.
    final assignment = edit?['action'] == 'assign'
        ? edit!['journey'] as int
        : null;
    final personal = assignment != null && assignment < 0;
    final data = await _send<RiderJson>('/rider', edit: personal ? null : edit);
    if (personal) {
      if (data['owner'] != owner) throw StateError('Ce profil a changé.');
      await _local.firstWhere((r) => r.id == -assignment).assign(edit!['bike']);
    }
    final book = Logbook.fromJson({
      ...data,
      'records': [...data['records'], for (final r in _local) r.record],
    });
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
    return book;
  }

  @override
  Future<List<RiderJson>> outlines(List<int> ids) async {
    await _check();
    final remote = ids.where((id) => id > 0).toList();
    final result = <RiderJson>[];
    if (remote.isNotEmpty) {
      result.addAll(
        (await _send<List<dynamic>>(
          '/rider/outlines',
          ids: remote,
        )).cast<RiderJson>(),
      );
    }
    for (final ride in _local.where((r) => ids.contains(-r.id)).toList()) {
      try {
        result.add(await ride.outline());
      } on Exception {
        continue;
      }
    }
    return result;
  }

  @override
  void close() => _cancel.cancel();
}
