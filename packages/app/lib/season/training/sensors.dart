import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const sensorMetrics = {
  'cadence': ('Cadence', 'tr/min'),
  'power': ('Puissance', 'W'),
  'speed': ('Vitesse', 'km/h'),
  'heart': ('Fréquence cardiaque', 'bpm'),
};

const sensorTypes = {
  0x1816: 'Vitesse et cadence',
  0x1818: 'Puissance',
  0x180d: 'Fréquence cardiaque',
  0x1826: 'Vélo d’intérieur',
};

const _channel = MethodChannel('com.hollybike/cycle_sensors');
String bikeName(String key) => key.split(':').skip(2).join(':');
String sensorValue(String key, num value) =>
    '${value.toStringAsFixed(key == 'speed' ? 1 : 0).replaceFirst('.', ',')} ${sensorMetrics[key]!.$2}';

Future<void> pulseTraining() async {
  try {
    await _channel.invokeMethod<void>('pulse');
  } catch (_) {
    // Timing continues on phones without a vibrator.
  }
}

class SensorLink {
  final String id, name;
  final List<int> types;
  int wheel;
  String _state = 'pending';
  String get state => _state;
  int _staleBefore = -1;
  set state(String value) {
    if (value != 'ready') _staleBefore = last ?? _staleBefore;
    _state = value;
  }

  int? battery;
  final readings = <String, ({int at, num value})>{};
  SensorLink(this.id, this.name, this.types, {this.wheel = 2100});
  factory SensorLink.read(Map m) => SensorLink(
    m['id'],
    m['name'] ?? 'Capteur ${m['id'].toString().substring(12)}',
    (m['types'] as List).cast<int>(),
    wheel: m['wheel'] ?? 2100,
  );
  Map<String, dynamic> get association => {
    'id': id,
    'name': name,
    'types': types,
    'wheel': wheel,
  };
  String get capabilities => types.map((t) => sensorTypes[t]).join(' · ');
  bool get wheelSize => types.any((t) => t == 0x1816 || t == 0x1818);
  String get status => switch (state) {
    'ready' => 'Connecté',
    'lost' => 'Liaison interrompue',
    'error' => 'Bluetooth indisponible',
    _ => 'Connexion…',
  };
  int? get last => readings.values.fold<int?>(
    null,
    (a, b) => a == null || a < b.at ? b.at : a,
  );
  void receive(Map packet, int now) {
    if (packet['battery'] case final int level) battery = level;
    for (final key in sensorMetrics.keys) {
      if (packet[key] case final num value) {
        readings[key] = (at: now, value: value);
      }
    }
  }

  bool recent(int now, int at) =>
      state == 'ready' && at > _staleBefore && now >= at && now - at < 5000;
}

