/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter/services.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';

class Downloader {
  final AuthPersistence authPersistence;

  Downloader({required this.authPersistence});

  Future<void> downloadFile(
    String route,
    String fileName, {
    bool authenticate = false,
    Map<String, String> extraHeaders = const {},
  }) async {
    final saved = authenticate ? await authPersistence.currentSession : null;
    final currentSession = saved == null
        ? null
        : await authPersistence.fresh(saved);

    if (currentSession == null && authenticate) {
      throw Exception('No session found');
    }

    final url = authenticate ? '${currentSession!.host}/api$route' : route;

    final headers = authenticate
        ? {'Authorization': 'Bearer ${currentSession!.token}', ...extraHeaders}
        : extraHeaders;

    await const MethodChannel('com.hollybike/system').invokeMethod<void>(
      'download',
      {'url': url, 'headers': headers, 'name': fileName},
    );
  }
}
