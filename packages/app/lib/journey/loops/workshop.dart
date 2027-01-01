import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/journey/navigation/departure_access.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/profile/rider/logbook.dart' show Logbook, kilometers;
import 'package:hollybike/profile/rider/rider_atlas.dart';
import 'package:hollybike/profile/rider/rider_service.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../preview/route_preview.dart';
import 'collections.dart';
import 'models.dart';
import 'slots.dart';

class LoopSeed {
  final LoopPlace? start;
  final List<LoopPlace> via;
  final CycleProfile? cycle;
  final bool explore;
  const LoopSeed({
    this.start,
    this.via = const [],
    this.cycle,
    this.explore = false,
  });
}

class LoopWorkshop extends StatefulWidget {
  final LoopSeed seed;
  final OfflineLibrary library;
  final int owner;
  final DateTime? now;
  const LoopWorkshop({
    super.key,
    required this.library,
    required this.owner,
    required this.seed,
    this.now,
  });
  @override
  State<LoopWorkshop> createState() => _LoopWorkshopState();
}

class _LoopWorkshopState extends State<LoopWorkshop> {
  late final _now = widget.now ?? DateTime.now();
  late DateTime _departure = DateTime(
    _now.year,
    _now.month,
    _now.day,
    _now.hour,
    _now.minute,
  );
  late DateTime _deadline = _departure.add(const Duration(hours: 3));
  final _pause = TextEditingController(text: '30'),
      _margin = TextEditingController(text: '15'),
      _climb = TextEditingController(),
      _budget = TextEditingController(),
      _liters = TextEditingController(),
      _price = TextEditingController();
  late final _via = [...widget.seed.via];
  late LoopPlace? _start = widget.seed.start;
  LoopPlace? _end;
  late CycleProfile? _cycle = widget.seed.cycle;
  late int _trail = _cycle?.trailPercent ?? 40;
  String _profile = 'winding';
  bool _tailwind = false,
      _tolls = true,
      _highways = true,
      _busy = false,
      _editing = true;
  late bool _explore = widget.seed.explore;
  int _revision = 0, _selected = 0;
  late final _scroll = ScrollController();
  String? _error, _loading;
  List<String> _warnings = [];
  LoopDraft? _draft;
  List<LoopChoice> _choices = [];
  List<Discovery> _discoveries = [];
  RiderService? _reader;
  final _endKey = GlobalKey();

  int? get _minutes => int.tryParse(_pause.text.trim());
  int? get _reserve => int.tryParse(_margin.text.trim());
  int get _total => _deadline.difference(_departure).inMinutes;
  bool get _active => mounted && !widget.library.closed;

  @override
  void dispose() {
    _reader?.close();
    _scroll.dispose();
    for (final controller in [
      _pause,
      _margin,
      _climb,
      _budget,
      _liters,
      _price,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _time(bool end) async {
    final initial = end ? _deadline : _departure;
    final value = await pickMoment(context, initial);
    if (value == null || !_active) return;
    setState(() {
      _error = null;
      if (end) {
        _deadline = value;
      } else {
        final duration = _deadline.difference(_departure);
        _departure = value;
        _deadline = value.add(duration);
      }
    });
  }

  Future<void> _place(bool end) async {
    final choice = await choosePlace(context, initial: end ? _end : _start);
    if (!_active || choice == null) return;
    setState(() {
      _error = null;
      if (end) {
        _end = choice;
      } else {
        _start = choice;
      }
    });
  }

  Future<void> _collection() async {
    final places = await chooseCollection(context, widget.library);
    if (places == null || !mounted || widget.library.closed || places.isEmpty) {
      return;
    }
    var next = places;
    if (_via.isNotEmpty) {
      final seen = {for (final p in _via) (p.point[0], p.point[1])};
      final merged = [
        ..._via,
        for (final p in places)
          if (seen.add((p.point[0], p.point[1]))) p,
      ];
      final selected = await showRideSheet<List<LoopPlace>>(
        context: context,
        builder: (sheet) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RideSheetHeader(
                title: 'Lieux de la boucle',
                icon: Icons.route_outlined,
                subtitle:
                    '${_count(_via.length)} sur le parcours · ${_count(places.length)} dans la sélection',
              ),
              RideSheetOption(
                title: 'Ajouter à la suite',
                icon: Icons.playlist_add_rounded,
                subtitle: merged.length > 10
                    ? 'La boucle dépasserait la limite de dix lieux.'
                    : merged.length == _via.length
                    ? 'Ces lieux sont déjà sur la boucle.'
                    : '${_count(merged.length)} au total, sans répéter les lieux déjà présents.',
                onTap: merged.length > 10 || merged.length == _via.length
                    ? null
                    : () => Navigator.pop(sheet, merged),
              ),
              RideSheetOption(
                title: 'Remplacer les lieux',
                icon: Icons.swap_horiz_rounded,
                subtitle: 'Utiliser uniquement la nouvelle sélection. Les collections restent intactes.',
                onTap: () => Navigator.pop(sheet, places),
              ),
            ],
          ),
        ),
      );
      if (selected == null || !_active) return;
      next = selected;
    }
    setState(() {
      _error = null;
      _via
        ..clear()
        ..addAll(next);
    });
  }

