import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'cycle_profile.dart';

Future<CycleProfile?> chooseCycle(
  BuildContext context,
  SessionKey session, {
  String? activity,
  CycleProfile? current,
}) async {
  if (activity != null && !cycleLabels.containsKey(activity)) return null;
  final garage = CycleGarage(session);
  final profiles = await garage.load();
  if (!context.mounted) return null;
  return Navigator.of(context).push<CycleProfile>(
    MaterialPageRoute(
      builder: (_) => _Picker(garage, profiles, activity, current),
    ),
  );
}

class _Picker extends StatefulWidget {
  final CycleGarage garage;
  final List<CycleProfile> profiles;
  final String? activity;
  final CycleProfile? current;
  const _Picker(this.garage, this.profiles, this.activity, this.current);
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  Future<void> _edit([CycleProfile? value]) async {
    final profile = await Navigator.of(context).push<CycleProfile>(
      MaterialPageRoute(
        builder: (_) => _CycleEditor(widget.garage, widget.activity, value),
      ),
    );
    if (profile != null && mounted) Navigator.pop(context, profile);
  }

  Future<void> _remove(CycleProfile p) async {
    if (await showGlassConfirmationDialog(
              context: context,
              title: 'Retirer ${p.name} ?',
              message: 'Les trajets déjà enregistrés conservent leur monture.',
              confirmLabel: 'Retirer',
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
      title: 'Choisir mon vélo',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.activity != null)
            Text('Pratique du parcours · ${cycleLabels[widget.activity]}'),
          const Text(
            'Les fiches de ce compte restent sur ce téléphone. La monture choisie est enregistrée avec le trajet.',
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
                      '${p.label} · ${p.kph} km/h${p.electric ? ' · Électrique' : ''}',
                    ),
                    if (widget.activity != null &&
                        widget.activity != p.activity)
                      Text(
                        'Utilisable en ${cycleLabels[widget.activity]} après adaptation.',
                      ),
                    Wrap(
                      spacing: 6,
                      children: [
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
  const _CycleEditor(this.garage, this.activity, this.value);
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
  late bool electric = cycle.electric, save = cycle.name != 'Vélo de location';
  late int trail = cycle.trailPercent;
  late double kph = activity == cycle.activity
          ? cycle.kph
          : CycleProfile(activity: activity).kph,
      load = cycle.load;
  late int? battery = cycle.batteryWh, charge = cycle.charge;
  bool busy = false;
  String? error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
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
          ? DateTime.now().millisecondsSinceEpoch
          : null,
      technical: technical,
      trailPercent: trail,
    );
    setState(() => busy = true);
    try {
      if (save) {
        await widget.garage.put(
          result,
          previous: cycle.activity == activity ? widget.value : null,
        );
      }
      if (mounted) Navigator.pop(context, result);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Fiche non enregistrée. Réessayez ou utilisez ce vélo sans garder de fiche.';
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
    bool optional = false,
    Key? key,
  }) {
    double? parse(String? s) =>
        double.tryParse((s ?? '').trim().replaceAll(',', '.'));
    return TextFormField(
      key: key ?? ValueKey(label),
      initialValue: value?.toString() ?? '',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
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
    ValueChanged<String> set,
  ) => DropdownButtonFormField<String>(
    key: ValueKey(label),
    initialValue: current,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final e in labels.entries)
        DropdownMenuItem(value: e.key, child: Text(e.value)),
    ],
    onChanged: (v) {
      if (v != null) setState(() => set(v));
    },
  );
  @override
  Widget build(BuildContext context) => EventWorkspace(
    title: 'Mon vélo',
    body: Form(
      key: _form,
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
                })
              else
                Text(cycleLabels[activity]!),
              TextFormField(
                initialValue: name,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Nom du vélo',
                  hintText: 'Vélo de location',
                ),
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
              ),
              _number('Bagages (kg)', load, 0, 150, (n) => load = n ?? 0),
              if (activity == 'gravel' || activity == 'mtb') ...[
                const EventSectionTitle('Terrain'),
                Text('Pistes souhaitées · $trail %'),
                Slider(
                  min: 0,
                  max: 100,
                  divisions: 20,
                  value: trail.toDouble(),
                  label: '$trail %',
                  onChanged: (v) => setState(() => trail = v.round()),
                ),
                _choice(
                  'Difficulté technique',
                  technical,
                  technicalLabels,
                  (v) => technical = v,
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Assistance électrique'),
                value: electric,
                onChanged: (v) => setState(() => electric = v),
              ),
              if (electric) ...[
                _choice(
                  'Assistance',
                  assistance,
                  assistLabels,
                  (v) => assistance = v,
                ),
                _number(
                  'Capacité (Wh)',
                  battery,
                  1,
                  5000,
                  (n) => battery = n?.isFinite == true ? n?.round() : null,
                  optional: true,
                ),
                _number(
                  'Charge actuelle (%)',
                  charge,
                  0,
                  100,
                  (n) => charge = n?.isFinite == true ? n?.round() : null,
                  optional: true,
                ),
                const Text(
                  'Laissez vide si la capacité ou la charge est inconnue. Vérifiez la charge à chaque départ.',
                ),
              ],
              SwitchListTile(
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
                  save ? 'Enregistrer et choisir' : 'Utiliser pour ce trajet',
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
                'Trajet · ${distanceKm.toStringAsFixed(1)} km${distanceKm > range.low ? ' · Prévoir un raccourci ou vérifier une recharge.' : ''}',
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
