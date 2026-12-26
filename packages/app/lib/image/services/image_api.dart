/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/image/services/photo_upload_options.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/type/event_image_details.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:http_parser/http_parser.dart';

import '../../shared/http/dio_client.dart';
import '../../shared/types/json_map.dart';
import '../../shared/types/paginated_list.dart';
import '../type/event_image.dart';
import '../type/geolocated_event_image.dart';

class ImageApi {
  final DioClient client;
  final Downloader downloader;
  final SessionKey? session;
  final CancelToken? cancelToken;

  ImageApi({
    required this.client,
    required this.downloader,
    this.session,
    this.cancelToken,
  });

  Future<void> _checkSession() async {
    if (cancelToken?.isCancelled == true ||
        session != null &&
            (await client.authPersistence?.currentSession)?.key != session) {
      throw StateError('Compte modifié');
    }
  }

  Options _forSession(Options options) {
    if (session != null) options.extra = {AuthInterceptor.sessionKey: session};
    return options;
  }

  Future<PaginatedList<EventImage>> getEventImages(
    int eventId,
    int page,
    int imagesPerPage,
  ) async {
    final response = await client.dio.get(
      '/events/images',
      queryParameters: {
        'page': page,
        'per_page': imagesPerPage,
        'id_event': 'eq:$eventId',
        'sort': 'taken_date_time.desc',
      },
    );

    return PaginatedList.fromJson(response.data, EventImage.fromJson);
  }

  Future<PaginatedList<EventImage>> getMyEventImages(
    int eventId,
    int page,
    int imagesPerPage,
  ) async {
    final response = await client.dio.get(
      '/events/images/me',
      queryParameters: {
        'page': page,
        'per_page': imagesPerPage,
        'id_event': 'eq:$eventId',
        'sort': 'upload_date_time.desc',
      },
    );

    return PaginatedList.fromJson(response.data, EventImage.fromJson);
  }

  Future<PaginatedList<EventImage>> getProfileImages(
    int userId,
    int page,
    int imagesPerPage,
  ) async {
    final response = await client.dio.get(
      '/events/images',
      queryParameters: {
        'page': page,
        'per_page': imagesPerPage,
        'owner_image': 'eq:$userId',
        'sort': 'taken_date_time.desc',
      },
    );

    return PaginatedList.fromJson(response.data, EventImage.fromJson);
  }

  Future<void> uploadEventImages(
    int eventId,
    List<File> images, {
    required bool shareLocation,
  }) async {
    // Limit peak memory even for a large gallery selection.
    final imageParts = <MultipartFile>[];
    for (final image in images) {
      final bytes = await uploadJpeg(image, shareLocation: shareLocation);
      imageParts.add(
        MultipartFile.fromBytes(
          bytes,
          // The original filename may itself contain a location or date.
          filename: 'photo_${imageParts.length + 1}.jpg',
          contentType: MediaType.parse('image/jpeg'),
        ),
      );
    }

    // The active account can change while the JPEGs are being processed.
    await _checkSession();
    final response = await client.dio.post(
      '/events/$eventId/images',
      data: FormData.fromMap({'images': imageParts}),
      options: _forSession(photoUploadOptions()),
      cancelToken: cancelToken,
    );
    await _checkSession();

    if (response.statusCode != 201) {
      throw Exception("Failed to upload event images");
    }
  }

  Future<void> updateImagesVisibility(int eventId, bool isPublic) async {
    await _checkSession();
    final response = await client.dio.patch(
      '/events/$eventId/participations/images-visibility',
      data: {'is_images_public': isPublic},
      options: _forSession(Options()),
      cancelToken: cancelToken,
    );
    await _checkSession();

    final data = response.data;
    if (response.statusCode != 200 ||
        data is! Map ||
        data['isImagesPublic'] != isPublic) {
      throw Exception("Failed to update images visibility");
    }
  }

  Future<EventImageDetails> getImageDetails(int imageId) async {
    final response = await client.dio.get('/events/images/$imageId');

    return EventImageDetails.fromJson(response.data);
  }

  Future<void> deleteImage(int imageId) async {
    final response = await client.dio.delete('/events/images/$imageId');

    if (response.statusCode != 204) {
      throw Exception("Failed to delete event image");
    }
  }

  Future<void> deleteImages(List<int> imageIds) async {
    final response = await client.dio.delete(
      '/events/images',
      data: {'imageIds': imageIds},
    );

    if (response.statusCode != 204) {
      throw Exception("Failed to delete event images");
    }
  }

  Future<List<GeolocatedEventImage>> getGeolocatedEventImages(
    int eventId,
  ) async {
    final response = await client.dio.get('/events/$eventId/images/geolocated');

    return (response.data as List)
        .map((json) => GeolocatedEventImage.fromJson(json as JsonMap))
        .toList();
  }

  Future<void> downloadImage(String url, int imgId) {
    final uniqueKey = DateTime.now().millisecondsSinceEpoch;

    return downloader.downloadFile(url, 'hollybike_${imgId}_$uniqueKey.jpg');
  }
}
