import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'waitlist.dart';

String waitError(Object e) {
  if (e is DioException &&
      e.response?.statusCode == 409 &&
      e.response?.data is String) {
    return e.response!.data;
  }
  return 'Liste indisponible. Vérifiez votre connexion et actualisez.';
}

Future<bool> confirmWithdrawal(
  BuildContext context,
  String title,
  String action,
) async =>
    await showGlassConfirmationDialog(
      context: context,
      title: title,
      message: 'Si une place était réservée, elle sera proposée à la prochaine personne compatible.',
      confirmLabel: action,
      destructiveConfirm: true,
    ) ??
    false;

Widget _pair(Widget first, Widget second) => LayoutBuilder(
  builder: (context, box) {
    final stack = box.maxWidth < MediaQuery.textScalerOf(context).scale(284);
    return Flex(
      direction: stack ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      spacing: RideSpacing.gap,
      children: [
        for (final item in [first, second])
          if (stack) item else Expanded(child: item),
      ],
    );
  },
);

/// A reservation occupies a place before its recipient confirms attendance.
class RegistrationCapacity extends StatelessWidget {
  final WaitStatus status;

  const RegistrationCapacity(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    Widget gauge(IconData icon, String label, int used, int held, int? limit) {
      final occupied = used + held;
      final color = limit != null && occupied >= limit
          ? c.tertiary
          : c.secondary;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(icon, size: 19, color: color),
              Flexible(child: Text(label, style: theme.textTheme.titleSmall)),
            ],
          ),
          Text.rich(
            TextSpan(
              text: '$used',
              children: [
                TextSpan(
                  text: limit == null ? '  sans limite' : ' / $limit',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 24,
              height: 1.15,
            ),
          ),
          if (limit != null)
            TweenAnimationBuilder<double>(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              tween: Tween(
                begin: 0,
                end: (occupied / limit).clamp(0, 1).toDouble(),
              ),
              curve: Curves.easeOutCubic,
              builder: (_, progress, _) => LinearProgressIndicator(
                value: progress,
                semanticsLabel: '$label, réservations incluses',
                minHeight: 5,
                borderRadius: BorderRadius.circular(8),
                color: color,
                backgroundColor: c.onPrimary.withValues(alpha: .09),
              ),
            ),
          if (held > 0)
            Text(
              '+ $held ${held == 1 ? 'réservation' : 'réservations'}',
              style: theme.textTheme.bodySmall?.copyWith(color: c.tertiary),
            ),
        ],
      );
    }

    return _pair(
      gauge(
        Icons.groups_outlined,
        'Inscrits',
        status.registered,
        status.held,
        status.people,
      ),
      gauge(
        Icons.two_wheeler_rounded,
        'Motos',
        status.motorcycles,
        status.heldBikes,
        status.bikes,
      ),
    );
  }
}

class WaitManager extends StatefulWidget {
  final WaitStatus initial;
  final WaitRequest request;
  const WaitManager({super.key, required this.initial, required this.request});
  @override
  State<WaitManager> createState() => _WaitManagerState();
}

