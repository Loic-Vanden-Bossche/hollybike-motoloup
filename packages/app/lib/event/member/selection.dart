import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:material_ui/material_ui.dart';

import '../practice/sections.dart';
import '../services/event/event_repository.dart';
import 'club_page.dart';

const _days = {
  1: 'Lun.',
  2: 'Mar.',
  3: 'Mer.',
  4: 'Jeu.',
  5: 'Ven.',
  6: 'Sam.',
  7: 'Dim.',
};
const _criteria = {
  'activities': 'Pratique',
  'days': 'Jours',
  'from': 'Début',
  'until': 'Fin',
  'minutes': 'Durée',
  'effort': 'Effort',
  'technical': 'Technicité',
  'climb': 'Dénivelé',
  'water': 'Ravitaillement',
};

List<String> selectionLabels(JsonMap filter) => [
  for (final value in filter['activities'] ?? const [])
    activities[value] ?? value,
  for (final day in filter['days'] ?? const []) _days[day]!,
  if (filter['from'] case final int value) 'Dès ${minuteText(value)}',
  if (filter['until'] case final int value) 'Avant ${minuteText(value)}',
  if (filter['minutes'] case final int value) '$value min max.',
  if (filter['effort'] case final String value)
    'Effort · ${technicalLabels[value]}',
  if (filter['technical'] case final String value)
    'Technique · ${technicalLabels[value]}',
  if (filter['climb'] case final int value) 'D+ ≤ $value m',
  if (filter['water'] case final int value) 'Eau · ${value / 1000} km max.',
];

class SelectionPage extends StatefulWidget {
  final ClubRequest request;
  final Future<void> Function(int) openRide;
  const SelectionPage({
    super.key,
    required this.request,
    required this.openRide,
  });

  static Future<void> open(BuildContext context) {
    final auth = context.read<AuthBloc>();
    final repo = context.read<EventRepository>();
    final router = context.router;
    final origin = ModalRoute.of(context);
    final nav = Navigator.of(context);
    return openClubPage(
      context,
      (api) => SelectionPage(
        request: api.at('/club/selection'),
        openRide: (id) async {
          final details = await repo.fetchEventDetails(id);
          if (!context.mounted ||
              api.closed ||
              auth.state.authSession?.key != api.session ||
              origin?.isActive != true) {
            return;
          }
          nav.popUntil((r) => r == origin);
          router.push(
            EventDetailsRoute(
              event: details.event.toMinimalEvent(),
              animate: false,
            ),
          );
        },
      ),
    );
  }

  @override
  State<SelectionPage> createState() => _SelectionPageState();
}

class _SelectionPageState extends State<SelectionPage> {
  JsonMap? _preview;
  bool _opening = false;

