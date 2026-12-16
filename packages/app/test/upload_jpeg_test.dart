import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Photo uploads strip camera tags and require consent for metadata',
    () async {
      final image = img.Image(width: 8, height: 6);
      image.exif.imageIfd[0x010f] = 'Test camera';
      image.exif.imageIfd[0x0132] = '2026:01:01 10:11:12';
      image.exif.gpsIfd[1] = img.IfdValueAscii('N');
      final original = img.encodeJpg(image);
      final pixels = ByteData(8 * 6 * 4);
      for (final consent in [false, true]) {
        final output = await encodeUpload(
          pixels,
          8,
          6,
          consent ? original : null,
        );
        final decoded = img.decodeJpg(output)!;
        expect(decoded.exif.imageIfd[0x010f], isNull);
        expect(decoded.exif.imageIfd[0x0132] != null, consent);
        expect(decoded.exif.gpsIfd[1] != null, consent);
      }
    },
  );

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
