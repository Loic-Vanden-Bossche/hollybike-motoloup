import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/preview/preview_cache.dart';
import 'package:hollybike/journey/preview/preview_disk.dart';

Future<ui.Image> _image({int width = 64}) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xff57f4ce), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, 32);
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  Future<Directory> directory() async => root;
  Future<File> onlyFile() =>
      root.list(recursive: true).where((e) => e is File).cast<File>().single;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('hollybike-previews-');
  });
  tearDown(() => root.delete(recursive: true));

  test('A fresh instance can recover only the requested private PNG', () async {
    final first = PreviewDisk(directory: directory);
    const key = 'account-a/private/ride-31/day';
    final image = await _image();
    final inFlight = first.write(key, image);
    expect(first.write(key, image), same(inFlight));
    image.dispose();
    await inFlight;
    final file = await onlyFile();
    expect(file.uri.pathSegments.last, matches(RegExp(r'^[a-f0-9]{64}\.png$')));

    final second = PreviewDisk(directory: directory);
    expect(await second.contains(key), isTrue);
    expect(await second.read('account-b/private/ride-31/day'), isNull);
    expect(await second.read('account-a/private/ride-31/night'), isNull);
    final decoded = (await second.read(key))!;
    addTearDown(decoded.dispose);
    expect(decoded.width, 64);
    expect(decoded.height, 32);
    expect((await decoded.toByteData())!.getUint32(0), 0x57f4ceff);
    await second.remove(key);
    expect(await first.contains(key), isFalse);
  });

  test('A deleted ride drops every club palette after restart', () async {
    final first = PreviewDisk(directory: directory);
    final image = await _image();
    addTearDown(image.dispose);
    final keys = [
      PreviewCache.key('one', true),
      PreviewCache.key('one', true, '#8914ab'),
      PreviewCache.key('one', false, '#aaffcc'),
      PreviewCache.key('one', false, '#bbccdd'),
    ];
    for (final k in keys) {
      await first.write(k, image);
    }
    final other = PreviewCache.key('other', false, '#aaffcc');
    await first.write(other, image);
    final second = PreviewCache(disk: PreviewDisk(directory: directory));
    for (final k in keys) {
      expect(await second.contains(k), isTrue);
    }
    await second.forget('one');
    for (final k in keys) {
      expect(await second.contains(k), isFalse);
    }
    expect(await second.contains(other), isTrue);
  });

  test('Corrupt or oversized entries are misses and can be replaced', () async {
    final disk = PreviewDisk(directory: directory);
    final image = await _image();
    addTearDown(image.dispose);
    final big = await _image(width: 385);
    addTearDown(big.dispose);
    await disk.write('big', big);
    expect(await disk.contains('big'), isFalse);
    await disk.write('route', image);
    final file = await onlyFile();
    final bytes = await file.readAsBytes();
    bytes[16] = 1; // Corrupted IHDR width.
    for (final broken in [bytes, bytes.sublist(0, 7)]) {
      await file.writeAsBytes(broken);
      expect(await disk.read('route'), isNull);
      expect(await disk.contains('route'), isFalse);
    }
    await disk.write('route', image);
    expect(await disk.contains('route'), isTrue);
  });

  test(
    'Quota includes entries from previous runs and evicts oldest first',
    () async {
      final image = await _image();
      addTearDown(image.dispose);
      await PreviewDisk(directory: directory).write('old', image);
      final file = await onlyFile();
      await file.setLastModified(DateTime(2000));
      final disk = PreviewDisk(
        directory: directory,
        maxBytes: await file.length(),
      );
      await disk.write('recent', image);
      expect(await disk.contains('old'), isFalse);
      expect(await disk.contains('recent'), isTrue);
      await (await onlyFile()).setLastModified(DateTime(2000));
      await disk.write('latest', image);
      expect(await disk.contains('recent'), isFalse);
      expect(await disk.contains('latest'), isTrue);
    },
  );

  test('Storage may be unavailable', () async {
    final disk = PreviewDisk(
      directory: () async => throw const FileSystemException(),
    );
    final image = await _image();
    addTearDown(image.dispose);
    await disk.write('route', image);
    expect(await disk.contains('route'), isFalse);
    expect(await disk.read('route'), isNull);
    await disk.remove('route');
  });
}
