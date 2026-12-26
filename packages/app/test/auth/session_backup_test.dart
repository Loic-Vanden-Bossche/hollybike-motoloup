import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  test('Android excludes device-bound sessions from every backup mode', () {
    XmlElement read(String path) =>
        XmlDocument.parse(File('android/app/src/main/$path').readAsStringSync())
            .rootElement;

    final app = read('AndroidManifest.xml').findElements('application').single;
    expect(app.getAttribute('android:fullBackupContent'), '@xml/backup_rules');
    expect(
      app.getAttribute('android:dataExtractionRules'),
      '@xml/data_extraction_rules',
    );

    final modern = read('res/xml/data_extraction_rules.xml');
    for (final mode in [
      read('res/xml/backup_rules.xml'),
      modern.findElements('cloud-backup').single,
      modern.findElements('device-transfer').single,
    ]) {
      final exclusions = mode
          .findElements('exclude')
          .map(
            (node) => (node.getAttribute('domain'), node.getAttribute('path')),
          );
      expect(
        exclusions,
        containsAll(const [
          ('file', 'offline-v1/'),
          ('sharedpref', 'FlutterSharedPreferences.xml'),
          ('sharedpref', 'FlutterSecureStorage.xml'),
          ('sharedpref', 'FlutterSecureKeyStorage.xml'),
          ('sharedpref', 'FlutterSecureKeyStorage:FlutterSecureStorage.xml'),
          ('sharedpref', 'FlutterSecureStorageConfiguration.xml'),
          (
            'sharedpref',
            'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
          ),
        ]),
        reason: mode.name.local,
      );
    }
  });
}
