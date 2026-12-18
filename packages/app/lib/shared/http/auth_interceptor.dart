import 'package:dio/dio.dart';

import '../../auth/services/auth_persistence.dart';
import '../../auth/types/auth_session.dart';

class AuthInterceptor extends Interceptor {
  final Dio dio;
  final AuthPersistence authPersistence;

  AuthInterceptor({required this.dio, required this.authPersistence});

  static const sessionKey = 'hollybike.session';
  static const _retried = 'hollybike.retried';
  static const _implicit = 'hollybike.current';

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final key = options.extra[sessionKey] as SessionKey?;
      final session = key == null
          ? await authPersistence.currentSession
          : await authPersistence.find(key);
      if (session == null) throw StateError('Session indisponible');
      if (options.baseUrl.isEmpty) options.baseUrl = '${session.host}/api';
      if (options.uri.origin != Uri.parse(session.host).origin) {
        throw StateError('Serveur différent de celui de la session');
      }
      if (key == null && options.headers['Authorization'] != null) {
        // Never reinterpret another caller's explicit authorization as the active account.
        return handler.next(options);
      }
      if (key == null) options.extra[_implicit] = true;
      options.extra[sessionKey] = session.key;
      final ready = await authPersistence.fresh(session);
      if (session != ready) options.extra[_retried] = true;
      options.headers['Authorization'] = 'Bearer ${ready.token}';
      handler.next(options);
    } catch (error) {
      handler.reject(_failure(options, error));
    }
  }

  // Never expose the refresh request (including its payload) as the caller's error.
  DioException _failure(RequestOptions request, Object error) => DioException(
    requestOptions: request,
    type: error is DioException && error.response == null
        ? error.type
        : DioExceptionType.unknown,
    message: 'Session temporairement indisponible. Réessayez.',
  );

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    final key = request.extra[sessionKey];
    if (err.response?.statusCode != 401 ||
        key is! SessionKey ||
        request.extra[_retried] == true ||
        request.extra['skipAuthRefresh'] == true ||
        request.data is Stream ||
        request.cancelToken?.isCancelled == true) {
      return handler.next(err);
    }

    final AuthSession ready;
    try {
      final latest = await authPersistence.find(key);
      if (latest == null) return handler.next(err);
      // A late 401 might already have been handled by the GPS service or another request.
      ready = request.headers['Authorization'] == 'Bearer ${latest.token}'
          ? await authPersistence.renew(latest)
          : latest;
      if (request.extra[_implicit] == true &&
          (await authPersistence.currentSession)?.key != key) {
        return handler.next(err);
      }
    } catch (error) {
      return handler.reject(_failure(request, error));
    }

    try {
      final data = request.data;
      final headers = Map<String, dynamic>.from(request.headers)
        ..['Authorization'] = 'Bearer ${ready.token}';
      if (data is FormData) {
        headers.remove(Headers.contentTypeHeader);
        headers.remove(Headers.contentLengthHeader);
      }
      final response = await dio.fetch(
        request.copyWith(
          headers: headers,
          data: data is FormData ? data.clone() : data,
          extra: {...request.extra, _retried: true},
        ),
      );
      handler.resolve(response);
    } on DioException catch (error) {
      // A resource can reject even a valid session. Preserve its real status for the UI.
      handler.reject(error);
    } catch (error) {
      handler.reject(_failure(request, error));
    }
  }
}
