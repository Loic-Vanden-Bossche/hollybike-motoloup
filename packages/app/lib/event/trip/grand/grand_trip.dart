import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart' show DioException;
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/cycling/cycle_gpx.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/journey/utils/get_journey_file_and_upload_to_event.dart';
import 'package:hollybike/offline/tiles.dart' show PublicFiles;
import 'package:hollybike/profile/rider/logbook.dart' show Logbook;
import 'package:hollybike/profile/rider/rider_atlas.dart' show RiderAtlas;
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../trip.dart';
import '../voyage_tools.dart';

part 'forms.dart';
part 'services.dart';
part 'luggage.dart';
part 'split.dart';
part 'family.dart';
part 'schedule.dart';

Future<void> openGrandTrip(
  BuildContext context,
  EventDetails details, {
  String? date,
}) async {
  int? selected;
  final source = ModalRoute.of(context);
  await openClubPage(context, (api) {
    final path = '/events/${details.event.id}/voyage';
    final request = api.at(path);
    return ClubPage(
      title: 'Le grand voyage',
      conflict: 'Le voyage a changé. Vérifiez les places, les dates et les réservations avant de réessayer.',
      request: request,
      content: (data, send) => GrandTripView(
        data: data,
        submit: send,
        preview: request,
        date: date,
        documents: (ctx, date) => openVoyageDocuments(ctx, details, date),
        payments: (ctx, date) => openVoyagePayments(ctx, details, date),
        family: (ctx, day, services) => openFamily(ctx, path, day, services),
        navigate: (step) {
          if (!context.mounted || source?.isActive != true) return;
          selected = step;
          Navigator.of(context).popUntil((route) => route == source);
        },
        openDraft: (ctx, event) => ctx.router.push(
          EventDetailsRoute(
            event: null,
            notificationEventId: event,
            animate: false,
          ),
        ),
      ),
    );
  });
  if (selected != null &&
      context.mounted &&
      ModalRoute.isCurrentOf(context) == true) {
    Navigator.pop(context, selected);
  }
}

typedef DayTool = void Function(BuildContext, String);

class GrandTripView extends StatefulWidget {
  final JsonMap data;
  final ClubSubmit submit;
  final ClubRequest preview;
  final String? date;
  final String initial;
  final DayTool? documents, payments;
  final ValueChanged<int>? navigate;
  final void Function(BuildContext, int)? openDraft;
  final void Function(BuildContext, JsonMap, List<JsonMap>)? family;
  const GrandTripView({
    super.key,
    required this.data,
    required this.submit,
    required this.preview,
    this.date,
    this.initial = 'Ma journée',
    this.documents,
    this.payments,
    this.navigate,
    this.family,
    this.openDraft,
  });
  @override
  State<GrandTripView> createState() => _GrandTripState();
}

class _GrandTripState extends State<GrandTripView> {
  JsonMap get data => widget.data;
  List<JsonMap> get days => rows(data, 'days');
  List<JsonMap> get services => rows(data, 'services');
  bool get manager => data['manager'] == true;
  bool get finished => data['phase'] == 'Finished';
  bool get active =>
      !finished && !const {'Canceled', 'Cancelled'}.contains(data['phase']);
  bool get edit => active && manager;
  int? selected;
  JsonMap get day =>
      days.where((d) => d['id'] == selected).firstOrNull ?? days.first;
  int get id => day['id'];
  List<JsonMap> today(String field) =>
      rows(data, field).where((e) => e['day'] == id).toList();
  List<JsonMap> get slots => today('services');
  List<JsonMap> get mine => slots.where((s) => s['mine'] != null).toList();
  late String tab = widget.initial;
  bool busy = false;
  JsonMap? timings, model;
  JsonMap? pendingChoice;
  @override
  void initState() {
    super.initState();
    selected = days
        .where((d) => d['date'] == (widget.date ?? tripDate(DateTime.now())))
        .firstOrNull?['id'];
  }

  @override
  void didUpdateWidget(GrandTripView old) {
    super.didUpdateWidget(old);
    if (old.data['revision'] != data['revision']) {
      timings = null;
      model = null;
      pendingChoice = null;
    }
    if (tab == 'Réutiliser' && !(manager && finished)) tab = 'Ma journée';
  }

