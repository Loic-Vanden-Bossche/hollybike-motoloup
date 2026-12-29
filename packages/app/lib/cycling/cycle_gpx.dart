import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:hollybike/journey/utils/get_journey_file_and_upload_to_event.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/solo/solo_trace.dart' show soloDuration;
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xml/xml_events.dart';

import 'cycle_profile.dart';

/// Route fragments are independent. Never create a connector across a GPX gap.
List<SoloPlan> parseCycleGpx(String text, CycleProfile cycle) {
  if (text.length > 12 * 1024 * 1024 || text.contains('<!DOCTYPE')) {
    throw const FormatException('GPX trop volumineux ou incompatible.');
  }
  final parts = <SoloPlan>[];
  var path = <Point>[];
  var heights = <double?>[];
  var distance = 0.0, count = 0;
  bool inPoint = false;
  try {
    for (final e in parseEvents(
      text,
      validateDocument: true,
      validateAttributes: true,
      validateNesting: true,
      withParent: true,
    )) {
      if (e is XmlStartElementEvent) {
        final parent = e.parent;
        if (parent == null && e.localName != 'gpx') {
          throw const FormatException('Fichier GPX attendu.');
        }
        final track =
            e.localName == 'trkpt' &&
            parent?.localName == 'trkseg' &&
            parent?.parent?.localName == 'trk' &&
            parent?.parent?.parent?.localName == 'gpx';
        final route =
            e.localName == 'rtept' &&
            parent?.localName == 'rte' &&
            parent?.parent?.localName == 'gpx';
        if (track || route) {
          if (++count > 30000) {
            throw const FormatException('Le GPX dépasse 30 000 points.');
          }
          final point = coordinates([
            double.tryParse(e.getAttribute('lon') ?? ''),
            double.tryParse(e.getAttribute('lat') ?? ''),
          ]);
          if (point == null) {
            throw const FormatException('Coordonnées GPX invalides.');
          }
          final length = path.isEmpty ? 0.0 : metersBetween(path.last, point);
          inPoint = path.isEmpty || length > .01;
          if (!inPoint) continue;
          distance += length;
          path.add(point);
          heights.add(null);
        }
      } else if (e is XmlTextEvent && inPoint && e.parent?.localName == 'ele') {
        final h = double.tryParse(e.value);
        if (h != null && h.isFinite && h >= -1000 && h <= 12000) {
          heights.last = h;
        }
      } else if (e is XmlEndElementEvent) {
        if (e.localName == 'trkpt' || e.localName == 'rtept') inPoint = false;
        if (e.localName == 'trkseg' || e.localName == 'rte') {
          if (distance >= 1 && path.length > 1) {
            parts.add(
              SoloPlan(
                SoloMode.gpx,
                'GPX · Tronçon ${parts.length + 1}',
                path,
                distance.round(),
                (distance * 3.6 / cycle.kph).round(),
                cycle: cycle,
                heights: heights,
              ),
            );
          }
          path = [];
          heights = [];
          distance = 0;
        }
      }
    }
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Document GPX illisible.');
  }
  if (parts.isEmpty) {
    throw const FormatException('Aucun tronçon GPX utilisable.');
  }
  return parts;
}

class PrivateGpx {
  final Future<Directory> Function() directory;
  const PrivateGpx(this.directory);
  Future<File> _file() async =>
      File('${(await directory()).path}/cycle-route.json');
  Future<SoloPlan?> saved() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final plan = SoloPlan.read(jsonDecode(await file.readAsString()));
      return plan.mode == SoloMode.gpx &&
              plan.cycle != null &&
              plan.path.length >= 2
          ? plan
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(SoloPlan plan) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.new');
    await tmp.writeAsString(jsonEncode(plan), flush: true);
    await tmp.rename(f.path);
  }

  Future<void> remove() async {
    final f = await _file();
    if (await f.exists()) await f.delete();
  }
}

Future<SoloPlan?> importCycleGpx(
  BuildContext context,
  CycleProfile cycle,
) async {
  if (await showGlassConfirmationDialog(
            context: context,
            title: 'Importer un GPX privé ?',
            message: 'Le fichier reste sur ce téléphone. Choisissez le tronçon à suivre. Seule la balade que vous enregistrerez sera synchronisée dans votre carnet privé.',
            confirmLabel: 'Choisir le fichier',
          ) !=
          true ||
      !context.mounted) {
    return null;
  }
  final source = await getJourneyFile();
  if (source == null) return null;
  final parts = await Isolate.run(() async {
    if (await source.length() > 12 * 1024 * 1024) {
      throw const FormatException('Choisissez un GPX de 12 Mo maximum.');
    }
    return parseCycleGpx(await source.readAsString(), cycle);
  });
  if (!context.mounted) return null;
  return showRideSheet<SoloPlan>(
    context: context,
    builder: (sheet) => ListView.builder(
      shrinkWrap: true,
      itemCount: parts.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return RideSheetHeader(
            title: 'Choisir le départ',
            subtitle: parts.length > 1
                ? 'Rupture du tracé · les tronçons ne sont pas reliés.'
                : 'Accès à vérifier avant de partir.',
          );
        }
        final p = parts[i - 1];
        final start = p.path.first;
        return RideSheetOption(
          icon: Icons.flag_outlined,
          title:
              '${p.title} · ${(p.meters / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km',
          subtitle:
              'Départ ${start[1].toStringAsFixed(4)}, ${start[0].toStringAsFixed(4)} · ${soloDuration(p.seconds)} à ${cycleNumber(cycle.kph)} km/h',
          onTap: () => Navigator.pop(sheet, p),
        );
      },
    ),
  );
}
