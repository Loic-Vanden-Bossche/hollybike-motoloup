import 'package:hollybike/event/practice/sections.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'bloc/notification_bloc.dart' show NotificationBloc;

import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/notification/permission.dart';
import 'package:permission_handler/permission_handler.dart';

import 'inbox.dart';
import 'notice_card.dart';
import 'ride_settings_screen.dart';
import 'settings_ui.dart';

class AlertSettingsScreen extends StatefulWidget {
  const AlertSettingsScreen({
    super.key,
    required this.api,
    required this.initial,
    required this.onPermissionGranted,
    required this.onClose,
  });

  final InboxApi api;
  final InboxPage? initial;
  final VoidCallback onPermissionGranted;
  final VoidCallback onClose;

  @override
  State<AlertSettingsScreen> createState() => _AlertSettingsScreenState();
}

class _AlertSettingsScreenState extends State<AlertSettingsScreen>
    with WidgetsBindingObserver {
  late final InboxJson _original = {
    'enabled': true,
    'quiet': false,
    'discreet': false,
    'from': 1320,
    'until': 480,
    'zone': 'Europe/Paris',
    ...?widget.initial?.settings,
  };
  late final InboxJson _values = {..._original};
  late final _originalMuted = Set<String>.from(_original['muted'] ?? const []);
  late final _muted = {..._originalMuted};

  bool _dirty() =>
      !setEquals(_muted, _originalMuted) ||
      _original.keys.any((key) => _original[key] != _values[key]);
  bool _saving = false;
  bool _requesting = false;
  bool? _granted;
  String? _zone;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initial?.push == true) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.initial?.push == true) {
      _check();
    }
  }

  Future<void> _check({bool request = false}) async {
    if (_requesting) return;
    try {
      if (request) setState(() => _requesting = true);
      final status = request
          ? await NotificationAccess.request()
          : await Permission.notification.status;
      if (!mounted) return;
      if (request && status.isPermanentlyDenied) {
        await openNotificationSettings(context);
      }
      if (!mounted) return;
      if (_granted != true && status.isGranted) widget.onPermissionGranted();
      setState(() => _granted = status.isGranted);
    } catch (_) {
      if (mounted) setState(() => _granted = false);
    } finally {
      if (mounted && request) setState(() => _requesting = false);
    }
    try {
      final zone = await const MethodChannel('com.hollybike/system')
          .invokeMethod<String>('timeZone');
      if (mounted && zone != null) {
        setState(() {
          _zone = zone;
          // Discovering the device zone is not a user edit.
          if (!_values['quiet'] && _values['zone'] == _original['zone']) {
            _original['zone'] = _values['zone'] = zone;
          }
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
    if (_saving) return;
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
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: _dirty,
    busy: _saving || _requesting,
    onSave: _save,
    onLeave: widget.onClose,
    child: _settings(context),
  );

  Widget _settings(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(290);
    final enabled = _values['enabled'] as bool;
    final push = widget.initial?.push == true;
    Widget toggle(IconData icon, String title, String key, {String? hint}) =>
        SwitchListTile(
          secondary: compact ? null : Icon(icon, color: c.secondary),
          title: Text(title),
          subtitle: hint == null ? null : Text(hint),
          value: _values[key],
          onChanged: (v) => setState(() {
            _values[key] = v;
            _error = null;
          }),
        );
    return Scaffold(
      backgroundColor: c.primary,
      appBar: AppBar(
        leading: const BackButton(),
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
                        const SectionAlerts(),
                        SettingsPanel([
                          ListTile(
                            leading: compact
                                ? null
                                : Icon(Icons.speed_rounded, color: c.secondary),
                            title: const Text('Suivi en direct'),
                            subtitle: const Text(
                              'Affichage, voix et bilan sur cet appareil',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const RideSettingsScreen(),
                              ),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 16),
                        if (!push)
                          Text(
                            widget.initial == null
                                ? 'Les alertes du club nécessitent une connexion au serveur.'
                                : 'Ce serveur propose les notifications dans l’application uniquement. Les alertes de sortie Android sont indisponibles.',
                          ),
                        if (push) ...[
                          SettingsPanel([
                            toggle(
                              Icons.notifications_active_outlined,
                              'Alertes sur le téléphone',
                              'enabled',
                              hint: 'Ce réglage vaut pour tous vos appareils. Vos messages restent dans HollyBike.',
                            ),
                            if (context.read<NotificationBloc?>()
                                case final bloc?
                                when enabled && _granted == true)
                              ValueListenableBuilder(
                                valueListenable: bloc.notifications.registered,
                                builder: (context, session, _) => Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: Text(
                                    session == widget.api.owner
                                        ? 'Alertes du club connectées sur ce téléphone.'
                                        : 'Notifications de guidage autorisées. Connexion aux alertes du club en attente.',
                                  ),
                                ),
                              ),
                            if (enabled && _granted == false)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: OutlinedButton.icon(
                                  onPressed: _requesting
                                      ? null
                                      : () => _check(request: true),
                                  icon: const Icon(Icons.settings_outlined),
                                  label: const Text(
                                    'Autoriser sur cet appareil',
                                  ),
                                ),
                              ),
                          ]),
                          if (enabled) ...[
                            const SettingsHeading('Mes sorties'),
                            SettingsPanel([
                              for (final entry in alertCategories.entries)
                                if (entry.key != 'weather' ||
                                    widget.initial?.weatherAlerts == true)
                                  SwitchListTile(
                                    secondary: compact
                                        ? null
                                        : Icon(
                                            alertIcon(entry.key),
                                            color: _muted.contains(entry.key)
                                                ? c.outline
                                                : alertAccent(c, entry.key),
                                          ),
                                    title: Text(entry.value),
                                    subtitle: entry.key == 'weather'
                                        ? const Text(
                                            'Dans les 3 h avant le départ, si un risque est prévu au départ ou à l’arrivée.',
                                          )
                                        : null,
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
                            const SettingsHeading('Discrétion'),
                            SettingsPanel([
                              toggle(
                                Icons.visibility_off_outlined,
                                'Masquer le contenu',
                                'discreet',
                                hint: 'Cachez les détails des sorties dans les notifications Android.',
                              ),
                              _Preview(discreet: _values['discreet']),
                            ]),
                            const SettingsHeading('Tranquillité'),
                            SettingsPanel([
                              toggle(
                                Icons.bedtime_outlined,
                                'Horaires silencieux',
                                'quiet',
                                hint: 'Aucune alerte de sortie envoyée pendant cette période.',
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
                        const SettingsHeading('Sur cet appareil'),
                        SettingsPanel([
                          for (final (label, icon, key) in [
                            ('Réglages Android', Icons.tune_rounded, null),
                            if (push && widget.initial?.weatherAlerts == true)
                              (
                                'Canal météo',
                                Icons.thunderstorm_outlined,
                                'rides_weather',
                              ),
                            (
                              'Guidage moto',
                              Icons.navigation_outlined,
                              'ride_guidance',
                            ),
                            (
                              'Suivi GPS',
                              Icons.route_rounded,
                              'tracking_channel',
                            ),
                          ])
                            ListTile(
                              onTap: () =>
                                  openNotificationSettings(context, key),
                              leading: compact
                                  ? null
                                  : Icon(icon, color: c.secondary),
                              title: Text(label),
                              trailing: const Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                              ),
                            ),
                        ]),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                          child: Text(
                            'Le guidage et l’enregistrement restent indépendants des alertes de sortie. Réglez la discrétion du guidage dans « Trajet ».',
                            style: TextStyle(
                              color: c.onPrimaryContainer,
                              height: 1.4,
                            ),
                          ),
                        ),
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

/// A local example, never the rider's last notification or a test push.
class _Preview extends StatelessWidget {
  const _Preview({required this.discreet});

  final bool discreet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: c.primary,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            spacing: 6,
            children: [
              NoticeMark(
                icon: discreet
                    ? Icons.lock_outline_rounded
                    : Icons.event_seat_outlined,
                urgent: !discreet,
              ),
              Expanded(
                child: Text(
                  'Aperçu',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: c.secondary,
                  ),
                ),
              ),
            ],
          ),
          Text(
            discreet ? 'HollyBike' : 'Les balcons du Vercors',
            style: theme.textTheme.titleSmall,
          ),
          Text(
            discreet
                ? 'Vous avez une nouvelle notification.'
                : 'Une place s’est libérée. Consultez la sortie pour répondre.',
            style: TextStyle(color: c.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
