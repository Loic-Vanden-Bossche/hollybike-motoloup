import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'pack.dart' show Endpoint;
import 'tiles.dart' show Json;

/// Only a hint for offline display. On every retry the server, not this
/// counter, tells us which ranges it actually holds for this exact body.
typedef JournalProgress = ({int received, int total});

extension ProgressText on JournalProgress {
  String get label => received == 1
      ? '1 partie sur $total reçue'
      : '$received parties sur $total reçues';
}

Future<JournalProgress?> savedProgress(File marker) async {
  try {
    final parts = (await marker.readAsString()).split('/');
    final n = int.parse(parts.first), total = int.parse(parts.last);
    if (total > 0 && total <= 16 && n >= 0 && n <= total) {
      return (received: n, total: total);
    }
  } on IOException {
    return null;
  } on FormatException {
    return null;
  }
  return null;
}

/// Upload immutable bytes rather than re-encoding each GPS range differently
/// on Android and the server. Part boundaries never represent GPS interruptions.
class JournalTransfer {
  static const partBytes = 384 * 1024;
  static const endpoint = '/rider/recordings/parts';
  final int owner, personal;
  final Uint8List bytes;
  final String digest;
  final File marker;

  JournalTransfer(this.owner, this.bytes, this.marker, {this.personal = 0})
    : digest = sha256.convert(bytes).toString();

  int get total => (bytes.length + partBytes - 1) ~/ partBytes;

  Future<Json> send(
    Endpoint api, {
    required bool Function() active,
    required void Function(JournalProgress progress) changed,
  }) async {
    if (total < 1 || total > 16) {
      throw const FormatException('Taille de journal incorrecte.');
    }
    var received = <int>{};
    bool committed(Json response) => personal == 0
        ? response['journey'] is int && response['journey'] > 0
        : response['id'] == personal &&
              response['revision'] is int &&
              response['revision'] > 0 &&
              response['deleted'] == false;

    Future<Json> exchange(String action, [int? index]) async {
      if (!active()) throw StateError('Envoi interrompu');
      final response = await api(endpoint, {
        'owner': owner,
        'digest': digest,
        'size': bytes.length,
        'personal': personal,
        'action': action,
        if (index != null) ...{
          'index': index,
          'payload': base64Encode(
            Uint8List.sublistView(
              bytes,
              index * partBytes,
              index == total - 1 ? bytes.length : (index + 1) * partBytes,
            ),
          ),
        },
      });
      if (!active()) throw StateError('Compte modifié');
      final ids = response['received'];
      if (response['owner'] != owner ||
          response['digest'] != digest ||
          ids is! List ||
          ids.any((i) => i is! int || i < 0 || i >= total) ||
          index != null && !ids.contains(index)) {
        throw const FormatException('Accusé de réception incorrect.');
      }
      received = ids.cast<int>().toSet();
      final progress = (received: received.length, total: total);
      changed(progress);
      try {
        await marker.writeAsString('${received.length}/$total', flush: true);
      } on IOException {
        // An unavailable progress hint must not invalidate an accepted part.
      }
      return response;
    }

    var response = await exchange('status');
    for (var i = 0; i < total && !committed(response); i++) {
      if (!received.contains(i)) response = await exchange('part', i);
    }
    if (!committed(response)) response = await exchange('finish');
    if (!committed(response) || received.length != total) {
      throw const FormatException('Envoi du journal incomplet.');
    }
    return response;
  }
}
