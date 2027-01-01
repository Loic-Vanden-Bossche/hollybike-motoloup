import 'dart:convert';
import 'dart:io';

import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';

import 'mountain_exit.dart';
import 'pack.dart';
import 'rescue/network.dart';

const layerChoices = {
  'relief': 'Relief',
  'contours': 'Courbes de niveau',
  'marks': 'Repères du parcours',
  'junctions': 'Intersections',
};

class FieldLayers {
  final Directory root;
  final Pack pack;
  final String activity;
  late final File _file = File(
    '${root.path}/layers-${const {'moto', 'road', 'leisure', 'hybrid', 'mtb', 'gravel'}.contains(activity) ? activity : "moto"}',
  );
  final enabled = <String>{'relief', 'marks'};
  int junctionBytes = 0;
  bool get elevation => pack.map['terrain'] >= 7;
  int get reliefBytes => (pack.map['files'] as Map).entries
      .where((e) => e.key.toString().startsWith('r-'))
      .fold(0, (n, e) => n + (e.value as int));
  List<List<double>>? _junctions;
  FieldLayers(this.root, this.pack, this.activity);

  Future<void> read() async {
    try {
      final keys = (jsonDecode(await _file.readAsString()) as List)
          .whereType<String>()
          .where(layerChoices.containsKey)
          .toList();
      enabled
        ..clear()
        ..addAll(keys);
    } catch (_) {}
    try {
      junctionBytes = (await NetworkInfo.read(pack))?.bytes ?? 0;
    } catch (_) {}
  }

  Future<void> set(String key, bool on) async {
    final next = {...enabled};
    if (on) {
      next.add(key);
    } else {
      next.remove(key);
    }
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(jsonEncode(next.toList()), flush: true);
    await tmp.rename(_file.path);
    enabled
      ..clear()
      ..addAll(next);
  }

  Future<String> script(bool day, {bool guide = false}) async {
    final points = <List<double>>[];
    if (enabled.contains('marks')) {
      for (final p in [...pack.cyclePlaces, ...pack.stations]) {
        try {
          final loc = Location.read(p['point']);
          points.add([loc.x, loc.y]);
        } catch (_) {}
      }
      try {
        for (final note in await ExitNote.load(root, pack.id)) {
          points.add([note.lon, note.lat]);
        }
      } catch (_) {}
    }
    final jumps = enabled.contains('junctions') && junctionBytes > 0;
    if (jumps && _junctions == null) {
      final network = await RescueNetwork.open(pack);
      _junctions = [
        for (final p in (network?.intersections ?? const <Location>[]).take(
          10000,
        ))
          [p.x, p.y],
      ];
    }
    final settings = jsonEncode({
      'day': day,
      'z': pack.map['terrain'],
      'relief': enabled.contains('relief') && elevation,
      'marks': enabled.contains('marks'),
      'contours': enabled.contains('contours') && elevation,
      'points': points,
      'junctions': jumps ? _junctions : [],
    });
    return 'showField(${guide ? "guideMap" : "savedMap"},$settings)';
  }
}

class LayerPanel extends StatefulWidget {
  final FieldLayers layers;
  final Future<void> Function() preview;
  const LayerPanel({super.key, required this.layers, required this.preview});
  @override
  State<LayerPanel> createState() => _LayerPanelState();
}

class _LayerPanelState extends State<LayerPanel> {
  bool _busy = false;
  String? _error;

  Future<void> _toggle(String key, bool value) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.layers.set(key, value);
      await widget.preview();
    } catch (_) {
      _error = widget.layers.enabled.contains(key) == value
          ? 'Réglage enregistré. Rouvrez la carte pour actualiser l’aperçu.'
          : 'Réglage non enregistré. Réessayez.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _layer(String key, String label) {
    final layers = widget.layers;
    final enabled = layers.enabled.contains(key);
    String size(int bytes) =>
        '${(bytes / 1e6).toStringAsFixed(1).replaceFirst('.', ',')} Mo enregistrés';
    final (icon, available, hint) = switch (key) {
      'junctions' => (
        Icons.alt_route_rounded,
        layers.junctionBytes > 0,
        layers.junctionBytes > 0
            ? '${size(layers.junctionBytes)} · zoom 12+'
            : 'Téléchargez la zone de calcul.',
      ),
      'marks' => (
        Icons.place_outlined,
        true,
        'Départ, arrivée et lieux enregistrés · 0 Mo de plus',
      ),
      'contours' => (
        Icons.terrain_rounded,
        layers.elevation,
        layers.elevation
            ? '50 ou 100 m · zoom 10+ · 0 Mo de plus'
            : 'Relief indisponible',
      ),
      _ => (
        Icons.landscape_outlined,
        layers.elevation,
        layers.elevation
            ? '${size(layers.reliefBytes)} · inclus dans la carte'
            : 'Complétez la carte hors connexion.',
      ),
    };
    return RideSwitch(
      leading: RideIconTile(icon),
      title: Text(label),
      subtitle: Text(hint),
      value: enabled,
      onChanged: _busy || !available && !enabled
          ? null
          : (v) => _toggle(key, v),
    );
  }

  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Choisir les couches',
    icon: Icons.layers_outlined,
    subtitle: 'Aperçu au zoom actuel. Réglages conservés pour cette pratique.',
    footer: FilledButton.icon(
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.map_outlined),
      label: const Text('Retour à la carte', textAlign: TextAlign.center),
    ),
    children: [
      RideActions(
        children: [
          for (final entry in layerChoices.entries)
            _layer(entry.key, entry.value),
        ],
      ),
      if (_error case final message?)
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
