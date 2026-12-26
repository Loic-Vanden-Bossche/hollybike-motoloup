import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const control = MethodChannel('com.hollybike/fgs_control');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test(
    'the final write must be acknowledged before switching sessions',
    () async {
      final service = BackgroundLocationFacade();
      addTearDown(service.dispose);
      addTearDown(() => messenger.setMockMethodCallHandler(control, null));
      final saved = Completer<void>();
      final commands = <String>[];
      messenger.setMockMethodCallHandler(control, (call) async {
        commands.add(call.method);
        if (call.method == 'stopLocation') {
          await saved.future;
          throw PlatformException(code: 'journal');
        }
        return false;
      });
      final stop = service.stop();
      await Future<void>.delayed(Duration.zero);
      expect(commands, ['stopLocation']);
      saved.complete();
      await expectLater(stop, throwsA(isA<PlatformException>()));
      expect(commands, ['stopLocation']);
    },
  );

  test('stop waits for Android to finish destroying the service', () async {
    final service = BackgroundLocationFacade();
    addTearDown(service.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(control, null));
    var statusChecks = 0;
    messenger.setMockMethodCallHandler(control, (call) async {
      if (call.method == 'stopLocation') return null;
      expect(call.method, 'isTracking');
      return ++statusChecks < 3;
    });
    await service.stop();
    expect(statusChecks, 3);
  });
}
