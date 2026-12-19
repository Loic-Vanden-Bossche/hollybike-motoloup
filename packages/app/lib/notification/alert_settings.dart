import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'inbox.dart';
import 'notice_card.dart';

class AlertSettingsScreen extends StatefulWidget {
  const AlertSettingsScreen({
    super.key,
    required this.api,
    required this.initial,
    required this.onPermissionGranted,
    required this.onClose,
  });

  final InboxApi api;
  final InboxPage initial;
  final VoidCallback onPermissionGranted;
  final VoidCallback onClose;

  @override
  State<AlertSettingsScreen> createState() => _AlertSettingsScreenState();
}

class _AlertSettingsScreenState extends State<AlertSettingsScreen>
    with WidgetsBindingObserver {
  late final InboxJson _values = {
    'enabled': true,
    'quiet': false,
    'discreet': false,
    'from': 1320,
    'until': 480,
    'zone': 'Europe/Paris',
    ...widget.initial.settings,
  };
  late final _muted = Set<String>.from(_values['muted'] ?? const []);
  bool _saving = false;
  bool? _granted;
  String? _zone;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initial.push) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.initial.push) _check();
  }

  Future<void> _check({bool request = false}) async {
    try {
      final status = request
          ? await Permission.notification.request()
          : await Permission.notification.status;
      if (!mounted) return;
      if (request && status.isPermanentlyDenied) await openAppSettings();
      if (!mounted) return;
      if (_granted != true && status.isGranted) widget.onPermissionGranted();
      setState(() => _granted = status.isGranted);
    } catch (_) {
      if (mounted) setState(() => _granted = false);
    }
    try {
      final zone = await const MethodChannel('com.hollybike/system')
          .invokeMethod<String>('timeZone');
      if (mounted && zone != null) {
        setState(() {
          _zone = zone;
          if (!_values['quiet']) _values['zone'] = zone;
        });
      }
    } catch (_) {
      // Retain the named account zone shown to the user.
    }
  }

  Future<void> _time(String name) async {
    final int minutes = _values[name];
    final picked = await showTimePicker(
      context: context,
      helpText: name == 'from' ? 'Début du silence' : 'Fin du silence',
      cancelText: 'Annuler',
      confirmText: 'Valider',
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (mounted && picked != null) {
      setState(() => _values[name] = picked.hour * 60 + picked.minute);
    }
  }

  String _clock(int value) =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';

  Future<void> _save() async {
    if (_values['quiet'] && _values['from'] == _values['until']) {
      setState(() => _error = 'Choisissez deux horaires différents.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await widget.api.change(
        'settings',
        settings: {..._values, 'muted': _muted.toList()},
      );
      if (mounted) widget.onClose();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Réglages non enregistrés. Réessayez.';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(290);
    final enabled = _values['enabled'] as bool;
    final push = widget.initial.push;
    Widget toggle(IconData icon, String title, String key, {String? hint}) =>
        SwitchListTile(
          secondary: compact ? null : Icon(icon, color: c.secondary),
          title: Text(title),
          subtitle: hint == null ? null : Text(hint),
          value: _values[key],
          onChanged: (v) => setState(() => _values[key] = v),
        );
    Widget panel(List<Widget> children) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.outline.withValues(alpha: .18)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: children),
      ),
    );
    return Scaffold(
      backgroundColor: c.primary,
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onClose),
        title: const FittedBox(child: Text('Mes alertes')),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _saving,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          push
                              ? 'Ces réglages s’appliquent à tous vos appareils. Tous les messages restent disponibles dans l’application.'
                              : 'Ce serveur propose les notifications dans l’application uniquement. Les alertes Android sont indisponibles.',
                          style: TextStyle(
                            color: c.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        if (push) ...[
                          const SizedBox(height: 16),
                          panel([
                            toggle(
                              Icons.notifications_active_outlined,
                              'Alertes sur le téléphone',
                              'enabled',
                            ),
                            if (enabled && _granted == false)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: TextButton.icon(
                                  onPressed: () => _check(request: true),
                                  icon: const Icon(Icons.settings_outlined),
                                  label: const Text(
                                    'Autoriser sur cet appareil',
                                  ),
                                ),
                              ),
                          ]),
                          if (enabled) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 24, 0, 10),
                              child: Text(
                                'Mes sorties',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            panel([
                              for (final entry in alertCategories.entries)
                                SwitchListTile(
                                  secondary: compact
                                      ? null
                                      : Icon(
                                          alertIcon(entry.key),
                                          color: _muted.contains(entry.key)
                                              ? c.outline
                                              : c.secondary,
                                        ),
                                  title: Text(entry.value),
                                  value: !_muted.contains(entry.key),
                                  onChanged: (v) => setState(() {
                                    if (v) {
                                      _muted.remove(entry.key);
                                    } else {
                                      _muted.add(entry.key);
                                    }
                                  }),
                                ),
                            ]),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 24, 0, 10),
                              child: Text(
                                'Tranquillité',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            panel([
                              toggle(
                                Icons.visibility_off_outlined,
                                'Masquer le contenu',
                                'discreet',
                                hint: 'Seul le nom HollyBike apparaît dans les alertes.',
                              ),
                              toggle(
                                Icons.bedtime_outlined,
                                'Horaires silencieux',
                                'quiet',
                                hint: 'Aucun envoi pendant cette période.',
                              ),
                              if (_values['quiet']) ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    for (final key in ['from', 'until'])
                                      OutlinedButton(
                                        onPressed: () => _time(key),
                                        child: Text(
                                          "${key == 'from' ? 'De' : 'À'} ${_clock(_values[key])}",
                                        ),
                                      ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    _values['zone'],
                                    style: TextStyle(color: c.outline),
                                  ),
                                ),
                                if (_zone != null && _zone != _values['zone'])
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _values['zone'] = _zone),
                                    child: Text('Utiliser $_zone'),
                                  ),
                              ],
                            ]),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: c.error)),
                if (push)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        child: Text(
                          _saving ? 'Enregistrement…' : 'Enregistrer',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
