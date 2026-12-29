import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:hollybike/offline/recording.dart';
import 'package:hollybike/solo/solo_ride.dart';
import 'package:path_provider/path_provider.dart';

/// The service is the only writer, including when a replacement activity is
/// loading its read-only view. Nothing here starts a network connection.
class ServiceJournal {
  final String id;
  final Recording log;
  final SoloRide? ride;
  final Set<int> breaks;
  ServiceJournal._(this.id, this.log, this.ride, this.breaks);

  static Future<ServiceJournal> open(Map args, {Directory? storage}) async {
    final account = args['account'] as String;
    final id = args['id'] as String;
    final name = args['journal'] as String;
    if (args['version'] != 1 || !RegExp(r'^[a-f0-9]{64}$').hasMatch(account)) {
      throw const FormatException();
    }
    final root = storage ?? await getApplicationSupportDirectory();
    final base = '${root.path}/offline-v1';
    if (args['personal'] == true) {
      if (!RegExp(r'^personal-[a-f0-9]{64}/solo-\d+/track\.open$')
          .hasMatch(name)) {
        throw const FormatException();
      }
      final ride = await SoloRide.read(File('$base/$name').parent);
      if (ride.saved || ride.owner != args['owner']) {
        throw const FormatException();
      }
      return ServiceJournal._(id, ride.journal!, ride, ride.breaks.toSet());
    }
    if (!RegExp(r'^gps-\d+\.open$').hasMatch(name)) {
      throw const FormatException();
    }
    final log = await Recording.read(File('$base/$account/$name'));
    if (log.pending || log.isPersonal || log.event != args['event']) {
      throw const FormatException();
    }
    return ServiceJournal._(id, log, null, {...log.gaps, log.fixes.length});
  }

  Future<bool> append(Position p) async {
    if (DateTime.now().difference(p.timestamp).abs() >
            const Duration(minutes: 2) ||
        log.fixes.isNotEmpty &&
            p.timestamp.millisecondsSinceEpoch - log.fixes.last.first < 4500) {
      return false;
    }
    if (!await log.append(p)) return false;
    ride?.update();
    if (ride?.breaks.lastOrNull == log.fixes.length - 1) {
      breaks.add(log.fixes.length - 1);
    }
    return true;
  }
}
