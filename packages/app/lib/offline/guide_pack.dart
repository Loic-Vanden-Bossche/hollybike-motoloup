import 'dart:math' as math;

import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/journey/navigation/guide_pin.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_scene.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'pack.dart';
import 'saved_station.dart';
import 'tiles.dart';

typedef _Station = ({Location point, Json data});

/// A single session's public basemap and fuel snapshot. No route, participant
/// or authentication data from the download is passed to the renderer.
class GuidePack {
  final OfflineLibrary _library;
  final Pack _pack;
  GuidePack(this._library, this._pack);
  Pack get pack => _pack;
  OfflineLibrary get library => _library;

  bool get available =>
      !_library.closed && _library.copyOf(_pack.id, _pack.day) == _pack;

  Map<String, Object>? get projectedTiles =>
      available ? _pack.projectedTiles : null;

  static GuidePack? resolve(
    OfflineLibrary? library,
    SessionKey session,
    int? event,
    int? step, {
    GuidePack? requested,
    GuideRoute? route,
  }) {
    if (library == null || library.closed || library.session != session) {
      return null;
    }
    bool matches(Pack pack) =>
        event != null &&
        pack.id == event &&
        (step == null || pack.steps.any((s) => s['id'] == step));
    if (requested != null) {
      return requested._library == library &&
              requested.available &&
              matches(requested._pack)
          ? requested
          : null;
    }
    final packs = [...library.packs.values, ...library.dayPacks.values]
      ..sort((a, b) => b.saved.compareTo(a.saved));
    // A personal ride can use downloaded streets in the same area, without
    // opening the event or borrowing its route, crew or schedule.
    GuidePack? nearby;
    var best = 0;
    for (final pack in packs) {
      final local = GuidePack(library, pack);
      if (matches(pack)) return local;
      if (route == null) continue;
      final level = local.zoom(route.path.first) ?? 0;
      if (level > best) {
        nearby = local;
        best = level;
      }
    }
    return nearby;
  }

  /// Use the actual Web Mercator tile, not the rectangular bounds of a loop.
  /// A partially downloaded map may still have usable lower detail levels.
  String key(Location point, int z) {
    final n = 1 << z;
    final x = ((point.x + 180) * n / 360).floor() % n;
    final sin = math.sin(point.y * math.pi / 180);
    final y = ((.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * n)
        .floor();
    return 'v-$z-$x-$y';
  }

  final _missing = <String>{};
  int? zoom(Location point) {
    if (!available) return null;
    final files = _pack.map['files'] as Map;
    for (var z = 12; z >= 7; z--) {
      final name = key(point, z);
      if (files.containsKey(name) && !_missing.contains(name)) return z;
    }
    return null;
  }

  int get terrain => _pack.map['terrain'] as int;

  Future<String?> tile(String name) async {
    if (!available) return null;
    final bytes = await _pack.tile(name);
    if (!available) return null;
    if (bytes == null &&
        name.startsWith('v-') &&
        (_pack.map['files'] as Map).containsKey(name)) {
      _missing.add(name);
    }
    return bytes;
  }

  String _age(int now, DateTime saved) {
    final age = DateTime.fromMillisecondsSinceEpoch(now).difference(saved);
    if (age.isNegative) return 'âge inconnu';
    if (age.inDays >= 1) return '${age.inDays} j';
    if (age.inHours >= 1) return '${age.inHours} h';
    if (age.inMinutes >= 1) return '${age.inMinutes} min';
    return '< 1 min';
  }

  String status(GuideSession session, int now) {
    if (!available) return 'TRACÉ SEUL';
    final camera = session.camera(valid: session.fresh(now));
    final level = zoom(camera.center);
    if (level == null) {
      return (_pack.map['files'] as Map).keys.any((k) => k.startsWith('v-'))
          ? 'HORS ZONE · TRACÉ SEUL'
          : 'TRACÉ SEUL';
    }
    if (!session.off && session.fresh(now)) {
      // Follow the active leg, including a personal fuel stop or return leg.
      for (var offset = 250; offset <= 2000; offset += 250) {
        final at = math.min(session.at + offset, session.current.length);
        final ahead = zoom(session.current.point(at));
        if (ahead == null || level >= 10 && ahead < 10) {
          final change = ahead == null ? 'FIN DE ZONE' : 'FOND SIMPLIFIÉ';
          return '$change · ≈ ${guideDistance(at - session.at)}';
        }
        if (at == session.current.length) break;
      }
    }
    final mode = level < 10 ? 'FOND SIMPLIFIÉ' : 'HORS LIGNE';
    return '$mode · ${_age(now, _pack.saved)}';
  }

  late final _stations = <_Station>[
    for (final data in _pack.stations)
      if (_location(data['point']) case final point?)
        (data: data, point: point),
  ];

  static Location? _location(dynamic value) {
    if (value is! List) return null;
    try {
      return Location.read(value);
    } on FormatException {
      return null;
    }
  }

  Location? _anchor;
  List<_Station> _area = const [];

  // A multi-day download may cover hundreds of kilometres. Only re-scan
  // its catalog after leaving the local area, never on every compass tick.
  List<(_Station, double)> _nearby(Location center, int radius) {
    if (!available) return const [];
    if (_anchor == null || _anchor!.distance(center) > 500) {
      _anchor = center;
      _area = _stations.where((s) => center.distance(s.point) < 26000).toList();
    }
    final result = <(_Station, double)>[];
    for (final station in _area) {
      final distance = center.distance(station.point);
      if (distance <= radius) result.add((station, distance));
    }
    return result..sort((a, b) => a.$2.compareTo(b.$2));
  }

  Iterable<GuidePin> pins(GuideSession session, {required bool valid}) sync* {
    if (!valid || session.awaitingFix || session.checkingDirection) return;
    for (final (station, _) in _nearby(session.fix!.point, 1500).take(6)) {
      yield GuidePin(point: station.point, kind: 'station', label: '');
    }
  }
}

/// Inline in the stop-only panel so motion dismisses the price list, too.
class GuidePackDetails extends StatelessWidget {
  final GuidePack saved;
  final GuideSession session;

