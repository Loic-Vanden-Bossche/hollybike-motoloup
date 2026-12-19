import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';

import 'logbook.dart';

abstract interface class RiderSource {
  Future<Logbook> load([RiderJson? edit]);
  Future<List<RiderJson>> outlines(List<int> ids);
  void close();
}

class RiderService implements RiderSource {
  RiderService(this.client, this.session, this.owner);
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
    final book = Logbook.fromJson(await _send<RiderJson>('/rider', edit: edit));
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
  Future<List<RiderJson>> outlines(List<int> ids) async =>
      (await _send<List<dynamic>>(
        '/rider/outlines',
        ids: ids,
      )).cast<RiderJson>();

  @override
  void close() => _cancel.cancel();
}
