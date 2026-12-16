import 'package:flutter_test/flutter_test.dart';

import '../tool/version_code.dart';

void main() {
  test('Android release codes follow numeric version order', () {
    expect(versionCode('v1.4.10'), 1004010);
    expect(versionCode('1.4.10'), lessThan(versionCode('1.5.0')));
    expect(versionCode('1.999.999'), lessThan(versionCode('2.0.0')));
  });

  test('Reject versions that could collide or exceed Play limits', () {
    for (final v in ['1.2', '1.2.3-beta', '1.1000.0', '2100.0.1', '0.0.0']) {
      expect(() => versionCode(v), throwsFormatException);
    }
  });
}