  void focus(String label) => setState(() => tab = label);
  void showDay(int target) => setState(() {
    selected = target;
    timings = null;
  });
  Future<bool> send(String action, [JsonMap fields = const {}]) => widget
      .submit({'action': action, 'revision': data['revision'], ...fields});

  Future<void> remove(
    String title,
    String message,
    String action,
    JsonMap item,
  ) async {
    if (await confirmClub(
          context,
          title,
          message,
          'Retirer',
          destructive: true,
        ) &&
        mounted) {
      await send(action, {'id': item['id']});
    }
  }

  Future<void> simulate(JsonMap input, ValueChanged<JsonMap> display) async {
    if (busy) return;
    final revision = data['revision'];
    final original = selected;
    setState(() => busy = true);
    try {
      final result = await widget.preview({'revision': revision, ...input});
      if (!mounted || selected != original) return;
      if (data['revision'] != revision) {
        _notice(context, 'Le voyage a changé. Relancez la simulation.');
        return;
      }
      setState(() => display(result));
    } catch (e) {
      if (mounted) _notice(context, _issue(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return ClubList(
        children: [
          ClubCard(
            'Journées à préparer',
            icon: Icons.calendar_month_outlined,
            highlighted: true,
            children: [
              Text(
                manager
                    ? 'Dans Mon voyage, choisissez une date et enregistrez une journée avant de répartir les étapes.'
                    : 'Les journées seront disponibles dès leur publication par le club.',
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Revenir au programme'),
              ),
            ],
          ),
        ],
      );
    }
    final labels = [
      'Ma journée',
      'Ma participation',
      'Réservations',
      'Matériel commun',
      'Autonomie',
      'Horaires',
      'Préparer les journées',
      if (manager && finished) 'Réutiliser',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(
            spacing: 8,
            children: [
              for (final name in labels)
                Builder(
                  builder: (ctx) {
                    if (tab == name) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (ctx.mounted) {
                          Scrollable.ensureVisible(ctx, alignment: .5);
                        }
                      });
                    }
                    return ChoiceChip(
                      label: Text(name),
                      showCheckmark: false,
                      selected: tab == name,
                      onSelected: (_) => focus(name),
                    );
                  },
                ),
            ],
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        Expanded(
          child: ClubList(
            key: ValueKey((id, tab)),
            children: [
              if (!{
                'Préparer les journées',
                'Réutiliser',
                'Ma participation',
              }.contains(tab))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _select<int>(
                    'Journée',
                    id,
                    {
                      for (final (index, d) in days.indexed)
                        d['id']: 'J${index + 1} · ${tripLabel(d['date'])}',
                    },
                    (v) => setState(() {
                      selected = v;
                      timings = null;
                    }),
                  ),
                ),
              ...switch (tab) {
                'Ma participation' => participation(),
                'Réservations' => reservations(),
                'Matériel commun' => equipment(),
                'Autonomie' => water(),
                'Horaires' => clock(),
                'Préparer les journées' => [
                  TripSplitter(
                    key: ValueKey(data['revision']),
                    group: data,
                    enabled: edit,
                    preview: widget.preview,
                    apply: (input) => send('applySplit', input),
                  ),
                ],
                'Réutiliser' when manager && finished => reuse(),
                _ => agenda(),
              },
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> agenda() {
    final show = manager ? slots : mine;
    final totals = day['totals'] as Map? ?? {};
    final stage = today('stages').firstOrNull;
    final confirmed = mine.where((s) => s['mine'] == 'confirmed').toList();
    String count(String kind, String label) {
      final n = confirmed.where((s) => s['kind'] == kind).length;
      return '$n $label${n > 1 && kind == 'stay' ? 's' : ''}';
    }

    return [
      ClubCard(
        day['title'],
        icon: Icons.explore_outlined,
        highlighted: true,
        children: [
          _figure(
            context,
            "${_time(day['start'], day['offset'])} → ${_time(day['finish'], day['endOffset'])}",
          ),
          if (manager)
            Text(
              "${day['members']} ${day['members'] == 1 ? 'personne attendue' : 'personnes attendues'} · ${slots.length} prestation${slots.length > 1 ? 's' : ''}",
            ),
          if (stage != null) ...[
            _route([stage]),
            Text(_stageSummary(stage)),
          ],
          if (totals.isNotEmpty) ...[
            const EventSectionTitle('Distances du jour'),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final mode in [
                  'ride',
                  'train',
                  'ferry',
                  'walk',
                  'luggage',
                ])
                  if (totals[mode] != null)
                    Text(
                      "${mode == 'ride' ? 'Roulé' : _kinds[mode]} · ${_km(totals[mode])}",
                    ),
              ],
            ),
          ],
          if (confirmed.isNotEmpty)
            Text(
              "Pour moi · ${count('meal', 'repas')} · ${count('stay', 'nuit')}",
            ),
          if (active && services.isNotEmpty)
            FilledButton(
              onPressed: choose,
              child: Text(
                data['participation'] == null
                    ? 'Choisir mes étapes'
                    : 'Modifier ma participation',
              ),
            ),
          if (manager)
            OutlinedButton(
              onPressed: () => focus('Réservations'),
              child: const Text('Vérifier les réservations'),
            ),
        ],
      ),
      if (slots.isEmpty && !edit)
        const ClubCard(
          'Programme de la journée',
          children: [
            Text('Aucune prestation n’a été proposée pour cette journée.'),
          ],
        ),
      if (edit && slots.isEmpty)
        ClubCard(
          'Programme à préciser',
          children: [
            const Text(
              'Proposez chaque trajet, liaison, repas ou nuitée pour recueillir les choix du groupe.',
            ),
            FilledButton(
              onPressed: () => service(),
              child: const Text('Ajouter une prestation'),
            ),
          ],
        ),
      if (show.isNotEmpty)
        ClubCard(
          manager ? 'Programme du groupe' : 'Mon programme',
          icon: Icons.timeline_outlined,
          children: [
            for (final s in show) ...[
              _line(context, s),
              if (s['kind'] == 'ride' &&
                  s['step'] != null &&
                  widget.navigate != null)
                TextButton.icon(
                  onPressed: () => widget.navigate!(s['step']),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Voir l’étape sur la carte'),
                ),
              if (s != show.last) const Divider(height: 1),
            ],
          ],
        ),
      ClubCard(
        'Pour cette journée',
        children: [
          if (widget.family != null && active)
            FilledButton.tonalIcon(
              onPressed: () => widget.family!(context, day, slots),
              icon: const Icon(Icons.favorite_outline),
              label: const Text('Prévenir un proche'),
            ),
          if (widget.documents != null)
            TextButton.icon(
              onPressed: () => widget.documents!(context, day['date']),
              icon: const Icon(Icons.offline_pin_outlined),
              label: const Text('Mes documents'),
            ),
          if (widget.payments != null)
            TextButton.icon(
              onPressed: () => widget.payments!(context, day['date']),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Mes remboursements'),
            ),
          if (manager && finished)
            FilledButton(
              onPressed: () => focus('Réutiliser'),
              child: const Text('Réutiliser'),
            ),
        ],
      ),
    ];
  }
}

Widget _line(BuildContext context, JsonMap s) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: 12,
  children: [
    Icon(_icons[s['kind']], color: Theme.of(context).colorScheme.secondary),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(s['name'], style: Theme.of(context).textTheme.titleSmall),
          Text("${_span(s)} · ${_kinds[s['kind']]}"),
          if ((s['destination'] ?? '') != '')
            Text("Reprise · ${s['destination']}"),
          if (s['mine'] != null)
            Text(
              _status[s['mine']]!,
              style: TextStyle(color: Theme.of(context).colorScheme.secondary),
            ),
        ],
      ),
    ),
  ],
);

String _issue(Object e) => e is FormatException
    ? e.message
    : switch (e is DioException ? e.response?.statusCode : null) {
        409 =>
          'Le programme a changé. Actualisez le voyage et vérifiez vos choix.',
        400 || 413 || 422 =>
          'Vérifiez les dates, les valeurs et le tracé avant de réessayer.',
        401 ||
        403 ||
        404 => 'Cet élément n’est plus disponible pour ce compte.',
        _ => 'Vérifiez votre connexion avant de réessayer.',
      };
