import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioException;
import 'package:file_picker/file_picker.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'training/training.dart';

part 'calendar.dart';
part 'activities.dart';
part 'gear.dart';
part 'collective.dart';
part 'book.dart';

typedef SeasonRequest = Future<JsonMap> Function(
  String path, [
  JsonMap? change,
]);

const _practices = {'moto': 'Moto', ...cycleLabels};
const _missing = 'Non mesuré';
List<JsonMap> _list(Object? x) => (x as List? ?? const []).cast<JsonMap>();
String _date(int epoch, {bool day = false}) =>
    DateFormat(day ? 'dd/MM/yyyy' : 'dd/MM/yyyy · HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(epoch));
String _value(num? n, [String unit = '', int precision = 1]) => n == null
    ? _missing
    : '${n.toStringAsFixed(precision).replaceFirst('.', ',').replaceFirst(RegExp(r',0+$'), '')}${unit.isEmpty ? '' : ' $unit'}';
String _km(num? m) => _value(m == null ? null : m / 1000, 'km', 2);
String _time(int? n) => n == null
    ? _missing
    : n < 60
    ? '$n s'
    : n < 3600
    ? '${n ~/ 60} min ${n % 60} s'
    : '${n ~/ 3600} h ${(n ~/ 60 % 60).toString().padLeft(2, '0')}';
String _delta(num? first, num? second, String unit) =>
    first == null || second == null
    ? '—'
    : '${second > first ? '+' : ''}${_value(second - first, unit)}';
String _activity(String? key) => _practices[key] ?? 'Vélo';

Future<void> openSeason(
  BuildContext context, {
  String tab = 'Calendrier',
  String? bike,
  JsonMap? group,
}) => openClubPage(context, (api) {
  final cycles = CycleGarage(api.session).load();
  final request = api.at('/season');
  return ClubPage(
    title: 'Ma saison',
    conflict: 'Le carnet a changé. Vérifiez le calendrier et les sources déjà enregistrées.',
    request: ([body]) async {
      final result = body?['action'] == 'importFile'
          ? await api.uploadFit(body!['path'], body['bytes'])
          : await request(body?['action'] == 'reload' ? null : body);
      final local = await cycles;
      return {
        ...result,
        'local': [
          for (final c in local)
            if (c.name.isNotEmpty)
              {
                'key': 'c:${c.activity}:${c.name}',
                'activity': c.activity,
                'name': c.name,
                'electric': c.electric,
                'capacity': ?c.batteryWh,
              },
        ],
      };
    },
    content: (data, send) => SeasonView(
      data: data,
      submit: send,
      initial: tab,
      bike: bike,
      group: group,
      fetch: (path, [body]) => api.at(path)(body),
      preview: (bytes) => api.uploadFit('/season/importPreview', bytes),
      bytes: api.bytes,
    ),
  );
});

Future<void> openSeasonClub(
  BuildContext context, {
  String tab = 'Séances du club',
  int? event,
}) => openClubPage(context, (api) {
  final request = api.at('/season/club');
  return ClubPage(
    title: 'La saison du club',
    request: request,
    conflict: 'Le programme a changé. Vérifiez votre sélection.',
    content: (data, send) => CollectiveView(
      data: data,
      initial: tab,
      event: event,
      submit: send,
      request: request,
    ),
  );
});

Future<void> exportSeasonCourse(BuildContext context, int journey) =>
    openClubPage(
      context,
      (api) => ClubPage(
        title: 'Compteurs et montres',
        request: ([_]) async => {
          'bytes': await api.bytes('/season/course/$journey'),
        },
        content: (data, _) => Builder(
          builder: (ctx) => ClubList(
            children: [
              ClubCard(
                'Parcours FIT',
                icon: Icons.watch_outlined,
                highlighted: true,
                children: [
                  const Text(
                    'Enregistrez le parcours puis transférez le fichier dans l’application de votre compteur ou de votre montre compatible. Le parcours ne contient pas vos mesures sportives.',
                  ),
                  FilledButton(
                    onPressed: () async {
                      try {
                        await FilePicker.saveFile(
                          fileName: 'HollyBike-parcours-$journey.fit',
                          bytes: data['bytes'],
                        );
                      } catch (_) {
                        if (ctx.mounted) {
                          _notice(
                            ctx,
                            'Enregistrement impossible sur cet appareil.',
                          );
                        }
                      }
                    },
                    child: const Text('Exporter le parcours FIT'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

class SeasonView extends StatefulWidget {
  final JsonMap data;
  final String initial;
  final String? bike;
  final JsonMap? group;
  final ClubSubmit submit;
  final SeasonRequest fetch;
  final Future<JsonMap> Function(Uint8List) preview;
  final Future<Uint8List> Function(String) bytes;
  const SeasonView({
    super.key,
    required this.data,
    required this.submit,
    required this.fetch,
    required this.preview,
    required this.bytes,
    this.initial = 'Calendrier',
    this.bike,
    this.group,
  });
  @override
  State<SeasonView> createState() => _SeasonState();
}

class _SeasonState extends State<SeasonView> {
  JsonMap get data => widget.data;
  List<JsonMap> get sessions => _list(data['sessions']);
  List<JsonMap> get outings => _list(data['outings']);
  List<JsonMap> get records => _list(data['records']);
  List<JsonMap> get bikes => _list(data['bikes']);
  Map<String, String> get bikeNames => {
    for (final b in bikes) b['key']: b['name'],
  };
  Map<String, JsonMap> get cycles => {
    for (final b in [..._list(data['local']), ...bikes])
      if (b['activity'] != 'moto') b['key']: b,
  };
  late String tab = widget.initial;
  late String? bike = widget.bike;
  DateTime monday = _monday(DateTime.now());
  bool week = true, busy = false, archived = false;
  JsonMap? comparison;
  @override
  void initState() {
    super.initState();
    if (widget.group != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editSession(group: widget.group);
      });
    }
  }

  void update(VoidCallback change) => setState(change);
  void notice(String text) {
    if (mounted) _notice(context, text);
  }

  Future<bool> submit(JsonMap change) async {
    final ok = await widget.submit({'revision': data['revision'], ...change});
    if (ok && mounted && comparison != null) update(() => comparison = null);
    return ok;
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    update(() => busy = true);
    try {
      await task();
    } on FormatException catch (e) {
      notice(e.message);
    } on DioException catch (e) {
      notice(switch (e.response?.statusCode) {
        400 || 413 || 422 => 'Fichier ou mesures incomplets, format non pris en charge ou limite dépassée.',
        403 || 404 => 'Enregistrement indisponible sur ce compte.',
        _ => 'Connexion interrompue. Vérifiez le carnet avant de réessayer.',
      });
    } catch (_) {
      notice('Lecture impossible. Vérifiez le fichier et la connexion.');
    } finally {
      if (mounted) update(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Tabs(
        const [
          'Calendrier',
          'Activités',
          'Mes ascensions',
          'Matériel',
          'Composants',
          'Consommation',
          'Club',
        ],
        tab,
        (t) => update(() => tab = t),
      ),
      if (busy && ModalRoute.isCurrentOf(context) == true)
        const LinearProgressIndicator(),
      Expanded(
        child: AbsorbPointer(
          absorbing: busy,
          child: KeyedSubtree(
            key: ValueKey(tab),
            child: switch (tab) {
              'Activités' => journal(),
              'Mes ascensions' => ascents(),
              'Matériel' => equipment(),
              'Composants' => parts(),
              'Consommation' => energy(),
              'Club' => ClubList(
                children: [
                  for (final (title, icon) in const [
                    ('Séances du club', Icons.groups_outlined),
                    ('Défis', Icons.emoji_events_outlined),
                    ('Récit de saison', Icons.auto_stories_outlined),
                  ])
                    ClubCard(
                      title,
                      icon: icon,
                      children: [
                        TextButton(
                          onPressed: () async {
                            await openSeasonClub(context, tab: title);
                            if (mounted) {
                              await widget.submit({'action': 'reload'});
                            }
                          },
                          child: const Text('Ouvrir'),
                        ),
                      ],
                    ),
                ],
              ),
              _ => calendar(),
            },
          ),
        ),
      ),
    ],
  );
}

class _Tabs extends StatelessWidget {
  final List<String> labels;
  final String current;
  final ValueChanged<String> changed;
  const _Tabs(this.labels, this.current, this.changed);
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 8,
      children: [
        for (final label in labels)
          Builder(
            builder: (ctx) {
              if (current == label) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (ctx.mounted) Scrollable.ensureVisible(ctx, alignment: .5);
                });
              }
              return ChoiceChip(
                label: Text(label),
                selected: current == label,
                showCheckmark: false,
                onSelected: (_) => changed(label),
              );
            },
          ),
      ],
    ),
  );
}

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
Future<bool> _confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showGlassConfirmationDialog(
      context: context,
      title: title,
      message: message,
      confirmLabel: action,
    ) ==
    true;

Future<bool> _edit(
  BuildContext context,
  String title,
  String action,
  List<Widget> Function(StateSetter) fields, {
  String? Function()? validate,
  Future<String?> Function()? save,
}) async {
  final form = GlobalKey<FormState>();
  String? error;
  bool saving = false, dirty = false;
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: save == null,
    enableDrag: save == null,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        Future<void> confirm() async {
          if (saving || ModalRoute.isCurrentOf(ctx) != true) return;
          final invalid = form.currentState!.validateGranularly();
          if (invalid.isNotEmpty) {
            final first = invalid.first;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (first.mounted) {
                Scrollable.ensureVisible(first.context, alignment: .35);
              }
            });
            return;
          }
          final reason = validate?.call();
          if (reason != null) {
            refresh(() => error = reason);
            return;
          }
          if (save != null) {
            FocusScope.of(ctx).unfocus();
            refresh(() {
              saving = true;
              error = null;
            });
            try {
              error = await save();
            } catch (_) {
              error =
                  'Envoi non confirmé. Vérifiez la connexion puis réessayez.';
            }
            if (!ctx.mounted) return;
            if (!context.mounted) {
              Navigator.pop(ctx);
              return;
            }
            if (error != null) {
              refresh(() => saving = false);
              return;
            }
          }
          Navigator.pop(ctx, true);
        }

        final body = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            save == null ? 0 : 20,
            20,
            24 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Form(
            key: form,
            onChanged: () => dirty = true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                ...fields((change) {
                  dirty = true;
                  refresh(change);
                }),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                  ),
                if (saving) const LinearProgressIndicator(),
                FilledButton(
                  onPressed: saving ? null : confirm,
                  child: Text(action),
                ),
                TextButton(
                  onPressed: saving ? null : () => Navigator.maybePop(ctx),
                  child: const Text('Annuler'),
                ),
              ],
            ),
          ),
        );
        if (save == null) return body;
        return UnsavedChanges(
          isDirty: () => dirty,
          busy: saving,
          onSave: confirm,
          child: AbsorbPointer(absorbing: saving, child: body),
        );
      },
    ),
  );
  return result == true;
}