  String _count(int count) => '$count lieu${count > 1 ? 'x' : ''}';

  void _practice(String activity) {
    setState(() {
      _error = null;
      _cycle = activity == 'moto'
          ? null
          : widget.seed.cycle?.activity == activity
          ? widget.seed.cycle
          : CycleProfile(activity: activity);
      if (_cycle != null) _trail = _cycle!.trailPercent;
    });
  }

  double? _decimal(TextEditingController c, String label) {
    if (c.text.trim().isEmpty) return null;
    final number = double.tryParse(c.text.trim().replaceAll(',', '.'));
    if (number == null || !number.isFinite || number <= 0) {
      throw FormatException('Vérifiez $label.');
    }
    return number;
  }

  LoopDraft _read(LoopPlace start) {
    final cycle = _cycle;
    final ascent = cycle == null || _climb.text.trim().isEmpty
        ? null
        : int.tryParse(_climb.text.trim());
    if (cycle != null &&
        _climb.text.trim().isNotEmpty &&
        (ascent == null || ascent < 0 || ascent > 20000)) {
      throw const FormatException(
        'Indiquez une montée maximale entre 0 et 20 000 m.',
      );
    }
    final budget = cycle == null
        ? _decimal(_budget, 'le budget carburant')
        : null;
    return LoopDraft(
      start: start,
      end: _end,
      via: [..._via],
      departure: _departure,
      deadline: _deadline,
      pause: _minutes ?? -1,
      margin: _reserve ?? -1,
      profile: _profile,
      avoidHighways: _highways,
      avoidTolls: _tolls,
      cycle: cycle,
      maxAscent: ascent,
      trailPercent: _trail,
      tailwind: _tailwind,
      budget: budget,
      liters: budget == null ? null : _decimal(_liters, 'la consommation'),
      price: budget == null ? null : _decimal(_price, 'le prix au litre'),
    );
  }

  Future<List<Discovery>> _compare(
    List<LoopChoice> choices,
    String activity,
  ) async {
    final client = context.read<DioClient?>(),
        lib = widget.library,
        key = lib.session;
    if (client == null || key == null) return [];
    final reader = _reader = RiderService(
      client,
      key,
      widget.owner,
      library: lib,
    );
    try {
      var complete =
          (lib.privateSync?.pending ?? 0) == 0 && lib.recordings.isEmpty;
      Logbook book;
      try {
        book = await reader.load();
      } catch (_) {
        book = await reader.localBook();
        complete = false;
      }
      final ids = [
        for (final entry in book.records)
          if (entry.activity == activity) entry.id,
      ];
      final data = <Json>[];
      for (int i = 0; i < math.min(128, ids.length); i += 16) {
        if (!_active) return [];
        try {
          data.addAll(
            await reader.outlines(ids.sublist(i, math.min(i + 16, ids.length))),
          );
        } catch (_) {
          complete = false;
          break;
        }
      }
      if (data.isEmpty || !_active) return [];
      final atlas = await RiderAtlas.build(data, ids.length);
      return await compute(compareRecorded, (
        plans: choices.map((c) => c.plan.path).toList(),
        traces: atlas.lines.toList(),
        complete: complete && atlas.uncharted == 0 && ids.length <= 128,
      ));
    } catch (_) {
      return [];
    } finally {
      reader.close();
      _reader = null;
    }
  }

