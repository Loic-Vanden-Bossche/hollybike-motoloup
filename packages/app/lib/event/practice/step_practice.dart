import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/cycling/cycle_picker.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/journey/roadbook/cycle_places.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:hollybike/journey/type/minimal_journey.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../services/event/event_repository.dart';
import '../types/event_details.dart';
import '../types/event_journey_step.dart';
import '../widgets/event_workspace.dart';
import 'sections.dart';

String effortSummary(Map? d) {
  final effort = technicalLabels[d?['effort']] ?? 'Inconnu';
  final technical = technicalLabels[d?['technical']] ?? 'Inconnue';
  return 'Effort · $effort     Technique · $technical';
}

String _length(int? value) =>
    value == null ? 'Inconnue' : MinimalJourney.getDistanceLabel(value);

/// Kept above registration, including for a member who has not joined yet.
class PracticeCard extends StatelessWidget {
  final EventDetails details;
  const PracticeCard(this.details, {super.key});
  @override
  Widget build(BuildContext context) {
    final steps = details.journeySteps;
    if (steps.isEmpty ||
        !details.canEditJourney &&
            steps.every((s) => s.activity == 'moto' && s.difficulty == null)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RideActions(
        children: [
          for (final step in steps)
            RideAction(
              icon: step.activity == 'moto'
                  ? Icons.two_wheeler_rounded
                  : Icons.directions_bike,
              label: [
                activities[step.activity] ?? 'Pratique inconnue',
                if (steps.length > 1) step.name ?? 'Étape ${step.position + 1}',
              ].join(' · '),
              detail: Text(
                step.difficulty == null
                    ? details.canEditJourney
                          ? 'Renseigner la difficulté'
                          : 'Difficulté non renseignée'
                    : effortSummary(step.difficulty),
              ),
              onTap: () => _details(context, step),
            ),
        ],
      ),
    );
  }

  Future<void> _details(BuildContext context, EventJourneyStep step) async {
    final data = step.difficulty;
    final seconds = data?['seconds'] as int?;
    final edit = await showRideSheet<bool>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        children: [
          RideSheetHeader(
            title: 'Comprendre la difficulté',
            subtitle: step.name ?? details.event.name,
          ),
          EventPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Text(
                  activities[step.activity] ?? 'Inconnue',
                  style: Theme.of(sheet).textTheme.titleMedium,
                ),
                Text(effortSummary(data)),
                Text('Plus longue montée · ${_length(data?['climbMeters'])}'),
                Text('Distance sans eau · ${_length(data?['waterGapMeters'])}'),
                Text(
                  'Temps de roulage · ${seconds == null ? 'Inconnu' : '${(seconds / 60).round()} min'}',
                ),
                if (data?['note'] case final String text) Text(text),
                const Text(
                  'Indications de l’organisateur. Les accès et le terrain peuvent évoluer.',
                ),
              ],
            ),
          ),
          if (details.canEditJourney)
            FilledButton(
              onPressed: () => Navigator.pop(sheet, true),
              child: const Text('Pratique et difficulté'),
            ),
        ],
      ),
    );
    if (edit != true || !context.mounted) return;
    final repo = context.read<EventRepository>();
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, s) => s.authSession?.key != session,
          listener: (ctx, _) => Navigator.maybePop(ctx),
          child: _EditPractice(step, (activity, difficulty) {
            if (auth.state.authSession?.key != session) {
              throw StateError('Compte modifié');
            }
            return repo.setPractice(
              details.event.id,
              step.id,
              activity,
              difficulty,
            );
          }),
        ),
      ),
    );
  }
}

class _EditPractice extends StatefulWidget {
  final EventJourneyStep step;
  final Future<void> Function(String, Map<String, dynamic>) save;
  const _EditPractice(this.step, this.save);
  @override
  State<_EditPractice> createState() => _EditPracticeState();
}

class _EditPracticeState extends State<_EditPractice> {
  final form = GlobalKey<FormState>();
  late String activity = widget.step.activity;
  late final data = <String, dynamic>{...?widget.step.difficulty}
    ..removeWhere((_, v) => v == null);
  bool changed = false, busy = false, error = false;

