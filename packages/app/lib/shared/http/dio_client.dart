/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';

import 'auth_interceptor.dart';

class DioClient {
  final Dio dio;
  final AuthPersistence? authPersistence;
  final String? host;

  DioClient({this.authPersistence, this.host}) : dio = Dio() {
    if (kDebugMode && authPersistence == null) {
      dio.interceptors.add(
        LogInterceptor(
          requestBody: false,
          responseBody: false,
          requestHeader: false,
          responseHeader: false,
        ),
      );
    }

    if (host != null) {
      dio.options.baseUrl = host!;
    }

    if (authPersistence is AuthPersistence) {
      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          authPersistence: authPersistence as AuthPersistence,
        ),
      );
    }
  }

  void addInterceptor(Interceptor interceptor) {
    dio.interceptors.add(interceptor);
  }
}