Widget _text(
  JsonMap form,
  String key,
  String label, {
  bool optional = false,
  int max = 100,
  int lines = 1,
}) => TextFormField(
  initialValue: form[key]?.toString(),
  maxLength: max,
  minLines: lines,
  maxLines: lines,
  decoration: InputDecoration(labelText: label, counterText: ''),
  validator: (s) =>
      !optional && (s == null || s.trim().isEmpty) ? 'Champ requis' : null,
  onChanged: (s) => form[key] = s.trim(),
);
Widget _number(
  JsonMap form,
  String key,
  String label, {
  bool optional = false,
  num min = 0,
  num max = 5000000,
  bool decimal = false,
}) => TextFormField(
  initialValue: form[key]?.toString(),
  decoration: InputDecoration(labelText: label),
  keyboardType: TextInputType.numberWithOptions(decimal: decimal),
  validator: (s) {
    if (optional && s!.isEmpty) return null;
    final n = decimal
        ? double.tryParse(s!.replaceAll(',', '.'))
        : int.tryParse(s!);
    return n == null || !n.isFinite || n < min || n > max
        ? 'De $min à $max'
        : null;
  },
  onChanged: (v) => form[key] = decimal
      ? double.tryParse(v.replaceAll(',', '.'))
      : int.tryParse(v),
);
Widget _options<T>(
  String label,
  T selected,
  Map<T, String> values,
  ValueChanged<T> change,
) => DropdownButtonFormField<T>(
  key: ValueKey((label, selected)),
  initialValue: selected,
  isExpanded: true,
  decoration: InputDecoration(labelText: label),
  items: [
    for (final entry in values.entries)
      DropdownMenuItem(
        value: entry.key,
        child: Text(entry.value, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: (v) {
    if (v != null) change(v);
  },
);
Widget _when(
  JsonMap form,
  String key,
  StateSetter refresh, {
  bool day = false,
  String label = 'Date et heure',
}) => Builder(
  builder: (ctx) => OutlinedButton.icon(
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label · ${_date(form[key], day: day)}'),
    onPressed: () async {
      final initial = DateTime.fromMillisecondsSinceEpoch(form[key]);
      final date = await showDatePicker(
        context: ctx,
        firstDate: DateTime(2000),
        lastDate: DateTime(2099, 12, 31),
        initialDate: initial,
      );
      if (date == null || !ctx.mounted) return;
      final time = day
          ? const TimeOfDay(hour: 0, minute: 0)
          : await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay.fromDateTime(initial),
            );
      if (time != null && ctx.mounted) {
        refresh(
          () => form[key] = DateTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          ).millisecondsSinceEpoch,
        );
      }
    },
  ),
);
