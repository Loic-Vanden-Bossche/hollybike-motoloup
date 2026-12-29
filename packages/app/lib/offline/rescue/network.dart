import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../journey/navigation/guide_route.dart';
import '../../journey/navigation/guide_session.dart';
import '../group_plan_store.dart';
import '../pack.dart';
import 'road_graph.dart';

typedef RoadCell = (int, int);

/// Only a regular geographic cell is sent to the server. No track, event,
/// identifiers, current fix or list of local destinations accompanies it.
Map<String, double> cellBox(RoadCell cell) => {
  'south': cell.$2 / 20,
  'west': cell.$1 / 20,
  'north': (cell.$2 + 1) / 20,
  'east': (cell.$1 + 1) / 20,
};

RoadCell cellAt(Location point) =>
    ((point.x * 20).floor(), (point.y * 20).floor());
typedef Reference = ({String name, GuideRoute route});

class RescueArea {
  final List<Reference> references;
  final List<String> incomplete;
  RescueArea(this.references, this.incomplete);

  static Future<RescueArea> forPack(Pack pack) async {
    final lines = <Reference>[], missing = <String>[];
    for (final (i, step) in pack.steps.indexed) {
      final name = step['name'] as String? ?? 'Étape ${i + 1}';
      try {
        final data = await pack.lines(i);
        if (data.isEmpty) missing.add(name);
        for (final line in data) {
          lines.add((
            name: name,
            route: GuideRoute.read({
              'points': line,
              'activity': step['activity'] ?? 'moto',
            }),
          ));
        }
      } catch (_) {
        missing.add(name);
      }
    }
    final plans = await GroupPlanStore(pack.dir.parent).list(event: pack.id);
    for (final plan in plans) {
      if (!plan.published ||
          pack.day != null && !pack.steps.any((s) => s['id'] == plan.step)) {
        continue;
      }
      final name = 'Plan B · version ${plan.version}';
      try {
        final data = jsonDecode(await plan.track()) as Map;
        data['activity'] = (await plan.details()).activity;
        lines.add((name: name, route: GuideRoute.read(data)));
      } catch (_) {
        missing.add(name);
      }
    }
    return RescueArea(lines, missing);
  }

  Set<RoadCell> cells(int width) {
    final result = <RoadCell>{};
    for (final ref in references) {
      final line = ref.route;
      for (double d = 0; d < line.length + 250; d += 250) {
        final p = line.point(math.min(line.length, d));
        final dx = (width + 125) / p.eastScale, dy = (width + 125) / 111195;
        for (
          var x = ((p.x - dx) * 20).floor();
          x <= ((p.x + dx) * 20).floor();
          x++
        ) {
          for (
            var y = ((p.y - dy) * 20).floor();
            y <= ((p.y + dy) * 20).floor();
            y++
          ) {
            if (x >= -3600 && x < 3600 && y >= -1700 && y < 1700) {
              result.add((x, y));
            }
            if (result.length > 160) return result;
          }
        }
      }
    }
    return result;
  }
}

class NetworkInfo {
  final int version, bytes, width;
  final DateTime saved;
  final Set<RoadCell> cells;
  NetworkInfo(this.version, this.bytes, this.width, this.saved, this.cells);
  static Future<NetworkInfo?> read(Pack pack) async {
    try {
      final file = RescueNetwork.file(pack);
      final reader = await file.open();
      try {
        final data =
            jsonDecode(utf8.decode(await _block(reader, 64000))) as Map;
        if (data['format'] != 1 || await file.length() != data['size']) {
          return null;
        }
        return NetworkInfo(
          data['version'],
          data['size'],
          data['width'],
          DateTime.fromMillisecondsSinceEpoch(data['date']),
          {
            for (final List row in data['cells'])
              (row[0] as int, row[1] as int),
          },
        );
      } finally {
        await reader.close();
      }
    } catch (_) {
      return null;
    }
  }
}

// Length-prefixed compressed cells keep peak decoding memory independent
// of the size of the whole trip. A failed download never alters a good copy.
Future<Uint8List> _block(RandomAccessFile reader, int max) async {
  final raw = await reader.read(4);
  if (raw.length != 4) throw const FormatException('Zone incomplète.');
  final length = ByteData.sublistView(raw).getUint32(0);
  if (length < 1 || length > max) {
    throw const FormatException('Données de zone invalides.');
  }
  final data = await reader.read(length);
  if (data.length != length) throw const FormatException('Zone incomplète.');
  return data;
}

Future<void> _write(RandomAccessFile file, List<int> bytes) async {
  final length = ByteData(4)..setUint32(0, bytes.length);
  await file.writeFrom(length.buffer.asUint8List());
  await file.writeFrom(bytes);
}

typedef _Block = ({List<int> compressed, int? date, int nodes});
_Block _compress(Map data) {
  final tile = compactRoads(data);
  return (
    compressed: gzip.encode(utf8.encode(jsonEncode(tile))),
    date: tile['date'] as int?,
    nodes: (tile['nodes'] as List).length,
  );
}

class RescueNetwork {
  final NetworkInfo info;
  final RoadGraph roads;
  RescueNetwork(this.info, this.roads);
  DateTime get saved => info.saved;
  int get bytes => info.bytes;
  List<Location> get intersections => roads.intersections;
  static File file(Pack pack) => File('${pack.dir.path}/rescue.bin');

