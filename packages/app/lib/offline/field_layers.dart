import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';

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
  bool _busy = false, _failed = false;
  Future<void> _toggle(String key, bool value) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.layers.set(key, value);
      await widget.preview();
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final layers = widget.layers;
    String size(int bytes) =>
        '${(bytes / 1e6).toStringAsFixed(1)} Mo enregistrés';
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
        children: [
          Text(
            'Choisir les couches',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Text(
            'Aperçu sur la carte au zoom actuel. Réglages conservés pour cette pratique.',
          ),
          for (final (key, label) in layerChoices.entries.map(
            (e) => (e.key, e.value),
          ))
            Builder(
              builder: (ctx) {
                final available = switch (key) {
                  'junctions' => layers.junctionBytes > 0,
                  'marks' => true,
                  _ => layers.elevation,
                };
                return SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  subtitle: Text(switch (key) {
                    'junctions' =>
                      available
                          ? '${size(layers.junctionBytes)} · zoom 12+'
                          : 'Téléchargez la zone de calcul.',
                    'marks' =>
                      'Départ, arrivée et lieux enregistrés · 0 Mo de plus',
                    'contours' =>
                      available
                          ? '50 ou 100 m · zoom 10+ · 0 Mo de plus'
                          : 'Relief indisponible',
                    _ =>
                      available
                          ? '${size(layers.reliefBytes)} · inclus dans la carte'
                          : 'Complétez la carte hors connexion.',
                  }),
                  value: layers.enabled.contains(key),
                  onChanged:
                      _busy || !available && !layers.enabled.contains(key)
                      ? null
                      : (v) => _toggle(key, v),
                );
              },
            ),
          if (_failed) const Text('Réglage non enregistré. Réessayez.'),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retour à la carte'),
          ),
        ],
      ),
    );
  }
}
