import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'pack.dart';

String exitCoordinates(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

class ExitNote {
  final String name, access;
  final double lat, lon;
  const ExitNote(this.name, this.access, this.lat, this.lon);
  String get label => exitCoordinates(lat, lon);
  Map<String, Object> get json => {
    'name': name,
    'access': access,
    'lat': lat,
    'lon': lon,
  };

  factory ExitNote.read(Map item) {
    final lat = (item['lat'] as num).toDouble(),
        lon = (item['lon'] as num).toDouble();
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) {
      throw const FormatException();
    }
    return ExitNote(item['name'], item['access'], lat, lon);
  }
  static Future<List<ExitNote>> load(Directory root, int event) async {
    final file = File('${root.path}/mountain-$event.json');
    if (!await file.exists()) return [];
    final data = jsonDecode(await file.readAsString()) as List;
    return data.map((e) => ExitNote.read(e as Map)).toList();
  }

  static Future<void> save(
    Directory root,
    int event,
    List<ExitNote> notes,
  ) async {
    final path = '${root.path}/mountain-$event.json',
        stage = File('$path.next');
    await stage.writeAsString(
      jsonEncode(notes.map((n) => n.json).toList()),
      flush: true,
    );
    await stage.rename(path);
  }
}

class MountainExit extends StatefulWidget {
  final OfflineLibrary library;
  final Pack pack;
  final void Function(List<double>) focus;
  const MountainExit({
    super.key,
    required this.library,
    required this.pack,
    required this.focus,
  });
  @override
  State<MountainExit> createState() => _MountainExitState();
}

