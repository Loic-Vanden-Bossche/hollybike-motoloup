import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'cycle_profile.dart';

Future<CycleProfile?> chooseCycle(
  BuildContext context,
  SessionKey session, {
  String? activity,
  CycleProfile? current,
  bool manage = false,
}) async {
  if (activity != null && !cycleLabels.containsKey(activity)) return null;
  final garage = CycleGarage(session);
  final profiles = await garage.load();
  if (!context.mounted) return null;
  return Navigator.of(context).push<CycleProfile>(
    MaterialPageRoute(
      builder: (_) => _Picker(garage, profiles, activity, current, manage),
    ),
  );
}

class _Picker extends StatefulWidget {
  final CycleGarage garage;
  final List<CycleProfile> profiles;
  final String? activity;
  final CycleProfile? current;
  final bool manage;
  const _Picker(
    this.garage,
    this.profiles,
    this.activity,
    this.current,
    this.manage,
  );
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  CycleProfile? _saved;
  final _list = ScrollController();

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _edit([CycleProfile? value]) async {
    final profile = await Navigator.of(context).push<CycleProfile>(
      MaterialPageRoute(
        builder: (_) =>
            _CycleEditor(widget.garage, widget.activity, value, widget.manage),
      ),
    );
    if (profile == null || !mounted) return;
    if (!widget.manage) {
      Navigator.pop(context, profile);
      return;
    }
    setState(() {
      widget.profiles.remove(value);
      widget.profiles.insert(0, profile);
      _saved = profile;
    });
    if (_list.hasClients) _list.jumpTo(0);
  }

  Future<void> _remove(CycleProfile p) async {
    if (await showGlassConfirmationDialog(
              context: context,
              title: 'Retirer ${p.name} ?',
              message: 'Les trajets déjà enregistrés conservent leur monture.',
              confirmLabel: 'Retirer',
              destructiveConfirm: true,
            ) !=
            true ||
        !mounted) {
      return;
    }
    try {
      await widget.garage.remove(p);
      if (mounted) setState(() => widget.profiles.remove(p));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Suppression impossible.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    return EventWorkspace(
      title: widget.manage ? 'Mes vélos' : 'Choisir mon vélo',
      body: ListView(
        controller: _list,
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.activity != null)
            Text('Pratique du parcours · ${cycleLabels[widget.activity]}'),
          Text(
            widget.manage
                ? 'Ces fiches restent sur ce téléphone. Choisissez votre vélo au départ de chaque trajet.'
                : 'Les fiches de ce compte restent sur ce téléphone. La monture choisie est enregistrée avec le trajet.',
          ),
          const SizedBox(height: 14),
          if (current != null)
            OutlinedButton.icon(
              onPressed: () => _edit(current),
              icon: const Icon(Icons.edit_outlined),
              label: Text('Modifier · ${current.name}'),
            ),
          for (final p in widget.profiles)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EventPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      p.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${p.label} · ${cycleNumber(p.kph)} km/h${p.electric ? ' · Électrique' : ''}',
                    ),
                    if (p == _saved)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Fiche enregistrée',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                        ),
                      ),
                    if (widget.activity != null &&
                        widget.activity != p.activity)
                      Text(
                        'Utilisable en ${cycleLabels[widget.activity]} après adaptation.',
                      ),
                    Wrap(
                      spacing: 6,
                      children: [
                        if (widget.manage)
                          OutlinedButton.icon(
                            onPressed: () => _edit(p),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Modifier'),
                          )
                        else ...[
                          FilledButton(
                            onPressed: () =>
                                widget.activity != null &&
                                    widget.activity != p.activity
                                ? _edit(p)
                                : Navigator.pop(context, p),
                            child: Text(
                              widget.activity != null &&
                                      widget.activity != p.activity
                                  ? 'Adapter'
                                  : 'Choisir',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Modifier ${p.name}',
                            onPressed: () => _edit(p),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ],
                        IconButton(
                          tooltip: 'Retirer ${p.name}',
                          onPressed: () => _remove(p),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un vélo'),
          ),
          if (!widget.manage)
            OutlinedButton.icon(
              onPressed: () =>
                  _edit(CycleProfile(activity: widget.activity ?? 'leisure')),
              icon: const Icon(Icons.directions_bike_outlined),
              label: const Text('Vélo de location ou de prêt'),
            ),
        ],
      ),
    );
  }
}

class _CycleEditor extends StatefulWidget {
  final CycleGarage garage;
  final CycleProfile? value;
  final String? activity;
  final bool manage;
  const _CycleEditor(this.garage, this.activity, this.value, this.manage);
  @override
  State<_CycleEditor> createState() => _CycleEditorState();
}

class _CycleEditorState extends State<_CycleEditor> {
  final _form = GlobalKey<FormState>();
  late final cycle =
      widget.value ??
      CycleProfile(activity: widget.activity ?? 'leisure', name: '');
  late String activity = widget.activity ?? cycle.activity,
      name = cycle.name,
      assistance = cycle.assistance,
      technical = cycle.technical;
  late bool electric = cycle.electric,
      save = widget.manage || cycle.name != 'Vélo de location';
  bool _chargeEntered = false;
  bool _dirty = false;
  late int trail = cycle.trailPercent;
  late double kph = activity == cycle.activity
          ? cycle.kph
          : CycleProfile(activity: activity).kph,
      load = cycle.load;
  late int? battery = cycle.batteryWh, charge = cycle.charge;
  bool busy = false;
  String? error;