class _WaitManagerState extends State<WaitManager> {
  late WaitStatus data = widget.initial;
  late final people = TextEditingController(text: data.people?.toString());
  late final bikes = TextEditingController(text: data.bikes?.toString());
  late final minutes = TextEditingController(text: data.minutes.toString());
  final _conflicts = <TextEditingController>{};
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    people.dispose();
    bikes.dispose();
    minutes.dispose();
    super.dispose();
  }

  Future<void> _send([WaitData? change]) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.request(change);
      if (!mounted) return;
      if (!result.manager) {
        Navigator.pop(context);
        return;
      }
      // Queue actions also return new limits. Merge each field against the
      // last server snapshot without silently overwriting either side.
      void merge(TextEditingController field, int? before, int? after) {
        final incoming = after?.toString() ?? '';
        if (change?['action'] == 'limits' ||
            field.text == (before?.toString() ?? '') ||
            field.text == incoming) {
          if (field.text != incoming) field.text = incoming;
          _conflicts.remove(field);
        } else if (before != after) {
          _conflicts.add(field);
        }
      }

      merge(people, data.people, result.people);
      merge(bikes, data.bikes, result.bikes);
      merge(minutes, data.minutes, result.minutes);
      setState(() => data = result);
      if (change != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              change['action'] == 'limits'
                  ? 'Limites enregistrées'
                  : 'Liste mise à jour',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = waitError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _save() {
    if (busy || _conflicts.isNotEmpty || !form.currentState!.validate()) return;
    _send({
      'action': 'limits',
      'version': data.version,
      'people': int.tryParse(people.text),
      'bikes': int.tryParse(bikes.text),
      'minutes': int.parse(minutes.text),
    });
  }

  Widget _input(TextEditingController controller, String label) {
    final delay = controller == minutes;
    return TextFormField(
      controller: controller,
      enabled: !busy,
      textInputAction: delay ? TextInputAction.done : TextInputAction.next,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(5),
      ],
      decoration: buildGlassInputDecoration(context, labelText: label).copyWith(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: delay ? '120' : 'Sans limite',
        suffixText: delay ? 'min' : null,
        errorMaxLines: 2,
      ),
      validator: (text) {
        if (!delay && (text == null || text.isEmpty)) return null;
        final n = int.tryParse(text ?? '');
        if (delay) {
          return n == null || n < 5 || n > 1440 ? 'De 5 à 1 440 min' : null;
        }
        return n == null || n < 1 || n > 10000 ? 'De 1 à 10 000' : null;
      },
    );
  }

  Widget _settings() {
    final theme = Theme.of(context), c = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: c.onPrimaryContainer,
      height: 1.45,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EventPanel(
          highlighted: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RideSpacing.gap,
            children: [
              const EventSectionTitle('Capacité de la sortie'),
              RegistrationCapacity(data),
              Text(
                'Un passager occupe une place sans ajouter de moto.',
                style: muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: RideSpacing.section),
        const EventSectionTitle('Limites et délai'),
        const SizedBox(height: RideSpacing.gap),
        EventPanel(
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RideSpacing.gap,
              children: [
                _pair(
                  _input(people, 'Personnes max.'),
                  _input(bikes, 'Motos max.'),
                ),
                Text(
                  'Laissez un champ vide pour retirer la limite.',
                  style: muted,
                ),
                _input(minutes, 'Délai de réponse'),
                Text(
                  'Les nouvelles propositions expirent au plus tard au départ. Un rappel est envoyé avant l’échéance.',
                  style: muted,
                ),
                if (_conflicts.isNotEmpty) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Limites modifiées par un autre organisateur',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: c.tertiary,
                      ),
                    ),
                  ),
                  for (final (field, label, value) in [
                    (people, 'Personnes', data.people),
                    (bikes, 'Motos', data.bikes),
                    (minutes, 'Délai (min)', data.minutes),
                  ])
                    if (_conflicts.contains(field))
                      Text('$label · Enregistré : ${value ?? 'sans limite'}'),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                if (_conflicts.contains(people)) {
                                  people.text = data.people?.toString() ?? '';
                                }
                                if (_conflicts.contains(bikes)) {
                                  bikes.text = data.bikes?.toString() ?? '';
                                }
                                if (_conflicts.contains(minutes)) {
                                  minutes.text = data.minutes.toString();
                                }
                                _conflicts.clear();
                              }),
                        child: const Text('Reprendre les valeurs du club'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(_conflicts.clear),
                        child: const Text('Garder ma saisie'),
                      ),
                    ],
                  ),
                ],
                FilledButton.icon(
                  onPressed: busy || _conflicts.isNotEmpty ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 20),
                  label: const Text(
                    'Enregistrer les limites',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tickets(String title, List<WaitTicket> items, {String? hint}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SliverList.builder(
      itemCount: items.length + 1,
      itemBuilder: (_, i) {
        if (i > 0) return _ticket(items[i - 1]);
        return Padding(
          padding: const EdgeInsets.only(top: RideSpacing.section),
          child: Column(
            spacing: RideSpacing.small,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EventSectionTitle(
                title,
                trailing: Text(
                  '${items.length}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.secondary,
                  ),
                ),
              ),
              if (items.isEmpty)
                const EventPanel(child: Text('Aucune demande en attente.'))
              else if (hint != null)
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onPrimaryContainer,
                    height: 1.45,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _ticket(WaitTicket item) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final reserved = item.deadline != null;
    final canExtend = reserved && item.deadline! < data.start;
    final canPrioritize = !reserved && !item.priority;
    final color = reserved
        ? c.tertiary
        : item.priority
        ? c.secondary
        : c.onPrimaryContainer;
    void change(String action) => _send({'action': action, 'request': item.id});
    return Padding(
      key: ValueKey(item.id),
      padding: const EdgeInsets.only(top: RideSpacing.gap),
      child: EventPanel(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(
              spacing: RideSpacing.gap,
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: .12),
                  foregroundColor: color,
                  child: Icon(
                    item.pilot == null
                        ? Icons.two_wheeler_rounded
                        : Icons.airline_seat_recline_normal_rounded,
                    size: 21,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(item.name, style: theme.textTheme.titleSmall),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          Text(
                            item.label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: c.onPrimaryContainer,
                            ),
                          ),
                          Text(
                            reserved
                                ? 'Réservée jusqu’au ${item.until}'
                                : item.priority
                                ? 'Prioritaire'
                                : 'Rang ${item.position}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: canExtend || canPrioritize
                  ? WrapAlignment.spaceBetween
                  : WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (canPrioritize)
                  TextButton.icon(
                    onPressed: busy ? null : () => change('first'),
                    icon: const Icon(
                      Icons.vertical_align_top_rounded,
                      size: 18,
                    ),
                    label: const Text('Donner la priorité'),
                  ),
                if (canExtend)
                  TextButton.icon(
                    onPressed: busy ? null : () => change('extend'),
                    icon: const Icon(Icons.more_time_rounded, size: 18),
                    label: const Text('Prolonger'),
                  ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final confirmed = await confirmWithdrawal(
                            context,
                            'Retirer ${item.name} de la liste ?',
                            'Retirer',
                          );
                          if (confirmed && mounted) change('remove');
                        },
                  style: TextButton.styleFrom(foregroundColor: c.error),
                  icon: const Icon(Icons.person_remove_outlined, size: 18),
                  label: const Text('Retirer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final reserved = <WaitTicket>[], waiting = <WaitTicket>[];
    for (final ticket in data.queue) {
      (ticket.deadline == null ? waiting : reserved).add(ticket);
    }
    return EventWorkspace(
      title: 'Inscriptions',
      actions: [
        IconButton(
          onPressed: busy ? null : _send,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Actualiser la liste',
        ),
      ],
      body: Column(
        children: [
          if (busy) LinearProgressIndicator(color: c.secondary, minHeight: 3),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: RideSpacing.inset,
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: c.error)),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: RideSpacing.inset,
              ),
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  const SliverToBoxAdapter(
                    child: SizedBox(height: RideSpacing.gap),
                  ),
                  SliverToBoxAdapter(child: _settings()),
                  if (reserved.isNotEmpty)
                    _tickets('Places réservées', reserved),
                  _tickets(
                    'Liste d’attente',
                    waiting,
                    hint:
                        'Les places vont aux premières demandes compatibles. '
                        'La priorité ne modifie pas les réservations en cours.',
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: RideSpacing.section),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
