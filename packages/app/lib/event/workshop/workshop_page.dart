import 'dart:typed_data';

import 'package:auto_route/auto_route.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/solo/field_journal.dart';
import 'package:hollybike/solo/field_note.dart';
import 'package:hollybike/solo/solo_plan.dart';
import 'package:hollybike/ui/widgets/bar/ride_tabs.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

part 'review.dart';
part 'observations.dart';
part 'rehearsal.dart';
part 'debrief.dart';

Future<bool> openWorkshop(BuildContext context, int event, int step) async {
  var changed = false;
  final path = '/events/$event/workshop';
  await openClubPage(context, (api) {
    final request = api.at(path);
    return ClubPage(
      title: 'Atelier de parcours',
      request: request,
      conflict: 'Version modifiée. Comparez les dernières propositions avant de réessayer.',
      content: (data, send) => WorkshopView(
        data: data,
        step: step,
        submit: (body) async {
          final ok = await send(body);
          if (ok && body['action'] == 'publish') changed = true;
          return ok;
        },
        simulate: (body) => request(body),
        library: (page) =>
            api.at('/journeys?page=$page&per_page=25&sort=created_at.desc')(),
        bytes: (suffix) => api.bytes('$path/$suffix'),
      ),
    );
  });
  return changed;
}

List<JsonMap> _rows(Object? raw) => (raw as List? ?? []).cast<JsonMap>();
String _date(int? ms, {bool short = false}) => ms == null
    ? 'Non renseigné'
    : DateFormat(short ? 'dd/MM · HH:mm' : 'dd/MM/yyyy · HH:mm')
          .format(DateTime.fromMillisecondsSinceEpoch(ms));
String _km(num? m) => m == null
    ? 'Distance inconnue'
    : '${(m / 1000).toStringAsFixed(1).replaceFirst('.', ',')} km';
String _min(int? minutes) => minutes == null
    ? 'Durée inconnue'
    : minutes < 60
    ? '$minutes min'
    : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
String _diff(num? a, num? b, String unit) {
  if (a == null || b == null) return 'Écart inconnu';
  final delta = b - a;
  return '${delta > 0 ? "+" : ""}$delta $unit';
}

String _practice(String? id) =>
    const {
      'road': 'Vélo route',
      'moto': 'Moto',
      'leisure': 'Balade vélo',
      'hybrid': 'VTC',
      'mtb': 'VTT',
      'gravel': 'Gravel',
    }[id] ??
    'Parcours';
int _pauses(JsonMap r) =>
    (r['pauses'] as List? ?? []).cast<int>().fold(0, (a, b) => a + b);
int? _total(JsonMap r) =>
    r['minutes'] == null ? null : (r['minutes'] as int) + _pauses(r);
Point _point(Object? p) =>
    (p as List).take(2).map((v) => (v as num).toDouble()).toList();
PreviewLines _lines(JsonMap? route) => [
  for (final line in route?['lines'] ?? [])
    if (line.length >= 2) [for (final p in line) _point(p)],
];

Future<bool?> _workshopForm(
  BuildContext context, {
  required String title,
  required IconData icon,
  required String action,
  required String subtitle,
  required List<Widget> Function(StateSetter refresh) fields,
}) {
  final form = GlobalKey<FormState>();
  return showRideSheet<bool>(
    context: context,
    enableDrag: false,
    builder: (sheet) => StatefulBuilder(
      builder: (ctx, refresh) => Form(
        key: form,
        child: RideSheetForm(
          title: title,
          icon: icon,
          subtitle: subtitle,
          footer: FilledButton(
            onPressed: () {
              final state = form.currentState!;
              final invalid = state.validateGranularly();
              if (invalid.isNotEmpty) {
                final first = invalid.first;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (first.mounted) {
                    Scrollable.ensureVisible(first.context, alignment: .35);
                  }
                });
                return;
              }
              state.save();
              Navigator.pop(sheet, true);
            },
            child: Text(action),
          ),
          children: fields(refresh),
        ),
      ),
    ),
  );
}