  Future<JsonMap> _request([JsonMap? change]) async {
    // A refresh should replay the visible filters, not replace them with a saved alert.
    final result = await widget.request(change ?? _preview);
    if (change != null) {
      _preview = change['action'] == 'preview' ? change : null;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => ClubPage(
    title: 'Filtres de sorties',
    request: _request,
    content: (data, submit) {
      final filter = data['filter'] as JsonMap;
      final labels = selectionLabels(filter);
      final active = data['subscribed'] == true;
      final rides = rows(data, 'rides');
      final relax = data['relax'] as String?;
      Future<bool> preview(JsonMap value) =>
          submit({'action': 'preview', 'filter': value});

      return ClubList(
        children: [
          ClubCard(
            active ? 'Mon alerte' : 'Ma sélection',
            icon: active
                ? Icons.notifications_active_outlined
                : Icons.tune_rounded,
            highlighted: true,
            children: [
              Text(
                labels.isEmpty ? 'Toutes les sorties' : labels.join(' · '),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text('Vos préférences sont privées. Horaires de Paris.'),
              FilledButton.icon(
                onPressed: () {
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          _Filters(initial: filter, preview: preview),
                    ),
                  );
                },
                icon: const Icon(Icons.tune),
                label: Text(
                  labels.isEmpty
                      ? 'Choisir mes critères'
                      : 'Modifier les filtres',
                  textAlign: TextAlign.center,
                ),
              ),
              if (active)
                TextButton.icon(
                  onPressed: () async {
                    if (await confirmClub(
                          context,
                          'Se désabonner ?',
                          'Les alertes de cette sélection s’arrêteront.',
                          'Se désabonner',
                          destructive: true,
                        ) &&
                        context.mounted) {
                      await submit({'action': 'remove'});
                    }
                  },
                  icon: const Icon(Icons.notifications_off_outlined),
                  label: const Text(
                    'Se désabonner',
                    textAlign: TextAlign.center,
                  ),
                )
              else if (labels.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    if (await confirmClub(
                          context,
                          'Créer une alerte ?',
                          '${labels.join(' · ')}\n\nUne alerte à l’ouverture des places, une fois par sortie qui satisfait tous vos critères. Cette sélection remplace votre alerte précédente.',
                          'Activer l’alerte',
                        ) &&
                        context.mounted) {
                      await submit({'action': 'save', 'filter': filter});
                    }
                  },
                  icon: const Icon(Icons.notifications_none_rounded),
                  label: const Text(
                    'Créer une alerte',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
          if (rides.isEmpty)
            ClubCard(
              'Aucune sortie compatible',
              children: [
                if (relax != null && _criteria.containsKey(relax)) ...[
                  Text(
                    'Élargissez votre sélection en retirant le critère « ${_criteria[relax]} ».',
                  ),
                  OutlinedButton(
                    onPressed: () => preview({
                      ...filter,
                      relax: relax == 'activities' || relax == 'days'
                          ? []
                          : null,
                    }),
                    child: Text(
                      'Retirer · ${_criteria[relax]}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ] else
                  const Text('Revenez après la prochaine publication du club.'),
                if (labels.isNotEmpty)
                  TextButton(
                    onPressed: () => preview({}),
                    child: const Text('Effacer les filtres'),
                  ),
              ],
            )
          else
            EventSectionTitle(
              '${rides.length} sortie${rides.length > 1 ? 's' : ''}',
            ),
          for (final ride in rides)
            ClubCard(
              ride['name'],
              icon: ride['activity'] == 'moto'
                  ? Icons.two_wheeler
                  : Icons.pedal_bike,
              children: [
                Text(
                  '${activities[ride['activity']]} · ${clubDate(ride['start'])}',
                ),
                if (ride['total'] > 0)
                  Text(
                    [
                      '${ride['matched']} critère${ride['matched'] > 1 ? 's' : ''} sur ${ride['total']}',
                      ...List<String>.from(ride['unknown']),
                    ].join(' · '),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                Text(
                  ride['available'] == true
                      ? 'Places disponibles'
                      : 'Sortie complète',
                ),
                OutlinedButton(
                  onPressed: () async {
                    if (_opening) return;
                    _opening = true;
                    try {
                      await widget.openRide(ride['event']);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Sortie indisponible. Actualisez la sélection.',
                            ),
                          ),
                        );
                      }
                    } finally {
                      _opening = false;
                    }
                  },
                  child: const Text('Ouvrir la sortie'),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _Filters extends StatefulWidget {
  final JsonMap initial;
  final ClubSubmit preview;
  const _Filters({required this.initial, required this.preview});
  @override
  State<_Filters> createState() => _FiltersState();
}

class _FiltersState extends State<_Filters> {
  late final values = {...widget.initial};
  final form = GlobalKey<FormState>();
  bool busy = false;

  Future<void> _apply() async {
    if (busy) return;
    final errors = form.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      await Scrollable.ensureVisible(
        errors.first.context,
        alignment: .25,
        duration: const Duration(milliseconds: 220),
      );
      return;
    }
    setState(() => busy = true);
    final success = await widget.preview({...values});
    if (!mounted) return;
    if (success) {
      Navigator.pop(context);
    } else {
      setState(() => busy = false);
    }
  }

  Widget _choices<T>(String field, Map<T, String> options) {
    final selected = List<T>.from(values[field] ?? const []);
    return Wrap(
      spacing: 8,
      children: [
        for (final entry in options.entries)
          FilterChip(
            label: Text(entry.value),
            selected: selected.contains(entry.key),
            onSelected: (on) => setState(() {
              on ? selected.add(entry.key) : selected.remove(entry.key);
              values[field] = selected;
            }),
          ),
      ],
    );
  }

  Widget _time(String field, int defaultTime) {
    final value = values[field] as int?;
    return Row(
      children: [
        Expanded(
          child: GlassPickerField(
            icon: Icons.schedule_rounded,
            labelText: _criteria[field]!,
            text: value == null ? 'Libre' : minuteText(value),
            onTap: () async {
              FocusScope.of(context).unfocus();
              final time = await pickMinute(
                context,
                value == 1440 ? 1439 : (value ?? defaultTime),
              );
              if (time != null && mounted) setState(() => values[field] = time);
            },
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: 'Effacer ${_criteria[field]}',
            onPressed: () => setState(() => values[field] = null),
            icon: const Icon(Icons.close_rounded),
          ),
      ],
    );
  }

  Widget _limit(String field, String label, {int factor = 1}) {
    final value = values[field] as int?;
    int? parsed(String input) {
      final n = double.tryParse(input.trim().replaceAll(',', '.'));
      if (n == null ||
          !n.isFinite ||
          n * factor > 2147483647 ||
          n < 0 ||
          (n * factor) % 1 != 0) {
        return null;
      }
      return (n * factor).round();
    }

    return TextFormField(
      initialValue: value == null
          ? ''
          : value % factor == 0
          ? '${value ~/ factor}'
          : '${value / factor}',
      textInputAction: field == 'climb'
          ? TextInputAction.next
          : TextInputAction.done,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      keyboardType: TextInputType.numberWithOptions(decimal: factor != 1),
      decoration: buildGlassInputDecoration(context, labelText: label).copyWith(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: 'Libre',
        helperText: field == 'water'
            ? 'Distance maximale entre deux points d’eau.'
            : null,
        helperMaxLines: 4,
      ),
      validator: (text) {
        if (text == null || text.trim().isEmpty) return null;
        final value = parsed(text);
        if (value == null || value <= 0) {
          return 'Saisissez une limite positive.';
        }
        if (field == 'minutes' && value > 10080) return 'Maximum 10 080 min.';
        if (value > 1000000) {
          return field == 'water'
              ? 'Maximum 1 000 km.'
              : 'Maximum 1 000 000 m.';
        }
        return null;
      },
      onChanged: (text) => values[field] = parsed(text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final invalid =
        values['from'] != null &&
        values['until'] != null &&
        values['from'] >= values['until'];
    return EventWorkspace(
      title: 'Mes critères',
      body: AbsorbPointer(
        absorbing: busy,
        child: Form(
          key: form,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                ClubCard(
                  'Pratique',
                  children: [_choices('activities', activities)],
                ),
                ClubCard(
                  'Disponibilités · heure de Paris',
                  children: [
                    _choices('days', _days),
                    _time('from', 480),
                    _time('until', 1080),
                    if (invalid)
                      Text(
                        'Choisissez une fin après le début.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    _limit('minutes', 'Durée maximale (min)'),
                  ],
                ),
                ClubCard(
                  'Difficulté maximale',
                  children: [
                    for (final field in ['effort', 'technical'])
                      RideChoiceField<String>(
                        value: values[field] ?? '',
                        label: _criteria[field]!,
                        options: const {'': 'Indifférent', ...technicalLabels},
                        onChanged: (value) => setState(() {
                          values[field] = value.isEmpty ? null : value;
                        }),
                      ),
                    _limit('climb', 'Dénivelé positif (m)'),
                    _limit('water', 'Eau (km)', factor: 1000),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      bottomBar: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: invalid || busy ? null : _apply,
          child: Text(busy ? 'Recherche en cours…' : 'Voir les sorties'),
        ),
      ),
    );
  }
}
