import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'ride_settings.dart';
import 'settings_ui.dart';

const _modes = {
  'auto': 'Automatique',
  'live': 'Live Updates',
  'cockpit': 'Cockpit personnalisé',
  'minimal': 'Minimaliste',
};

const _metrics = {
  'distance': ('Distance', '22,4 km'),
  'duration': ('Durée', '30:00'),
  'speed': ('Vitesse GPS', '63 km/h'),
  'average': ('Moyenne', '45 km/h'),
  'altitude': ('Altitude', '642 m'),
  'ascent': ('Dénivelé positif', '318 m'),
};

class RideSettingsScreen extends StatefulWidget {
  const RideSettingsScreen({super.key});

  @override
  State<RideSettingsScreen> createState() => _RideSettingsScreenState();
}

class _RideSettingsScreenState extends State<RideSettingsScreen>
    with WidgetsBindingObserver {
  RideSettings? _settings;
  bool _failed = false;
  bool _saving = false;
  int _request = 0;
  final _preview = GlobalKey<_RidePreviewState>();

  void _reviewMetrics() {
    final preview = _preview.currentState;
    if (preview == null) return;
    preview.showMetrics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !preview.mounted) return;
      Scrollable.ensureVisible(
        preview.context,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_saving) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final result = await RideSettings.read();
      if (mounted && request == _request) {
        setState(() {
          _settings = result;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  Future<void> _change(String key, Object value) async {
    if (_saving) return;
    _request++;
    setState(() => _saving = true);
    try {
      final result = await RideSettings.save(key, value);
      if (mounted) setState(() => _settings = result);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’enregistrer ce réglage.')),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _promotion() async {
    if (!await RideSettings.openPromotion() && mounted) {
      await openNotificationSettings(context);
    }
  }

  Widget _choice(
    String key,
    String title,
    Map<String, String> options, {
    Map<String, String> hints = const {},
  }) {
    final current = _settings!.choice(key);
    final icon = switch (key) {
      'mode' => Icons.dashboard_outlined,
      'trackingChip' => Icons.speed_rounded,
      _ => Icons.navigation_outlined,
    };
    return RideAction(
      label: title,
      icon: icon,
      detail: Text(options[current]!),
      trailing: Icon(
        Icons.expand_more_rounded,
        color: Theme.of(context).colorScheme.secondary,
      ),
      onTap: () async {
        final next = await showRideSheet<String>(
          context: context,
          builder: (sheet) => SingleChildScrollView(
            child: Column(
              children: [
                RideSheetHeader(title: title, icon: icon),
                for (final entry in options.entries)
                  RideSheetOption(
                    title: entry.value,
                    selected: current == entry.key,
                    subtitle: hints[entry.key],
                    onTap: entry.key == 'live' && !_settings!.supportsLive
                        ? null
                        : () => Navigator.pop(sheet, entry.key),
                  ),
              ],
            ),
          ),
        );
        if (mounted &&
            next != null &&
            next != current &&
            (next != 'live' || _settings!.supportsLive)) {
          await _change(key, next);
        }
      },
    );
  }

  Widget _toggle(String key, String title, [String? detail]) => RideSwitch(
    title: Text(title),
    subtitle: detail == null ? null : Text(detail),
    value: _settings!.enabled(key),
    onChanged: (value) => _change(key, value),
  );

  Widget _metric(String key, List<String> selected) {
    final index = selected.indexOf(key);
    final checked = index >= 0;
    final label = _metrics[key]!.$1;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Row(
      key: ValueKey(key),
      children: [
        Expanded(
          child: CheckboxListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: checked ? c.onPrimary : c.onPrimaryContainer,
              ),
            ),
            subtitle: index == 0
                ? Text(
                    'Principale',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: c.secondary,
                    ),
                  )
                : null,
            value: checked,
            onChanged: (checked ? selected.length == 1 : selected.length == 3)
                ? null
                : (on) => _change(
                    'metrics',
                    on == true
                        ? [...selected, key]
                        : (selected.toList()..remove(key)),
                  ),
          ),
        ),
        if (index > 0)
          IconButton(
            tooltip: 'Monter · $label',
            icon: Icon(Icons.arrow_upward_rounded, color: c.secondary),
            onPressed: () => _change(
              'metrics',
              [...selected]
                ..removeAt(index)
                ..insert(index - 1, key),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: EventWorkspace(
      title: 'Suivi en direct',
      body: _failed
          ? Center(
              child: SingleChildScrollView(
                child: EmptyStatePlaceholder(
                  icon: Icons.settings_outlined,
                  title: 'Réglages indisponibles',
                  subtitle:
                      'Impossible de lire les préférences de ce téléphone.',
                  actionLabel: 'Réessayer',
                  actionIcon: Icons.refresh_rounded,
                  onAction: _load,
                ),
              ),
            )
          : _settings == null
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(absorbing: _saving, child: _body(_settings!)),
    ),
  );

  Widget _body(RideSettings settings) {
    final colors = Theme.of(context).colorScheme;
    final selected = settings.metrics;
    final warnings = settings.warnings;
    final promoting = settings.usesLive && settings.supportsLive;
    final body = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.onPrimaryContainer, fontSize: 13, height: 1.4);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Réglages appliqués immédiatement sur ce téléphone.',
              style: body,
            ),
          ),

          if (warnings.isNotEmpty) ...[
            RideActions(
              children: [
                for (final (label, channel) in warnings)
                  RideAction(
                    icon: Icons.notifications_off_outlined,
                    label: label,
                    detail: const Text('Réglages Android'),
                    trailing: Icon(
                      Icons.open_in_new_rounded,
                      color: colors.secondary,
                    ),
                    onTap: () => openNotificationSettings(context, channel),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          EventPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _choice(
                  'mode',
                  'Présentation',
                  _modes,
                  hints: {
                    'auto': 'Live Updates si possible, puis cockpit ou affichage simple.',
                    'live': settings.supportsLive
                        ? 'Modèles Android · ${settings.liveStatus}'
                        : settings.liveStatus,
                    'cockpit': 'Tableau de bord dépliable, sans mise en avant.',
                    'minimal': 'Seulement les informations essentielles.',
                  },
                ),
                _RidePreview(settings, key: _preview),
              ],
            ),
          ),
          if (settings.usesLive) ...[
            const SettingsHeading('Live Updates'),
            RideActions(
              children: [
                if (promoting)
                  _toggle(
                    'promote',
                    'Demander la mise en avant',
                    'Android décide quand afficher la puce dans la barre d’état.',
                  ),
                if (promoting)
                  RideAction(
                    icon: Icons.notifications_active_outlined,
                    label: settings.liveStatus,
                    detail: const Text('Réglages Android'),
                    trailing: Icon(
                      Icons.open_in_new_rounded,
                      color: colors.secondary,
                    ),
                    onTap: _promotion,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(settings.liveStatus, style: body),
                  ),
                if (settings.chip('tracking') && selected.contains('duration'))
                  _choice('trackingChip', 'Puce du suivi GPS', const {
                    'distance': 'Distance parcourue',
                    'duration': 'Durée de sortie',
                  })
                else if (settings.chip('tracking'))
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          'Puce du suivi GPS',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          'Distance parcourue · Ajoutez la durée aux métriques pour la choisir ici.',
                          style: body,
                        ),
                      ],
                    ),
                  ),
                if (settings.chip('guidance'))
                  _choice('navigationChip', 'Puce du guidage', const {
                    'turn': 'Distance avant le virage',
                    'eta': 'Heure d’arrivée',
                  }),
              ],
            ),
            if (settings.chip('tracking') || settings.chip('guidance'))
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  'Sur écran verrouillé, la puce se limite au GPS et à la distance avant le virage.',
                ),
              ),
          ],
          if (settings.mode != 'minimal') ...[
            SettingsHeading(
              'Métriques du suivi GPS',
              trailing: Semantics(
                liveRegion: true,
                label: selected.length == 1
                    ? '1 mesure sur 3'
                    : '${selected.length} mesures sur 3',
                excludeSemantics: true,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: colors.secondaryContainer,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    '${selected.length} / 3',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: colors.onSecondaryContainer),
                  ),
                ),
              ),
            ),
            RideActions(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Text(switch (selected.length) {
                    3 => 'Décochez une mesure pour en choisir une autre. Utilisez les flèches pour changer l’ordre.',
                    1 => 'Gardez au moins une mesure. Vous pouvez encore en ajouter deux.',
                    _ => 'Choisissez jusqu’à trois mesures. Utilisez les flèches pour changer l’ordre.',
                  }, style: body),
                ),
                for (final key in {...selected, ..._metrics.keys})
                  _metric(key, selected),
                TextButton.icon(
                  onPressed: _reviewMetrics,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text(
                    'Revoir l’aperçu GPS',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
          if (settings.usesCockpit) ...[
            const SettingsHeading('Cockpit déplié'),
            RideActions(
              children: [
                _toggle(
                  'trace',
                  'Mini-tracé GPS',
                  'Le guidage discret masque le parcours.',
                ),
                _toggle('elevation', 'Profil altimétrique'),
                _toggle('gps', 'État du GPS'),
                _toggle('sync', 'Synchronisation'),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                settings.mode == 'auto'
                    ? 'Si la mise en avant est indisponible, le cockpit affiche les données disponibles selon la place.'
                    : 'L’affichage dépend de la place et des données disponibles.',
                style: TextStyle(color: colors.onPrimaryContainer),
              ),
            ),
          ],
          const SettingsHeading('Sur cet appareil'),
          RideActions(
            children: [
              _toggle(
                'lockDetails',
                'Indications sur écran verrouillé',
                settings.enabled('lockDetails')
                    ? 'Seuls la manœuvre, sa distance et l’état du GPS restent visibles selon les réglages Android.'
                    : 'Aucun détail public. La puce reste sans texte.',
              ),
              RideAction(
                icon: Icons.tune_rounded,
                label: 'Réglages Android du guidage',
                detail: const Text(
                  'Vérifier le canal Guidage moto et son affichage sur l’écran verrouillé.',
                ),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => openNotificationSettings(context, 'ride_guidance'),
              ),
              _toggle(
                'summary',
                'Bilan de fin de sortie',
                'Notification à la sauvegarde. Les rappels du club se règlent dans « Bilans et souvenirs ».',
              ),
              if (settings.enabled('guiding'))
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      Text(
                        'Voix et intercom',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text('Test indisponible pendant le guidage', style: body),
                    ],
                  ),
                )
              else
                RideAction(
                  label: 'Voix et intercom',
                  icon: Icons.headset_mic_outlined,
                  detail: const Text(
                    'Tester la voix et vérifier le guidage écran éteint',
                  ),
                  onTap: () => showDepartureAudio(context),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Text(
              'Android peut maintenir un indicateur pendant l’enregistrement en arrière-plan.',
              style: body,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sample values only. No locations, permissions or notification posts.
class _RidePreview extends StatefulWidget {
  const _RidePreview(this.settings, {super.key});
  final RideSettings settings;

  @override
  State<_RidePreview> createState() => _RidePreviewState();
}

class _RidePreviewState extends State<_RidePreview> {
  bool _guidance = false, _locked = false;

  void showMetrics() => setState(() {
    _guidance = false;
    _locked = false;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final settings = widget.settings;
    final key = _guidance ? 'guidance' : 'tracking';
    final cockpit = settings.cockpit(key);
    final minimal = settings.mode == 'minimal';
    final large = MediaQuery.textScalerOf(context).scale(14) > 18.2;
    final label = minimal
        ? 'Minimaliste'
        : cockpit
        ? 'Cockpit'
        : 'Modèle Android';
    final details = [
      if (cockpit && !_guidance && settings.enabled('gps')) 'GPS actif',
      if (cockpit && !_guidance && settings.enabled('sync'))
        'Partage en direct',
    ];
    final chip = _guidance
        ? settings.choice('navigationChip') == 'eta'
              ? const TimeOfDay(hour: 14, minute: 35).format(context)
              : '350 m'
        : settings.choice('trackingChip') == 'duration' &&
              settings.metrics.contains('duration')
        ? '30:00'
        : '22 km';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.secondaryContainer, c.primary],
        ),
        border: Border.all(color: c.secondary.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _locked ? 'Écran verrouillé' : 'Aperçu · $label',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: c.secondary,
                  ),
                ),
              ),
              IconButton(
                tooltip: _locked
                    ? 'Voir l’aperçu complet'
                    : 'Voir sur écran verrouillé',
                isSelected: _locked,
                onPressed: () => setState(() => _locked = !_locked),
                icon: const Icon(Icons.lock_open_rounded),
                selectedIcon: const Icon(Icons.lock_rounded),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (name, guide) in [
                ('Suivi GPS', false),
                ('Guidage', true),
              ])
                ChoiceChip(
                  label: Text(name),
                  selected: guide == _guidance,
                  onSelected: (_) => setState(() => _guidance = guide),
                ),
            ],
          ),
          if (_locked) ...[
            Text(
              settings.enabled('lockDetails')
                  ? _guidance
                        ? '350 m · À droite'
                        : 'GPS actif'
                  : _guidance
                  ? 'Guidage moto'
                  : 'Suivi GPS',
              style: theme.textTheme.titleMedium?.copyWith(color: c.onPrimary),
            ),
            if (_guidance && settings.enabled('lockDetails'))
              const Text('GPS actif'),
            const Text('Déverrouillez pour voir les détails.'),
          ] else if (_guidance) ...[
            Row(
              children: [
                Icon(Icons.turn_right_rounded, color: c.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '350 m · À droite',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: c.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
            if (!minimal) ...[
              const Text('Encore 12,5 km · 18 min'),
              const LinearProgressIndicator(value: .64),
            ],
          ] else if (minimal)
            const Text('Enregistrement GPS · 22,4 km · 30:00')
          else if (!cockpit && !settings.enabled('metricStyle'))
            Text(settings.metrics.map((m) => _metrics[m]!.$2).join(' · '))
          else
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  for (final metric in settings.metrics.take(
                    large && cockpit ? 2 : 3,
                  ))
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _metrics[metric]!.$2,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: metric == settings.metrics.first
                                ? c.secondary
                                : c.onPrimary,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          _metrics[metric]!.$1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (!_locked && details.isNotEmpty) Text(details.join(' · ')),
          if (!_locked && settings.chip(key)) Text('Puce possible · $chip'),
          if (!_locked &&
              cockpit &&
              !large &&
              (settings.enabled('trace') || settings.enabled('elevation')))
            Row(
              spacing: 12,
              children: [
                if (settings.enabled('trace'))
                  Expanded(
                    child: _ChartExample(
                      label: _guidance ? 'Parcours' : 'Tracé',
                      profile: false,
                    ),
                  ),
                if (!_guidance && settings.enabled('elevation'))
                  const Expanded(
                    child: _ChartExample(label: 'Altitude', profile: true),
                  ),
              ],
            ),
          Text(
            large &&
                    cockpit &&
                    !_locked &&
                    (settings.metrics.length > 2 ||
                        settings.enabled('trace') ||
                        settings.enabled('elevation'))
                ? 'Données fictives · Avec le texte agrandi, le cockpit affiche au plus deux mesures et masque les graphiques.'
                : 'Données fictives · Android adapte l’affichage.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartExample extends StatelessWidget {
  const _ChartExample({required this.label, required this.profile});
  final String label;
  final bool profile;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 40,
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            profile,
            Theme.of(context).colorScheme.secondary,
          ),
        ),
      ),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter(this.profile, this.color);
  final bool profile;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    if (profile) {
      final line = Path()
        ..moveTo(2, 33)
        ..lineTo(.24 * w, 20)
        ..lineTo(.32 * w, 23)
        ..lineTo(.55 * w, 4)
        ..lineTo(.73 * w, 18)
        ..lineTo(.85 * w, 14)
        ..lineTo(w - 2, 25);
      canvas.drawPath(line, pen);
      line
        ..lineTo(w - 2, 36)
        ..lineTo(2, 36)
        ..close();
      canvas.drawPath(
        line,
        pen
          ..style = PaintingStyle.fill
          ..color = color.withValues(alpha: .17),
      );
    } else {
      final line = Path()
        ..moveTo(.18 * w, 32)
        ..cubicTo(0, 8, .50 * w, 10, .53 * w, 6)
        ..cubicTo(.70 * w, 0, .60 * w, 18, .80 * w, 22)
        ..quadraticBezierTo(w, 32, .48 * w, 30);
      canvas.drawPath(line, pen);
      pen.style = PaintingStyle.fill;
      canvas.drawCircle(Offset(.18 * w, 32), 3, pen);
      canvas.drawCircle(Offset(.48 * w, 30), 4, pen);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) =>
      oldDelegate.profile != profile || oldDelegate.color != color;
}