class _MountainExitState extends State<MountainExit> {
  List<ExitNote>? _notes;
  String? _error;
  bool _searching = false, _disabled = false, _saving = false;
  Position? _last;
  Timer? _timer;
  bool get _active => mounted && !widget.library.closed;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_active) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _notes = await ExitNote.load(widget.library.root, widget.pack.id);
    } catch (_) {
      _error = 'Impossible de lire les notes. Le fichier est conservé.';
    }
    if (_active) setState(() {});
    await _locate(false);
  }

  Future<void> _locate(bool refresh) async {
    if (!_active || _searching) return;
    setState(() => _searching = true);
    try {
      _disabled = !await Geolocator.isLocationServiceEnabled();
      var permission = await Geolocator.checkPermission();
      if (refresh && !_disabled && permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!const {
        LocationPermission.always,
        LocationPermission.whileInUse,
      }.contains(permission)) {
        _last = null;
        if (refresh) _error = 'Localisation non autorisée. Vos points de sortie restent consultables.';
        return;
      }
      final previous = await Geolocator.getLastKnownPosition();
      if (previous != null &&
          (_last == null || previous.timestamp.isAfter(_last!.timestamp))) {
        _last = previous;
      }
      if (refresh && !_disabled) {
        _last = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
        if (_notes != null) _error = null;
      }
    } catch (_) {
      _disabled = true;
      if (refresh) _error = 'Pas de mesure récente. Vérifiez le GPS.';
    } finally {
      if (_active) setState(() => _searching = false);
    }
  }

  Future<void> _save(List<ExitNote> next) async {
    if (!_active || _saving) return;
    setState(() => _saving = true);
    try {
      await ExitNote.save(widget.library.root, widget.pack.id, next);
      _notes = next;
      _error = null;
    } catch (_) {
      _error = 'Modification non enregistrée. Vérifiez l’espace disponible.';
    } finally {
      if (_active) setState(() => _saving = false);
    }
  }

  Future<void> _add([ExitNote? initial]) async {
    var name = initial?.name ?? '',
        access = initial?.access ?? '',
        latitude = initial?.lat.toString() ?? '',
        longitude = initial?.lon.toString() ?? '';
    final form = GlobalKey<FormState>();
    double? number(String value) =>
        double.tryParse(value.trim().replaceAll(',', '.'));
    Widget coordinate(
      String title,
      String value,
      int limit,
      ValueChanged<String> set,
    ) => TextFormField(
      initialValue: value,
      onChanged: set,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(labelText: title),
      validator: (s) {
        final n = number(s ?? '');
        return n == null || !n.isFinite || n.abs() > limit
            ? 'Entre -$limit et $limit'
            : null;
      },
    );
    final note = await showDialog<ExitNote>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Préparer une sortie du massif'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                TextFormField(
                  initialValue: name,
                  onChanged: (v) => name = v,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Nom du lieu'),
                  validator: (s) =>
                      s == null || s.trim().isEmpty ? 'Indiquez un lieu' : null,
                ),
                coordinate('Latitude', latitude, 90, (v) => latitude = v),
                coordinate('Longitude', longitude, 180, (v) => longitude = v),
                TextFormField(
                  initialValue: access,
                  onChanged: (v) => access = v,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Accès et notes',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                  ctx,
                  ExitNote(
                    name.trim(),
                    access.trim(),
                    number(latitude)!,
                    number(longitude)!,
                  ),
                );
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    final notes = _notes;
    if (note == null || notes == null || !_active) return;
    if (initial != null && notes.contains(initial)) {
      await _save([for (final item in notes) item == initial ? note : item]);
    } else {
      await _save([...notes, note]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _last;
    final age = p == null ? null : DateTime.now().difference(p.timestamp);
    final old =
        _disabled || age == null || age.isNegative || age.inSeconds > 60;
    final valid =
        p != null &&
        p.latitude.isFinite &&
        p.longitude.isFinite &&
        p.latitude.abs() <= 90 &&
        p.longitude.abs() <= 180 &&
        p.accuracy.isFinite &&
        p.accuracy >= 0;
    final coords = valid ? exitCoordinates(p.latitude, p.longitude) : null;
    final stamp = valid
        ? '${DateFormat("dd/MM à HH:mm:ss").format(p.timestamp.toLocal())} · précision ± ${p.accuracy.ceil()} m'
        : '';
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Points de sortie du massif')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Text(widget.pack.title, style: theme.textTheme.titleLarge),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Text(
                      !valid
                          ? 'Position indisponible'
                          : old
                          ? 'Ancienne mesure GPS'
                          : 'Dernière mesure GPS',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: old
                            ? theme.colorScheme.tertiary
                            : theme.colorScheme.secondary,
                      ),
                    ),
                    if (coords != null) ...[
                      SelectableText(coords, style: theme.textTheme.titleLarge),
                      Text(stamp),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.copy),
                        label: const Text('Copier mes coordonnées'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text:
                                  '${old ? "Ancienne mesure GPS" : "GPS"} · $coords · $stamp',
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Coordonnées copiées. Aucun message envoyé.',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                    FilledButton(
                      onPressed: _searching ? null : () => _locate(true),
                      child: Text(
                        _searching ? 'Recherche…' : 'Actualiser ma position',
                      ),
                    ),
                    const Text(
                      'Aucun appel ni message automatique. Sans réseau, transmettre ces informations peut être impossible.',
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 12),
            Text(
              'Mes repères hors connexion',
              style: theme.textTheme.titleMedium,
            ),
            const Text(
              'Ces notes restent sur ce téléphone. Vérifiez les accès avant le départ.',
            ),
            if (_notes case final notes?) ...[
              for (final note in notes)
                Card(
                  child: ListTile(
                    title: Text(note.name),
                    subtitle: Text('${note.label}\n${note.access}'),
                    onTap: () {
                      if (!_active) return;
                      Navigator.pop(context);
                      widget.focus([note.lon, note.lat]);
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Modifier ce repère',
                          onPressed: _saving ? null : () => _add(note),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Retirer ce repère',
                          onPressed: _saving
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('Retirer ${note.name} ?'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx),
                                          child: const Text('Annuler'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Retirer'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await _save([...notes]..remove(note));
                                  }
                                },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _saving ? null : () => _add(),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('Ajouter un point de sortie'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