  Future<void> _submit() async {
    if (busy || !_form.currentState!.validate()) return;
    final result = CycleProfile(
      activity: activity,
      name: name.trim().isEmpty ? 'Vélo de location' : name.trim(),
      kph: kph,
      load: load,
      electric: electric,
      assistance: assistance,
      batteryWh: electric ? battery : null,
      charge: electric ? charge : null,
      at: electric && charge != null
          ? _chargeEntered
                ? DateTime.now().millisecondsSinceEpoch
                : cycle.at
          : null,
      technical: technical,
      trailPercent: trail,
    );
    setState(() => busy = true);
    try {
      if (save) {
        final previous = widget.manage || cycle.activity == activity
            ? widget.value
            : null;
        final matching = (await widget.garage.load()).any(
          (bike) =>
              bike.name == result.name &&
              bike.activity == result.activity &&
              (bike.name != previous?.name ||
                  bike.activity != previous?.activity),
        );
        if (!mounted) return;
        if (matching) {
          setState(() {
            busy = false;
            error = 'Une fiche porte déjà ce nom pour cette pratique. Donnez un autre nom au vélo ou modifiez la fiche existante.';
          });
          return;
        }
        await widget.garage.put(result, previous: previous);
      }
      if (mounted) Navigator.pop(context, result);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = widget.manage ? 'Fiche non enregistrée. Réessayez.' : 'Fiche non enregistrée. Réessayez ou utilisez ce vélo sans garder de fiche.';
        });
      }
    }
  }

  Widget _number(
    String label,
    num? value,
    num min,
    num max,
    ValueChanged<double?> set, {
    required IconData icon,
    bool optional = false,
    bool next = false,
    Key? key,
  }) {
    double? parse(String? s) =>
        double.tryParse((s ?? '').trim().replaceAll(',', '.'));
    return TextFormField(
      key: key ?? ValueKey(label),
      initialValue: value == null ? '' : cycleNumber(value),
      keyboardType: TextInputType.numberWithOptions(decimal: !optional),
      textInputAction: next ? TextInputAction.next : TextInputAction.done,
      decoration: buildGlassInputDecoration(context, labelText: label).copyWith(
        prefixIcon: Icon(
          icon,
          size: 21,
          color: Theme.of(context).colorScheme.secondary,
        ),
      ),
      validator: (s) {
        if (optional && (s ?? '').trim().isEmpty) return null;
        final n = parse(s);
        return (n != null &&
                n.isFinite &&
                n >= min &&
                n <= max &&
                (!optional || n == n.round()))
            ? null
            : 'De $min à $max${optional ? ', nombre entier' : ''}';
      },
      onChanged: (s) => set(parse(s)),
    );
  }

  Widget _choice(
    String label,
    String current,
    Map<String, String> labels,
    ValueChanged<String> set, {
    required IconData icon,
  }) => RideChoiceField<String>(
    key: ValueKey(label),
    label: label,
    icon: icon,
    value: current,
    options: labels,
    onChanged: busy
        ? null
        : (v) => setState(() {
            _dirty = true;
            set(v);
          }),
  );

  @override
  Widget build(BuildContext context) {
    final workspace = _workspace();
    if (!widget.manage) return workspace;
    return UnsavedChanges(
      isDirty: () => _dirty,
      busy: busy,
      onSave: _submit,
      child: workspace,
    );
  }

  Widget _workspace() => EventWorkspace(
    title: 'Mon vélo',
    body: Form(
      key: _form,
      onChanged: () => _dirty = true,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (widget.activity == null)
                _choice('Pratique', activity, cycleLabels, (v) {
                  if (kph == CycleProfile(activity: activity).kph) {
                    kph = CycleProfile(activity: v).kph;
                  }
                  activity = v;
                }, icon: Icons.directions_bike_outlined)
              else
                Text(cycleLabels[activity]!),
              TextFormField(
                initialValue: name,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                maxLength: 60,
                decoration: buildGlassInputDecoration(
                  context,
                  labelText: 'Nom du vélo',
                ).copyWith(hintText: widget.manage ? null : 'Vélo de location'),
                onChanged: (v) => name = v,
                validator: (s) => save && (s ?? '').trim().isEmpty
                    ? 'Donnez un nom au vélo.'
                    : null,
              ),
              _number(
                'Vitesse estimée (km/h)',
                kph,
                3,
                60,
                (n) => kph = n ?? CycleProfile(activity: activity).kph,
                key: ValueKey(activity),
                icon: Icons.speed_rounded,
                next: true,
              ),
              _number(
                'Bagages (kg)',
                load,
                0,
                150,
                (n) => load = n ?? 0,
                icon: Icons.luggage_outlined,
              ),
              if (activity == 'gravel' || activity == 'mtb') ...[
                const EventSectionTitle('Terrain'),
                Text('Pistes souhaitées · $trail %'),
                Slider(
                  min: 0,
                  max: 100,
                  divisions: 20,
                  value: trail.toDouble(),
                  label: '$trail %',
                  onChanged: (v) => setState(() {
                    _dirty = true;
                    trail = v.round();
                  }),
                ),
                _choice(
                  'Difficulté technique',
                  technical,
                  technicalLabels,
                  (v) => technical = v,
                  icon: Icons.landscape_outlined,
                ),
              ],
              RideSwitch(
                contentPadding: EdgeInsets.zero,
                title: const Text('Assistance électrique'),
                value: electric,
                onChanged: (v) => setState(() {
                  _dirty = true;
                  electric = v;
                }),
              ),
              if (electric) ...[
                _choice(
                  'Assistance',
                  assistance,
                  assistLabels,
                  (v) => assistance = v,
                  icon: Icons.electric_bike_outlined,
                ),
                _number(
                  'Capacité (Wh)',
                  battery,
                  1,
                  5000,
                  (n) => battery = n?.isFinite == true ? n?.round() : null,
                  optional: true,
                  icon: Icons.battery_full_outlined,
                  next: true,
                ),
                _number(
                  'Charge actuelle (%)',
                  charge,
                  0,
                  100,
                  (n) {
                    _chargeEntered = true;
                    charge = n?.isFinite == true ? n?.round() : null;
                  },
                  optional: true,
                  icon: Icons.battery_charging_full_rounded,
                ),
                const Text(
                  'Laissez vide si la capacité ou la charge est inconnue. Vérifiez la charge à chaque départ.',
                ),
              ],
              if (!widget.manage)
                RideSwitch(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Garder une fiche dans mon garage'),
                  value: save,
                  onChanged: (v) => setState(() => save = v),
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton(
                onPressed: busy ? null : _submit,
                child: Text(
                  widget.manage
                      ? 'Enregistrer la fiche'
                      : save
                      ? 'Enregistrer et choisir'
                      : 'Utiliser pour ce trajet',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class CycleRangeCard extends StatelessWidget {
  final CycleProfile profile;
  final double distanceKm, climb;
  final VoidCallback? onEdit;
  const CycleRangeCard({
    super.key,
    required this.profile,
    this.distanceKm = 0,
    this.climb = 0,
    this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    if (!profile.electric) return const SizedBox.shrink();
    final range = profile.range(distanceKm: distanceKm, climb: climb);
    return EventPanel(
      child: Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EventSectionTitle('Vélo électrique'),
          if (range == null)
            const Text(
              'Autonomie inconnue. Renseignez la capacité et la charge.',
            )
          else ...[
            Text(
              '${range.low} à ${range.high} km · marge de 15 % incluse',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (profile.at != null)
              Text(
                'Relevé du ${DateFormat('dd/MM à HH:mm').format(DateTime.fromMillisecondsSinceEpoch(profile.at!))} · ${profile.charge} %',
              ),
            Text(
              'Estimation indicative selon l’assistance et les bagages. ${climb > 0 ? 'Montée prise en compte · ${climb.round()} m.' : 'Relief non pris en compte.'}',
            ),
            if (distanceKm > 0)
              Text(
                'Trajet · ${distanceKm.toStringAsFixed(1).replaceFirst('.', ',')} km${distanceKm > range.low ? ' · Prévoir un raccourci ou vérifier une recharge.' : ''}',
              ),
          ],
          if (onEdit != null)
            OutlinedButton(
              onPressed: onEdit,
              child: const Text('Vérifier mon autonomie'),
            ),
        ],
      ),
    );
  }
}
