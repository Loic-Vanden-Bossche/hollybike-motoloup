import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/image/services/image_api.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:image/image.dart' as img;

class _Downloader extends Fake implements Downloader {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Event uploads use neutral filenames and respect the location and date setting', () async {
    final image = img.Image(width: 8, height: 6);
    image.exif.imageIfd[0x010f] = 'Test camera';
    image.exif.imageIfd[0x0132] = '2026:01:01 10:11:12';
    image.exif.gpsIfd[1] = img.IfdValueAscii('N');
    final directory = await Directory.systemTemp.createTemp('hollybike-exif-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/Annecy_2026-01-01.jpg');
    await file.writeAsBytes(img.encodeJpg(image));
    final client = DioClient(host: 'https://test.invalid');
    addTearDown(client.dio.close);
    late MultipartFile part;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          part = (request.data as FormData).files.single.value;
          handler.resolve(Response(requestOptions: request, statusCode: 201));
        },
      ),
    );
    final api = ImageApi(client: client, downloader: _Downloader());
    for (final share in [true, false]) {
      await api.uploadEventImages(18, [file], shareLocation: share);
      expect(part.filename, 'photo_1.jpg');
      final bytes = BytesBuilder();
      await part.finalize().forEach(bytes.add);
      final decoded = img.decodeJpg(bytes.takeBytes())!;
      expect(decoded.exif.imageIfd[0x010f], isNull);
      expect(decoded.exif.imageIfd[0x0132] != null, share);
      expect(decoded.exif.gpsIfd[1] != null, share);
    }
  });

  test('Large uploads are downscaled without changing aspect ratio', () async {
    final directory = await Directory.systemTemp.createTemp(
      'hollybike-upload-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final input = File('${directory.path}/source.png');
    await input.writeAsBytes(
      img.encodePng(img.Image(width: 4096, height: 128)),
    );
    final result = img.decodeJpg(await uploadJpeg(input))!;
    expect(result.width, 2048);
    expect(result.height, 64);
  });
}
