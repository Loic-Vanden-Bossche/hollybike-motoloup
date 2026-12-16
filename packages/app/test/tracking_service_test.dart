import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/positions/background/background_location_facade.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const control = MethodChannel('com.hollybike/fgs_control');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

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
