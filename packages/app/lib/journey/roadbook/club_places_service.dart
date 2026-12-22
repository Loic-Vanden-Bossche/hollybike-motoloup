import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

/// The local map never receives a credential or a URL to a private image.
class ClubPlacesService {
  ClubPlacesService(this.client, this.session);
  final DioClient client;
  final SessionKey session;
  final _cancel = CancelToken();

  void close() => _cancel.cancel();

  Future<bool> _active() async =>
      !_cancel.isCancelled &&
      (await client.authPersistence?.currentSession)?.key == session;

  Future<Object?> perform(Map input) async {
    const changed = {'error': 'Compte modifié. Rouvrez la carte.'};
    try {
      if (!await _active()) return changed;
      final id = input['id'];
      final options = Options(
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 18),
      );
      Object? data;
      switch (input['op']) {
        case 'locations':
          data = (await client.dio.get(
            '/places/locations',
            options: options,
            cancelToken: _cancel,
          )).data;
        case 'directions':
          final point = input['point'];
          if (point is! List ||
              point.length != 2 ||
              !point.every((v) => v is num && v.isFinite) ||
              (point[0] as num).abs() > 180 ||
              (point[1] as num).abs() > 85) {
            return null;
          }
          final url = Uri.https('www.google.com', '/maps/dir/', {
            'api': '1',
            'destination': '${point[1]},${point[0]}',
          });
          return await launchUrl(url, mode: LaunchMode.externalApplication);
        case 'list':
          final cursor = input['after'];
          if (cursor is! int || cursor < 0) return null;
          data = (await client.dio.get(
            '/places',
            queryParameters: {'after': cursor},
            options: options,
            cancelToken: _cancel,
          )).data;
        case 'read':
          if (id is! int) return null;
          data = (await client.dio.get(
            '/places/$id',
            options: options,
            cancelToken: _cancel,
          )).data;
        case 'write':
          if (input['change'] is! Map) return null;
          final result = await client.dio.post(
            '/places',
            data: input['change'],
            options: options,
            cancelToken: _cancel,
          );
          data = result.statusCode == 204 ? {'deleted': true} : result.data;
        case 'photo':
          final post = input['post'];
          if (id is! int || post is! int) return null;
          final image = await client.dio.get<List<int>>(
            '/places/$id/photos/$post',
            options: options.copyWith(responseType: ResponseType.bytes),
            cancelToken: _cancel,
          );
          data = base64Encode(image.data!);
        case 'pick':
          final file = await ImagePicker().pickImage(
            source: input['camera'] == true
                ? ImageSource.camera
                : ImageSource.gallery,
            maxWidth: 1400,
            maxHeight: 1400,
            requestFullMetadata: false,
          );
          if (file == null) return {'cancelled': true};
          final raw = await file.readAsBytes();
          // Re-encode pixels only. Never share the camera's GPS/EXIF metadata.
          for (final size in [960, 720, 512]) {
            final bytes = await resizeJpeg(raw, size);
            if (bytes.length <= 196608) {
              data = {'photo': base64Encode(bytes)};
              break;
            }
          }
          data ??= {
            'error': 'Photo trop volumineuse. Essayez une autre image.',
          };
        default:
          return null;
      }
      return await _active() ? data : changed;
    } on DioException catch (e) {
      return {
        'error': switch (e.response?.statusCode) {
          400 || 413 => 'Vérifiez les informations et la taille de la photo.',
          403 => 'Cette action est réservée à l’auteur ou à un administrateur.',
          404 => 'Cette adresse ou cette photo n’est plus disponible.',
          409 => 'La fiche a changé. Rouvrez-la avant de continuer.',
          _ => 'Connexion impossible. Réessayez.',
        },
      };
    } catch (_) {
      return {
        'error': input['op'] == 'pick'
            ? 'Photo indisponible. Essayez une autre image.'
            : 'Bonnes adresses indisponibles.',
      };
    }
  }
}