/// Device IDs are private to the account, handset and selected bicycle.
/// Only numeric readings can enter a session.
class BikeSensors extends ChangeNotifier {
  static BikeSensors? _active;
  final String scope, bike;
  final found = <String, SensorLink>{}, links = <String, SensorLink>{};
  bool scanning = false, _closed = false;
  String? issue;
  int _lastSample = -1;
  Timer? _timer;
  String get _key => 'ride.ble.v1.$scope.$bike';
  BikeSensors(this.scope, this.bike);
  Future<void> start() async {
    if (_closed || bike.isEmpty) return;
    // A previous page may still be playing its closing animation.
    // It may not receive measurements for, or disconnect, a new owner.
    _active?._release();
    _active = this;
    _channel.setMethodCallHandler(_event);
    late final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      if (!_closed) {
        issue = 'Associations indisponibles sur ce téléphone.';
        notifyListeners();
      }
      return;
    }
    if (_closed) return;
    for (final entry in prefs.getStringList(_key) ?? const <String>[]) {
      try {
        final link = SensorLink.read(jsonDecode(entry));
        links[link.id] = link;
        unawaited(connect(link));
      } catch (_) {
        issue =
            'Relancez la recherche pour remplacer une association illisible.';
      }
    }
    notifyListeners();
  }

  Future<void> _event(MethodCall call) async {
    if (_closed) return;
    if (call.method == 'failed') {
      scanning = false;
      issue = 'Recherche interrompue. Vérifiez le Bluetooth.';
    } else {
      final m = call.arguments as Map;
      final String id = m['id'];
      final link = links[id];
      if (call.method == 'found' && scanning && link == null) {
        if (found.containsKey(id)) return;
        found[id] = SensorLink.read(m);
      } else if (call.method == 'link' && link != null) {
        link.state = m['state'];
      } else if (call.method == 'sample' && link != null) {
        link.receive(m, DateTime.now().millisecondsSinceEpoch);
      } else {
        return;
      }
    }
    notifyListeners();
  }

  /// Consume each notification at most once. Showing the last known
  /// value in the garage must not fill a hole in the workout history.
  JsonMap sample(int now, {int since = 0}) {
    final result = <String, dynamic>{};
    for (final link in links.values) {
      for (final entry in link.readings.entries) {
        final r = entry.value;
        if (r.at >= since && r.at > _lastSample && link.recent(now, r.at)) {
          result.putIfAbsent(entry.key, () => r.value);
        }
      }
    }
    _lastSample = now;
    return result;
  }

  JsonMap display(int now) {
    final result = <String, dynamic>{};
    for (final link in links.values) {
      for (final entry in link.readings.entries) {
        if (link.recent(now, entry.value.at)) {
          result.putIfAbsent(entry.key, () => entry.value.value);
        }
      }
    }
    return result;
  }

  Future<void> search() async {
    if (_closed || scanning) return;
    scanning = true;
    found.clear();
    issue = null;
    notifyListeners();
    try {
      final legacy = await _channel.invokeMethod<bool>('legacy') ?? false;
      if (_closed) return;
      final permissions = legacy
          ? [Permission.locationWhenInUse]
          : [Permission.bluetoothScan, Permission.bluetoothConnect];
      final status = await permissions.request();
      if (_closed) return;
      if (!permissions.every((p) => status[p]?.isGranted == true)) {
        issue = 'Accès refusé. Vous pouvez rouler sans capteur.';
        scanning = false;
      } else {
        await _channel.invokeMethod<void>('scan');
        if (_closed) return;
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 12), () {
          scanning = false;
          if (found.isEmpty) {
            issue = 'Aucun nouveau capteur. Réveillez-le puis réessayez.';
          }
          notifyListeners();
        });
        for (final link in links.values.where((l) => l.state == 'error')) {
          unawaited(connect(link));
        }
      }
    } catch (_) {
      if (_closed) return;
      scanning = false;
      issue = 'Activez le Bluetooth et vérifiez les autorisations.';
    }
    if (!_closed) notifyListeners();
  }

  Future<void> save(SensorLink link, {bool remove = false}) async {
    if (!remove && links.length >= 8 && !links.containsKey(link.id)) {
      issue = 'Huit capteurs au maximum par vélo.';
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (_closed) return;
    if (remove) {
      links.remove(link.id);
    } else {
      links[link.id] = link;
      found.remove(link.id);
    }
    await prefs.setStringList(_key, [
      for (final l in links.values) jsonEncode(l.association),
    ]);
    if (_closed) return;
    issue = null;
    if (remove) {
      try {
        await _channel.invokeMethod<void>('disconnect', link.id);
      } catch (_) {}
    } else {
      await connect(link);
    }
    if (!_closed) notifyListeners();
  }

  Future<void> connect(SensorLink link) async {
    if (_closed) return;
    link.state = 'pending';
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('connect', {
        'id': link.id,
        'wheel': link.wheel,
      });
    } catch (_) {
      if (!_closed) {
        link.state = 'error';
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    _closed = true;
    _timer?.cancel();
    if (_active == this) {
      _active = null;
      _channel.setMethodCallHandler(null);
      unawaited(_disconnect());
    }
  }

  Future<void> _disconnect() async {
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {}
  }
}

Future<void> openSensors(BuildContext context, String bike) => openClubPage(
  context,
  (api) => SensorPage(sensors: BikeSensors(accountFolder(api.session), bike)),
);

class SensorPage extends StatefulWidget {
  final BikeSensors sensors;
  final bool initialize;
  const SensorPage({super.key, required this.sensors, this.initialize = true});
  @override
  State<SensorPage> createState() => _SensorPageState();
}

class _SensorPageState extends State<SensorPage> {
  BikeSensors get sensors => widget.sensors;
  Timer? _clock;
  @override
  void initState() {
    super.initState();
    if (widget.initialize) {
      unawaited(sensors.start());
      _clock = Timer.periodic(
        const Duration(seconds: 3),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    sensors.dispose();
    super.dispose();
  }

  Future<void> _configure(SensorLink link) async {
    final field = GlobalKey<FormState>();
    int wheel = link.wheel;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(link.name),
        content: SingleChildScrollView(
          child: Form(
            key: field,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Text('${link.capabilities} · ${bikeName(sensors.bike)}'),
                if (link.wheelSize) ...[
                  const Text(
                    'Indiquez la circonférence de la roue si le capteur en compte les tours.',
                  ),
                  TextFormField(
                    initialValue: '$wheel',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Circonférence (mm)',
                    ),
                    validator: (s) {
                      final n = int.tryParse(s ?? '');
                      return n == null || n < 500 || n > 3500
                          ? 'De 500 à 3 500 mm'
                          : null;
                    },
                    onSaved: (s) => wheel = int.parse(s!),
                  ),
                ],
                const Text(
                  'Ce téléphone se reconnectera au capteur pendant les séances de ce vélo.',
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
              if (field.currentState!.validate()) {
                field.currentState!.save();
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Associer'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      link.wheel = wheel;
      await sensors.save(link);
    }
  }

  @override
  Widget build(BuildContext context) => EventWorkspace(
    title: 'Capteurs',
    body: ListenableBuilder(
      listenable: sensors,
      builder: (context, _) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final theme = Theme.of(context);
        return ClubList(
          children: [
            ClubCard(
              bikeName(sensors.bike),
              icon: Icons.bluetooth_rounded,
              highlighted: true,
              children: [
                const Text(
                  'Réveillez le capteur. Autorisez les appareils à proximité pour le repérer. Sur Android 11 et antérieur, la recherche Bluetooth nécessite aussi l’autorisation de localisation.',
                ),
                FilledButton.icon(
                  onPressed: sensors.scanning ? null : sensors.search,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: Text(
                    sensors.scanning ? 'Recherche…' : 'Associer un capteur',
                  ),
                ),
                if (sensors.scanning) const LinearProgressIndicator(),
                if (sensors.issue != null) Text(sensors.issue!),
              ],
            ),
            for (final link in sensors.found.values)
              ListTile(
                leading: const Icon(Icons.sensors_rounded),
                title: Text(link.name),
                subtitle: Text(link.capabilities),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: () => _configure(link),
              ),
            if (sensors.links.isEmpty)
              const Text(
                'Aucun capteur associé à ce vélo. Les séances restent disponibles.',
              ),
            for (final l in sensors.links.values)
              ClubCard(
                l.name,
                icon: l.state == 'ready'
                    ? Icons.bluetooth_connected
                    : Icons.bluetooth_disabled,
                children: [
                  Text(l.capabilities),
                  Text(
                    [
                      l.status,
                      if (l.battery != null) 'Batterie ${l.battery} %',
                    ].join(' · '),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: l.state == 'ready'
                          ? theme.colorScheme.secondary
                          : theme.colorScheme.tertiary,
                    ),
                  ),
                  if (l.last == null) const Text('Aucune mesure reçue.'),
                  for (final item in l.readings.entries)
                    Text(
                      '${sensorMetrics[item.key]!.$1} · ${sensorValue(item.key, item.value.value)}\n${DateFormat("dd/MM à HH:mm:ss").format(DateTime.fromMillisecondsSinceEpoch(item.value.at))}${l.recent(now, item.value.at) ? "" : " · Dernière valeur connue"}',
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (l.wheelSize)
                        TextButton(
                          onPressed: () => _configure(l),
                          child: Text('Roue · ${l.wheel} mm'),
                        ),
                      if (l.state != 'ready')
                        TextButton(
                          onPressed: () => sensors.connect(l),
                          child: const Text('Reconnecter'),
                        ),
                      TextButton(
                        onPressed: () => sensors.save(l, remove: true),
                        child: const Text('Dissocier'),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