  Future<void> _save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = false;
    });
    try {
      await widget.save(activity, data);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = true;
        });
      }
    }
  }

  Widget _number(String key, String label, {int scale = 1}) => TextFormField(
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    initialValue: data[key] == null
        ? ''
        : (data[key] / scale).round().toString(),
    validator: (value) {
      if (value == null || value.isEmpty) return null;
      final n = int.tryParse(value);
      final max = scale == 1 ? 1000000 : 10080;
      return n == null || n < 0 || n > max ? 'Entre 0 et $max' : null;
    },
    onChanged: (v) {
      changed = true;
      final n = int.tryParse(v);
      if (n == null) {
        data.remove(key);
      } else {
        data[key] = n * scale;
      }
    },
  );
  @override
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: () => changed,
    busy: busy,
    onSave: _save,
    child: EventWorkspace(
      title: 'Pratique et difficulté',
      body: AbsorbPointer(
        absorbing: busy,
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              spacing: 14,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.step.name ?? 'Étape',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                RideChoiceField<String>(
                  label: 'Pratique',
                  icon: Icons.route_outlined,
                  value: activity,
                  options: activities,
                  onChanged: (v) => setState(() {
                    changed = true;
                    activity = v;
                  }),
                ),
                for (final (key, label, icon) in const [
                  ('effort', 'Effort physique', Icons.monitor_heart_outlined),
                  (
                    'technical',
                    'Difficulté technique',
                    Icons.landscape_outlined,
                  ),
                ])
                  RideChoiceField<String?>(
                    label: label,
                    icon: icon,
                    value: data[key],
                    options: const {null: 'Non renseigné', ...technicalLabels},
                    onChanged: (v) => setState(() {
                      changed = true;
                      if (v == null) {
                        data.remove(key);
                      } else {
                        data[key] = v;
                      }
                    }),
                  ),
                _number(
                  'climbMeters',
                  'Longueur de la montée la plus longue (m)',
                ),
                _number('waterGapMeters', 'Distance maximale sans eau (m)'),
                _number('seconds', 'Temps de roulage (min)', scale: 60),
                TextFormField(
                  initialValue: data['note'],
                  maxLength: 300,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Sol, passages techniques, matériel…',
                  ),
                  onChanged: (text) {
                    changed = true;
                    if (text.trim().isEmpty) {
                      data.remove('note');
                    } else {
                      data['note'] = text.trim();
                    }
                  },
                ),
                if (error)
                  const Text(
                    'Enregistrement impossible. Vérifiez la section et la pratique, puis réessayez.',
                  ),
                FilledButton(
                  onPressed: _save,
                  child: Text(busy ? 'Enregistrement…' : 'Enregistrer'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

// A rental selected for this outing must not create a permanent garage entry.
final _selections = <(SessionKey, int, String), CycleProfile>{};

Future<CycleProfile?> selectedCycle(
  SessionKey session,
  String activity,
  int eventId,
) async {
  final selected = _selections[(session, eventId, activity)];
  if (selected != null) return selected;
  if (!cycleLabels.containsKey(activity)) return null;
  final profiles = await CycleGarage(session).load();
  final compatible = profiles.where((p) => p.activity == activity);
  return compatible.length == 1 ? compatible.first : null;
}

Future<CycleProfile?> pickEventCycle(
  BuildContext context,
  SessionKey session,
  String activity,
  int eventId, {
  CycleProfile? current,
}) async {
  final chosen = await chooseCycle(
    context,
    session,
    current: current,
    activity: activity,
  );
  if (!context.mounted ||
      chosen == null ||
      context.read<AuthBloc>().state.authSession?.key != session) {
    return null;
  }
  _selections[(session, eventId, activity)] = chosen;
  if (_selections.length > 24) _selections.remove(_selections.keys.first);
  return chosen;
}

class CycleDeparture extends StatefulWidget {
  final SessionKey session;
  final int eventId;
  final String activity;
  final MinimalJourney? journey;
  const CycleDeparture(
    this.eventId,
    this.session,
    this.activity,
    this.journey, {
    super.key,
  });
  @override
  State<CycleDeparture> createState() => _CycleDepartureState();
}

class _CycleDepartureState extends State<CycleDeparture> {
  late Future<CycleProfile?> profile = selectedCycle(
    widget.session,
    widget.activity,
    widget.eventId,
  );
  bool loading = false;
  Future<void> _choose(CycleProfile? current) async {
    final value = await pickEventCycle(
      context,
      widget.session,
      widget.activity,
      widget.eventId,
      current: current,
    );
    if (!mounted || value == null) return;
    if (mounted) setState(() => profile = Future.value(value));
  }

  Future<void> _places(CycleProfile? current) async {
    if (loading) return;
    setState(() => loading = true);
    try {
      final response = await http
          .get(Uri.parse(widget.journey!.file!))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200 ||
          response.bodyBytes.length > 12 * 1024 * 1024) {
        throw const FormatException();
      }
      final track = jsonDecode(
        await compute(prepareReplay, utf8.decode(response.bodyBytes)),
      );
      if (!mounted ||
          context.read<AuthBloc>().state.authSession?.key != widget.session) {
        return;
      }
      await openCyclePlaces(
        context,
        [
          for (final p in track['points'])
            [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
        ],
        activity: widget.activity,
        kph: current?.kph,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Parcours indisponible. Vérifiez votre connexion ou ouvrez la copie téléchargée.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: profile,
    builder: (context, state) {
      final current = state.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideAction(
            icon: Icons.directions_bike,
            label: current?.name ?? 'Choisir mon vélo',
            detail: Text(
              current?.summary ?? cycleLabels[widget.activity] ?? 'Vélo',
            ),
            onTap: () => _choose(current),
          ),
          if (current != null && current.electric)
            CycleRangeCard(
              profile: current,
              distanceKm: (widget.journey?.totalDistance ?? 0) / 1000,
              climb: (widget.journey?.totalElevationGain ?? 0).toDouble(),
              onEdit: () => _choose(current),
            ),
          if (widget.journey?.file?.isNotEmpty == true)
            RideAction(
              icon: Icons.water_drop_outlined,
              label: loading ? 'Chargement…' : 'Ravitaillement vélo',
              detail: const Text('Eau, ateliers, recharge et abris'),
              onTap: () => _places(current),
            ),
        ],
      );
    },
  );
}