  static Future<RescueNetwork?> open(Pack pack) async {
    final info = await NetworkInfo.read(pack);
    if (info == null) return null;
    try {
      return await compute(_read, (file(pack).path, info));
    } catch (_) {
      return null;
    }
  }

  static Future<RescueNetwork> _read((String, NetworkInfo) args) async {
    final (path, info) = args;
    final reader = await File(path).open();
    try {
      await _block(reader, 64000);
      final graph = RoadGraph();
      for (var i = 0; i < info.cells.length; i++) {
        final data = await _block(reader, 8000000);
        graph.add(
          jsonDecode(utf8.decode(gzip.decode(data))),
          within: (p) => info.cells.contains(cellAt(p)),
        );
      }
      if (graph.count == 0 || await reader.position() != info.bytes) {
        throw const FormatException('Aucune route calculable dans cette zone.');
      }
      return RescueNetwork(info, graph);
    } finally {
      await reader.close();
    }
  }

  static int estimate(int cells) => cells * 360000;
  static const reserve = 12000000;
  static final _writing = <String>{};
  static Future<NetworkInfo> download(
    Pack pack,
    RescueArea area,
    int width,
    Endpoint api, {
    required Future<int?> Function() free,
    required bool Function() current,
    required void Function(int done, int total) progress,
  }) async {
    final cells = area.cells(width);
    if (cells.isEmpty ||
        cells.length > 160 ||
        !{500, 1500, 3000}.contains(width)) {
      throw const FormatException(
        'Réduisez la largeur ou téléchargez une seule journée.',
      );
    }
    final target = file(pack);
    if (!_writing.add(target.path)) throw StateError('Téléchargement en cours');
    final stage = File('${target.path}.part');
    void check() {
      if (!current()) throw StateError('Téléchargement interrompu.');
    }

    Future<void> room(int bytes) async {
      check();
      final available = await free();
      if (available != null && available < bytes + reserve) {
        throw const FileSystemException(
          'Espace insuffisant. Réduisez la zone.',
        );
      }
    }

    try {
      await room(estimate(cells.length));
      final previous = await NetworkInfo.read(pack);
      final version = (previous?.version ?? 0) + 1;
      final writer = await stage.open(mode: FileMode.write);
      late NetworkInfo info;
      try {
        final now = DateTime.now().millisecondsSinceEpoch;
        int date = now, done = 0, nodes = 0;
        // Fixed header slot is only committed once every block is durable.
        const header = 8192;
        await _write(writer, Uint8List(header));
        for (final cell in cells) {
          check();
          progress(done, cells.length);
          final data = await api('/offline/network', cellBox(cell));
          check();
          final block = await compute(_compress, data);
          date = math.min(date, block.date ?? now);
          nodes += block.nodes;
          if (nodes > 600000 ||
              block.compressed.length > 8000000 ||
              await writer.position() > 96000000) {
            throw const FormatException(
              'Zone trop dense. Réduisez la largeur.',
            );
          }
          await room(block.compressed.length);
          await _write(writer, block.compressed);
          done++;
        }
        progress(done, cells.length);
        final bytes = await writer.position();
        info = NetworkInfo(
          version,
          bytes,
          width,
          DateTime.fromMillisecondsSinceEpoch(date),
          cells,
        );
        final json = jsonEncode({
          'format': 1,
          'version': version,
          'width': width,
          'size': bytes,
          'date': date,
          'cells': [
            for (final c in cells) [c.$1, c.$2],
          ],
        });
        if (json.length > header) {
          throw const FormatException('Zone trop grande.');
        }
        await writer.setPosition(0);
        await _write(writer, utf8.encode(json.padRight(header)));
        await writer.flush();
      } finally {
        await writer.close();
      }
      check();
      await compute(_verify, (stage.path, info));
      check();
      await stage.rename(target.path);
      return info;
    } finally {
      _writing.remove(target.path);
      if (await stage.exists()) await stage.delete();
    }
  }

  static Future<void> _verify((String, NetworkInfo) args) async {
    await _read(args);
  }

  static Future<void> remove(Pack pack) async {
    final target = file(pack);
    if (!_writing.contains(target.path) && await target.exists()) {
      await target.delete();
    }
  }
}

// Called inside a worker isolate to avoid copying the street index back
// to the renderer for each comparison.
Future<RescueNetwork?> readNetwork(String directory) async {
  final pack = Pack(Directory(directory), {});
  final info = await NetworkInfo.read(pack);
  if (info == null) return null;
  try {
    return await RescueNetwork._read((RescueNetwork.file(pack).path, info));
  } catch (_) {
    return null;
  }
}

Future<GuideRoute?> localReturn(
  Pack pack,
  ReturnRequest request,
  Set<String> blocked,
) async {
  final info = await NetworkInfo.read(pack);
  if (info == null) return null;
  try {
    return await compute(_returnLeg, (
      RescueNetwork.file(pack).path,
      info,
      request,
      blocked,
    ));
  } catch (_) {
    return null;
  }
}

Future<GuideRoute?> _returnLeg(
  (String, NetworkInfo, ReturnRequest, Set<String>) args,
) async {
  final (path, info, request, blocked) = args;
  final network = await RescueNetwork._read((path, info));
  return network.roads
      .route(request.start, request.end, request.original, blocked)
      ?.guide(request.original);
}
