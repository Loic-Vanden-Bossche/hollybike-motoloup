import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

/// Let the platform decode HEIC and apply orientation, then encode off the UI
/// isolate. Never copy arbitrary camera metadata into the uploaded file.
Future<Uint8List> uploadJpeg(File file, {bool shareLocation = false}) async {
  return resizeJpeg(
    await file.readAsBytes(),
    2048,
    shareLocation: shareLocation,
  );
}

Future<Uint8List> resizeJpeg(
  Uint8List bytes,
  int maxSide, {
  bool shareLocation = false,
}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      if (width >= height && width > maxSide) {
        return ui.TargetImageSize(width: maxSide);
      }
      if (height > maxSide) return ui.TargetImageSize(height: maxSide);
      return const ui.TargetImageSize();
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) throw const FormatException('Image illisible');
      return await encodeUpload(
        pixels,
        image.width,
        image.height,
        shareLocation ? bytes : null,
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> encodeUpload(
  ByteData pixels,
  int width,
  int height,
  Uint8List? source,
) => Isolate.run(() {
  final photo = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    numChannels: 4,
  );
  if (source != null &&
      source.length > 2 &&
      source[0] == 255 &&
      source[1] == 216) {
    final exif = img.decodeJpgExif(source);
    if (exif != null) {
      // Only position references, coordinates, altitude and capture time.
      for (final tag in [1, 2, 3, 4, 5, 6]) {
        final value = exif.gpsIfd[tag];
        if (value != null) photo.exif.gpsIfd[tag] = value;
      }
      final timestamp = exif.imageIfd[0x132];
      if (timestamp != null) photo.exif.imageIfd[0x132] = timestamp;
    }
  }
  return img.encodeJpg(photo, quality: 75);
});