  void _jump({bool error = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (error && _endKey.currentContext != null) {
        Scrollable.ensureVisible(_endKey.currentContext!, alignment: .3);
      } else {
        _scroll.jumpTo(0);
      }
    });
  }

  Future<void> _search() async {
    if (!_active || _busy) return;
    FocusScope.of(context).unfocus();
    final revision = ++_revision;
    setState(() {
      _busy = true;
      _loading = 'Vérification du départ';
      _error = null;
    });
    try {
      var draft = _read(_start ?? const LoopPlace('Ma position', [0, 0]));
      if (draft.error != null) throw FormatException(draft.error!);
      if (_start == null) {
        if (!await ensureRideAccess(context) || !_active) return;
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        );
        if (!_active) return;
        draft = _read(LoopPlace('Ma position', [p.longitude, p.latitude]));
      }
      setState(() => _loading = 'Recherche de boucles compatibles');
      final result = await widget.library.api('/roadbooks/loops', draft.body());
      if (!_active || revision != _revision) return;
      final warnings = List<String>.from(result['issues'] ?? const []);
      final choices = <LoopChoice>[];
      for (final value in result['choices'] as List) {
        try {
          choices.add(LoopChoice.read(value, draft));
        } on FormatException catch (e) {
          warnings.add(e.message);
        }
      }
      if (choices.isEmpty) {
        throw FormatException(
          warnings.isEmpty
              ? 'Aucune boucle possible. Essayez un autre secteur ou une autre heure.'
              : warnings.join('\n'),
        );
      }
      setState(() => _loading = 'Comparaison avec mon carnet');
      final discoveries = await _compare(choices, draft.activity);
      if (!_active || revision != _revision) return;
      _selected = choices.indexWhere((c) => c.compatible);
      if (_selected < 0) _selected = 0;
      if (_explore && discoveries.length == choices.length) {
        for (final (i, d) in discoveries.indexed) {
          if (choices[i].compatible &&
              d.percent != null &&
              (d.unknown ?? 0) > (discoveries[_selected].unknown ?? 0)) {
            _selected = i;
          }
        }
      }
      _choices = choices;
      _warnings = warnings;
      _discoveries = discoveries;
      _draft = draft;
      _editing = false;
      _jump();
    } catch (e) {
      if (_active) {
        _error = loopIssue(e);
        _jump(error: true);
      }
    } finally {
      if (_active) {
        setState(() {
          _busy = false;
          _loading = null;
        });
      }
    }
  }

  Widget _number(
    TextEditingController controller,
    String title, {
    String? unit,
    bool decimal = false,
  }) => TextField(
    controller: controller,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    onChanged: (_) => setState(() => _error = null),
    decoration: InputDecoration(labelText: title, suffixText: unit),
  );
  Widget _point(bool end) {
    final choice = end ? _end : _start;
    return RideAction(
      icon: end ? Icons.sports_score_outlined : Icons.trip_origin_rounded,
      label: end ? 'Arrivée' : 'Départ',
      detail: Text(
        choice == null
            ? (end ? 'Retour au départ' : 'Ma position')
            : '${choice.name}\n${choice.label}',
      ),
      onTap: () => _place(end),
      trailing: choice == null
          ? const Icon(Icons.chevron_right_rounded)
          : IconButton(
              tooltip: end ? 'Revenir au départ' : 'Utiliser le GPS',
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() {
                _error = null;
                if (end) {
                  _end = null;
                } else {
                  _start = null;
                }
              }),
            ),
    );
  }

  Widget _timing(ThemeData t) {
    final margin = _reserve ?? -1, pause = _minutes ?? -1;
    final available = _total - margin - pause;
    final invalidDuration =
        margin < 0 || pause < 0 || margin > 720 || pause > 720;
    final invalid = invalidDuration || available <= 0 || _total > 2880;
    final compact =
        MediaQuery.sizeOf(context).width - 64 <
        MediaQuery.textScalerOf(context).scale(270);
    Widget moment(String label, DateTime value, bool end) => InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _time(end),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.textTheme.bodyMedium),
            Text(
              DateFormat('HH:mm').format(value),
              style: t.textTheme.headlineMedium?.copyWith(
                color: end ? t.colorScheme.secondary : null,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(DateFormat('EEE d MMM', 'fr_FR').format(value)),
          ],
        ),
      ),
    );
    return EventPanel(
      highlighted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (compact) ...[
            moment('Départ', _departure, false),
            moment('Rentrer avant', _deadline, true),
            _number(_pause, 'Pauses', unit: 'min'),
            _number(_margin, 'Marge', unit: 'min'),
          ] else ...[
            Row(
              children: [
                Expanded(child: moment('Départ', _departure, false)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.arrow_forward_rounded),
                ),
                Expanded(child: moment('Rentrer avant', _deadline, true)),
              ],
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(child: _number(_pause, 'Pauses', unit: 'min')),
                Expanded(child: _number(_margin, 'Marge', unit: 'min')),
              ],
            ),
          ],
          if (invalid)
            Text(
              _total <= 0
                  ? 'Choisissez un retour après le départ, le lendemain si besoin.'
                  : _total > 2880
                  ? 'Le retour est limité à 48 h.'
                  : invalidDuration
                  ? 'Les pauses et la marge doivent rester entre 0 et 720 min.'
                  : 'Les pauses et la marge ne laissent aucun temps de route.',
              style: TextStyle(color: t.colorScheme.error),
            )
          else ...[
            Text(
              '${durationLabel(_total)} disponibles − ${durationLabel(pause)} de pause − ${durationLabel(margin)} de marge',
            ),
            Text(
              '= ${durationLabel(available)} de route',
              style: t.textTheme.titleLarge?.copyWith(
                color: t.colorScheme.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _form(ThemeData t) {
    final cycle = _cycle;
    return AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _timing(t),
          Text('Mon parcours', style: t.textTheme.titleLarge),
          RideActions(
            children: [
              _point(false),
              _point(true),
              RideAction(
                icon: Icons.bookmarks_outlined,
                label: 'Collections',
                onTap: _collection,
                detail: Text(
                  _via.isEmpty
                      ? 'Relier des lieux choisis'
                      : '${_count(_via.length)} à relier dans cet ordre',
                ),
              ),
              for (final (i, p) in _via.indexed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${i + 1}. ${p.name}',
                          style: t.textTheme.titleSmall,
                        ),
                      ),
                      if (_via.length > 1)
                        IconButton(
                          tooltip: 'Monter dans la boucle',
                          icon: const Icon(Icons.arrow_upward_rounded),
                          onPressed: i == 0
                              ? null
                              : () => setState(() {
                                  _via.insert(i - 1, _via.removeAt(i));
                                  _error = null;
                                }),
                        ),
                      IconButton(
                        tooltip: 'Retirer de la boucle',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _via.removeAt(i);
                          _error = null;
                        }),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          Text('Préférences de parcours', style: t.textTheme.titleLarge),
          RideChoiceField(
            label: 'Pratique',
            icon: cycle == null
                ? Icons.two_wheeler_rounded
                : Icons.pedal_bike_rounded,
            value: cycle?.activity ?? 'moto',
            options: const {'moto': 'Moto', ...cycleLabels},
            onChanged: _practice,
          ),
          if (cycle != null) ...[
            Text(
              '${cycle.label} · ${NumberFormat("0.#", "fr_FR").format(cycle.kph)} km/h',
            ),
            _number(_climb, 'Montée maximale', unit: 'm'),
            Text('Part de pistes souhaitée · $_trail %'),
            Slider(
              value: _trail.toDouble(),
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: (v) => setState(() => _trail = v.round()),
            ),
            RideActions(
              children: [
                RideSwitch(
                  title: const Text('Vent de dos au retour'),
                  subtitle: const Text(
                    'Préférence selon les prévisions Open-Meteo. Des points arrondis sont transmis pour estimer le vent.',
                  ),
                  value: _tailwind,
                  onChanged: (v) => setState(() => _tailwind = v),
                ),
              ],
            ),
          ] else ...[
            Wrap(
              spacing: 6,
              children: [
                for (final p in const {
                  'fast': 'Rapide',
                  'winding': 'Sinueux',
                  'scenic': 'Panorama',
                }.entries)
                  ChoiceChip(
                    label: Text(p.value),
                    selected: p.key == _profile,
                    onSelected: (_) => setState(() => _profile = p.key),
                  ),
              ],
            ),
            _number(
              _budget,
              'Budget carburant maximal',
              unit: '€',
              decimal: true,
            ),
            if (_budget.text.trim().isNotEmpty) ...[
              _number(_liters, 'Consommation', unit: 'L/100 km', decimal: true),
              _number(_price, 'Prix du carburant', unit: '€/L', decimal: true),
            ],
            Wrap(
              spacing: 6,
              children: [
                FilterChip(
                  label: const Text('Sans péage'),
                  selected: _tolls,
                  onSelected: (v) => setState(() => _tolls = v),
                ),
                FilterChip(
                  label: const Text('Sans autoroute'),
                  selected: _highways,
                  onSelected: (v) => setState(() => _highways = v),
                ),
              ],
            ),
          ],
          RideActions(
            children: [
              RideSwitch(
                title: const Text('Explorer de nouvelles routes'),
                subtitle: const Text(
                  'Favoriser les kilomètres absents de mon carnet pour cette pratique.',
                ),
                value: _explore,
                onChanged: (v) => setState(() => _explore = v),
              ),
            ],
          ),
          Text(
            cycle != null
                ? 'La limite de montée est impérative. Le vent et la part de pistes sont des préférences.'
                : 'Les exclusions et le budget renseigné sont impératifs. Le style de route est une préférence.',
          ),
          const Text(
            'Le serveur reçoit les points du trajet pour le calcul. La comparaison avec le carnet reste sur ce téléphone.',
          ),
          if (_busy) ...[const LinearProgressIndicator(), Text(_loading!)],
          if (_error != null)
            Text(_error!, style: TextStyle(color: t.colorScheme.error)),
          FilledButton.icon(
            key: _endKey,
            onPressed: _search,
            icon: const Icon(Icons.loop_rounded),
            label: const Text('Chercher une boucle'),
          ),
          if (_draft != null)
            TextButton(
              onPressed: () {
                setState(() => _editing = false);
                _jump();
              },
              child: const Text('Revoir la comparaison précédente'),
            ),
        ],
      ),
    );
  }

  Widget _choice(ThemeData t, int i, LoopChoice choice) {
    final c = t.colorScheme;
    final data = choice.result, plan = choice.plan;
    final known = plan.analysis?['surfacePercent'] as int?;
    final area = _discoveries.elementAtOrNull(i);
    final track = area?.unknown;
    final spare = marginLabel(choice.spare, choice.margin);
    final wind = data['wind'] as num?;
    final focused = i == _selected;
    final other = _choices[_selected];
    final minutes = ((plan.seconds - other.plan.seconds) / 60).round();
    final elevation = other.result['ascent'] is num && data['ascent'] is num
        ? (data['ascent'] - other.result['ascent']) as num
        : null;
    return Semantics(
      selected: focused,
      button: true,
      child: Material(
        color: focused ? c.secondaryContainer : c.primaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: focused ? c.secondary : c.outlineVariant,
            width: focused ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _selected = i),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${choice.name} · ${timeLabel(choice.arrival, reference: choice.departure)} · ${kilometers(plan.meters)}',
                        style: t.textTheme.titleMedium,
                      ),
                    ),
                    Icon(
                      focused
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: focused ? c.secondary : c.outline,
                    ),
                  ],
                ),
                Text(
                  '${durationLabel((plan.seconds / 60).ceil())} de route · $spare',
                  style: TextStyle(
                    color: choice.compatible ? c.secondary : c.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!focused &&
                    (minutes != 0 || elevation != null && elevation != 0))
                  Text(
                    [
                      if (elevation != null && elevation != 0)
                        '${elevation > 0 ? "+" : ""}$elevation m de montée',
                      if (minutes != 0) '${minutes > 0 ? "+" : ""}$minutes min',
                      'par rapport à ${other.name}',
                    ].join(' · '),
                  ),
                if (plan.cycle != null) ...[
                  Text(
                    [
                      if (data['ascent'] != null)
                        'D+ ${data['ascent']} m'
                      else
                        'Dénivelé inconnu',
                      if (data['trailPercent'] != null)
                        '${data['trailPercent']} % de pistes sur les voies classées',
                      if (data['knownPercent'] != null)
                        'Types de voie connus à ${data['knownPercent']} %',
                      if (wind != null)
                        'Vent ${wind < 0 ? "de face" : "de dos"} · ${wind.abs().round()} km/h'
                      else if (_draft!.tailwind)
                        'Vent non couvert',
                    ].join(' · '),
                  ),
                  Text(
                    known == null
                        ? 'Revêtement inconnu'
                        : 'Revêtement documenté à $known %${known == 100 ? "" : " · ${kilometers(plan.analysis!['surfaceUnknown'])} inconnus"}',
                  ),
                ],
                if (data['cost'] is num)
                  Text(
                    'Carburant estimé · ${NumberFormat.currency(locale: 'fr_FR', symbol: '€').format(data['cost'])}',
                  ),
                if (track != null)
                  Text(
                    '${kilometers(track)} absents de mon carnet${area?.percent == null ? " · relevés partiels" : " · ${area!.percent} %"}',
                  ),
                if (data['detail'] is String &&
                    (data['detail'] as String).trim().isNotEmpty)
                  Text(data['detail']),
                for (final issue in data['issues'] ?? const [])
                  Text(issue, style: TextStyle(color: c.error)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editConstraints() {
    setState(() => _editing = true);
    _jump();
  }

  Widget _compareView(ThemeData theme) {
    final draft = _draft!, choice = _choices[_selected];
    final area = _discoveries.elementAtOrNull(_selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Retour ${timeLabel(draft.deadline.millisecondsSinceEpoch, reference: draft.departure.millisecondsSinceEpoch)}',
              style: theme.textTheme.titleLarge,
            ),
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Modifier'),
              onPressed: _editConstraints,
            ),
          ],
        ),
        Text(
          [
            draft.cycle?.label ?? 'Moto',
            '${draft.pause} min de pause',
            '${draft.margin} min de marge',
            if (draft.maxAscent != null) 'Montée max. ${draft.maxAscent} m',
          ].join(' · '),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 198,
            child: RoutePreview(
              lines: [choice.plan.path],
              plan: [
                for (final option in _choices)
                  if (option != choice) option.plan.path,
              ],
              dashed: true,
              history: area?.lines ?? const [],
              markers: [for (final stop in draft.via) stop.point],
            ),
          ),
        ),
        Text(
          [
            'Trait continu · ${choice.name}',
            if (_choices.length > 1) 'Pointillés · autres tracés',
            if (area != null && area.lines.isNotEmpty)
              'Traits fins · mon carnet',
          ].join('   '),
          style: theme.textTheme.bodySmall,
        ),
        if (draft.via.isNotEmpty)
          for (final (i, place) in draft.via.indexed)
            Text('${i + 1} · ${place.name}'),
        for (final (i, c) in _choices.indexed) _choice(theme, i, c),
        for (final warning in _warnings)
          Text(warning, style: TextStyle(color: theme.colorScheme.tertiary)),
        if (area == null || area.unknown == null)
          const Text(
            'Carnet vide ou tracés indisponibles pour cette pratique. Aucune part de nouvelles routes ne peut être calculée.',
          )
        else
          const Text(
            'Comparaison locale à 40 m près avec les tracés disponibles de cette pratique. Une route absente peut avoir été parcourue sans enregistrement.',
          ),
        OutlinedButton.icon(
          onPressed: () => openSlots(context, widget.library, [
            for (final option in [
              choice,
              ..._choices.where((option) => option != choice),
            ].take(3))
              SlotRoute(
                'Boucle ${option.name}',
                option.plan.path,
                option.plan.seconds,
                draft.pause,
              ),
          ], draft.departure),
          icon: const Icon(Icons.schedule_rounded),
          label: const Text('Comparer les créneaux'),
        ),
        FilledButton.icon(
          onPressed: choice.compatible
              ? () => Navigator.pop(context, choice.plan)
              : null,
          icon: const Icon(Icons.check_rounded),
          label: Text('Choisir la boucle ${choice.name}'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope<Object?>(
      canPop: _editing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_editing) _editConstraints();
      },
      child: EventWorkspace(
        title: _editing ? 'Rentrer avant' : 'Comparer les boucles',
        body: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [_editing ? _form(theme) : _compareView(theme)],
        ),
      ),
    );
  }
}
