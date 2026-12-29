import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RoadbookService {
  final DioClient client;
  final SessionKey account;
  final String? draftKey;
  final _cancel = CancelToken();

  RoadbookService(this.client, this.account, int eventId, int? userId)
    : draftKey = userId == null
          ? null
          : 'roadbook.v1.${account.host}.$userId.$eventId';

  Future<bool> active() async =>
      (await client.authPersistence?.currentSession)?.key == account;

  Future<Map<String, dynamic>?> read() async {
    if (draftKey == null) return null;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(draftKey!);
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  // Only keep the editable inputs. Never cache HTTP responses or credentials.
  Future<bool> save(Map draft) async {
    if (draftKey == null || !await active()) return false;
    final raw = jsonEncode(draft);
    if (raw.length > 32000) return false;
    final store = await SharedPreferences.getInstance();
    return store.setString(draftKey!, raw);
  }

  Future<Map<String, dynamic>?> conditions() async {
    if (!await active()) return null;
    final response = await client.dio.get<Map<String, dynamic>>(
      '/roadbooks/conditions',
      cancelToken: _cancel,
      options: Options(
        extra: {AuthInterceptor.sessionKey: account},
        receiveTimeout: const Duration(seconds: 18),
      ),
    );
    return response.data;
  }

  Future<Map<String, dynamic>> route(Map request) async {
    try {
      if (!await active()) {
        return {'error': 'Compte modifié. Rouvrez la sortie.'};
      }
      final response = await client.dio.post<Map<String, dynamic>>(
        '/roadbooks/leg',
        data: request,
        cancelToken: _cancel,
        options: Options(
          extra: {AuthInterceptor.sessionKey: account},
          receiveTimeout: const Duration(seconds: 35),
        ),
      );
      if (request['activity'] != null &&
          request['activity'] != 'moto' &&
          response.data?['cycle'] is! Map) {
        return {'error': 'Calcul vélo indisponible sur ce serveur.'};
      }
      return response.data!;
    } on DioException catch (e) {
      return {
        if (e.response?.statusCode == 422) 'unroutable': true,
        'error': switch (e.response?.statusCode) {
          400 => 'Vérifiez les deux points de passage',
          422 =>
            'Aucune route compatible. Vérifiez les points et les exclusions',
          503
              when request['activity'] != null &&
                  request['activity'] != 'moto' =>
            'Calcul vélo non configuré. Importez un GPX ou contactez le club.',
          429 => 'Calculs en cours, patientez un instant',
          _ => 'Service de calcul indisponible',
        },
      };
    }
  }

  void close() => _cancel.cancel();
}

Map<String, dynamic>? publishedRoadbook(String source) {
  final feature = jsonDecode(source);
  if (feature is! Map<String, dynamic> || feature['type'] != 'Feature') {
    return null;
  }
  final properties = feature['properties'];
  final book = properties is Map ? properties['roadbook'] : null;
  if (book is! Map || book['version'] != 1 || book['doc'] is! Map) return null;
  final geometry = feature['geometry'];
  if (geometry is! Map || geometry['type'] != 'LineString') return null;
  final points = geometry['coordinates'];
  if (points is! List || points.length < 2 || points.length > 90000) {
    return null;
  }
  return feature;
}