  const GuidePackDetails({
    super.key,
    required this.saved,
    required this.session,
  });

  @override
  Widget build(BuildContext context) {
    if (!saved.available) return const SizedBox.shrink();
    final pack = saved._pack;
    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = session.fresh(now);
    final center = fresh
        ? session.fix!.point
        : session.current.point(session.at);
    final stations = saved._nearby(center, 25000);
    final prices = pack.data['prices'];
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final covered = saved.zoom(center) != null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: Icon(Icons.offline_pin_outlined, color: c.secondary),
              title: Text(
                covered && RideMap.supported
                    ? 'Carte téléchargée'
                    : 'Tracé seul hors connexion',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                [
                  'Copie locale · ${saved._age(now, pack.saved)}',
                  if (!covered) 'Fond indisponible ici.',
                  if (covered)
                    'Le tracé reste visible en dehors de la zone téléchargée.',
                ].join('\n'),
              ),
            ),
            const Divider(height: 1),
            if (stations.isEmpty)
              const ListTile(
                leading: Icon(Icons.local_gas_station_outlined),
                title: Text('Aucune station enregistrée à moins de 25 km'),
              )
            else
              ExpansionTile(
                key: const PageStorageKey('saved-stations'),
                leading: Icon(
                  Icons.local_gas_station_rounded,
                  color: c.secondary,
                ),
                title: const Text('Stations enregistrées'),
                subtitle: Text(
                  [
                    fresh
                        ? 'À proximité · à vol d’oiseau'
                        : 'Depuis le tracé · à vol d’oiseau',
                    'DGCCRF${prices is int ? ' · ${saved._age(now, DateTime.fromMillisecondsSinceEpoch(prices))}' : ''}',
                  ].join('\n'),
                ),
                childrenPadding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Text(
                    'Les plus proches dans un rayon de 25 km. Prix et disponibilité à vérifier sur place.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  for (final (station, distance) in stations.take(6))
                    SavedStation(
                      data: station.data,
                      distance: guideDistance(distance),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