class WorkshopView extends StatefulWidget {
  final JsonMap data;
  final int step;
  final ClubSubmit submit;
  final Future<JsonMap> Function(JsonMap) simulate;
  final Future<JsonMap> Function(int) library;
  final Future<Uint8List> Function(String) bytes;
  const WorkshopView({
    super.key,
    required this.data,
    required this.step,
    required this.submit,
    required this.simulate,
    required this.library,
    required this.bytes,
  });
  @override
  State<WorkshopView> createState() => _WorkshopState();
}

class _WorkshopState extends State<WorkshopView> {
  late int selected = widget.step;
  String tab = 'Contributions';
  String? compare;
  bool alternate = false, reading = false;
  Point? focus;

  JsonMap get data => widget.data;
  List<JsonMap> get steps => _rows(data['steps']);
  JsonMap get step =>
      steps.where((s) => s['id'] == selected).firstOrNull ?? steps.first;
  JsonMap get current => step['current'];
  bool get manager => data['manager'] == true;
  bool get editable =>
      const {'Pending', 'Scheduled'}.contains(data['phase']) &&
      DateTime.now().millisecondsSinceEpoch < (data['start'] as int);
  List<JsonMap> get variants => [
    for (final item in _rows(step['proposals']).reversed)
      {...item, 'key': 'p${item['id']}'},
    for (final item in _rows(step['history']).reversed)
      {...item, 'key': 'v${item['version']}', 'state': 'history'},
  ];
  JsonMap? get comparison =>
      variants.where((v) => v['key'] == compare).firstOrNull ??
      variants.firstOrNull;
  void update(VoidCallback action) => setState(action);
  void toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> readFile(Future<void> Function() action) async {
    if (reading) return;
    setState(() => reading = true);
    try {
      await action();
    } catch (_) {
      toast('Fichier indisponible. Actualisez la sortie puis réessayez.');
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  @override
  void didUpdateWidget(WorkshopView old) {
    super.didUpdateWidget(old);
    if (_rows(old.data['steps'])
            .where((s) => s['id'] == selected)
            .firstOrNull?['base'] !=
        steps.where((s) => s['id'] == selected).firstOrNull?['base']) {
      alternate = false;
      focus = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Contributions',
      'Observations',
      'Historique',
      if (manager) 'Aperçu',
      if (data['report'] != null) 'Prévu et réalisé',
    ];
    final active = tabs.contains(tab) ? tab : tabs.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (steps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 5),
            child: RideChoiceField<int>(
              label: 'Étape',
              icon: Icons.route_outlined,
              value: step['id'],
              options: {
                for (final s in steps)
                  s['id'] as int: '${s['name']} · V${s['version']}',
              },
              onChanged: (v) => setState(() {
                selected = v;
                compare = null;
                alternate = false;
                focus = null;
              }),
            ),
          ),
        RideTabs(
          labels: tabs,
          current: active,
          onChanged: (key) => setState(() {
            tab = key;
            focus = null;
          }),
        ),
        if (reading) const LinearProgressIndicator(),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey((active, selected)),
            child: switch (active) {
              'Observations' => observations(),
              'Aperçu' => _Rehearsal(
                steps: steps,
                start: data['start'],
                simulate: widget.simulate,
              ),
              'Prévu et réalisé' => debrief(),
              _ =>
                steps.isEmpty
                    ? const Center(
                        child: Text('Ajoutez une étape pour contribuer.'),
                      )
                    : review(active == 'Historique'),
            },
          ),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  final JsonMap route;
  final JsonMap? other;
  final Point? marker;
  final bool alternate;
  const _Preview(this.route, {this.other, this.marker, this.alternate = false});
  @override
  Widget build(BuildContext context) {
    final lines = _lines(route), plan = _lines(other);
    if (lines.isEmpty && plan.isEmpty) {
      return const Text('Aucun tracé disponible pour cette comparaison.');
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 195,
        child: RoutePreview(
          lines: alternate && plan.isNotEmpty
              ? plan
              : lines.isEmpty
              ? plan
              : lines,
          plan: alternate && plan.isNotEmpty
              ? lines
              : lines.isEmpty
              ? const []
              : plan,
          dashed: true,
          cacheOnly: true,
          markers: [?marker],
        ),
      ),
    );
  }
}
