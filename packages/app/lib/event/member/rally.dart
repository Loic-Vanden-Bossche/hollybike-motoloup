import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/ui/widgets/qr_painter.dart';

import '../group/signal_sheet.dart';
import '../types/event_details.dart';
import '../types/event_status_state.dart';
import 'club_page.dart';
import 'rally_forms.dart';

class RallyPage extends StatefulWidget {
  final ClubRequest request;
  final DateTime start;
  final bool finished;
  final String storageKey;
  final FlutterSecureStorage storage;
  const RallyPage({
    super.key,
    required this.request,
    required this.start,
    required this.storageKey,
    this.finished = false,
    this.storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
    ),
  });

  static Future<void> open(
    BuildContext context,
    EventDetails details,
  ) => openClubPage(
    context,
    (api) => RallyPage(
      request: api.at('/events/${details.event.id}/rally'),
      start: details.event.startDate,
      finished: details.event.status == EventStatusState.finished,
      storageKey:
          'rally.${accountFolder(api.session)}.${details.callerParticipation!.userId}.${details.event.id}',
    ),
  );

  @override
  State<RallyPage> createState() => _RallyState();
}

class _RallyState extends State<RallyPage> {
  JsonMap? _local;
  bool _ready = false;
  bool _saved = true;
  bool _checking = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final raw = await widget.storage.read(key: widget.storageKey);
      if (raw != null) {
        final data = jsonDecode(raw);
        if (data is JsonMap &&
            data['id'] is int &&
            data['name'] is String &&
            data['team'] is String &&
            (data['code'] == null || data['code'] is String)) {
          _local = data;
        }
      }
    } catch (_) {
      _saved = false;
    }
    if (mounted) setState(() => _ready = true);
  }

  // Persist only the next checkpoint of this team and the rider's unconfirmed
  // entry. Never cache the organizer's dashboard, other teams or their codes.
  Future<void> _store(JsonMap? draft) async {
    if (!mounted) return;
    _local = draft;
    try {
      if (draft == null) {
        await widget.storage.delete(key: widget.storageKey);
      } else {
        await widget.storage.write(
          key: widget.storageKey,
          value: jsonEncode(draft),
        );
      }
      _saved = true;
    } catch (_) {
      _saved = false;
    }
    if (mounted) setState(() {});
  }

  Future<JsonMap> _load([JsonMap? change]) async {
    final version = ++_revision;
    try {
      final data = await widget.request(change);
      if (!mounted || version != _revision) return data;
      final next = rows(
        data,
        'steps',
      ).where((step) => step['done'] != true).firstOrNull;
      if (next == null || data['team'] == null || widget.finished) {
        if (_local != null) await _store(null);
      } else if (_local?['team'] != data['team'] ||
          _local?['id'] != next['id']) {
        await _store({
          'team': data['team'],
          'id': next['id'],
          'name': next['name'],
        });
      }
      return data;
    } on DioException catch (e) {
      if (version == _revision &&
          const {401, 403, 404, 410}.contains(e.response?.statusCode)) {
        await _store(null);
      }
      rethrow;
    }
  }

  Future<void> _validate(ClubSubmit? submit, {bool retry = false}) async {
    final draft = _local;
    if (_checking || draft == null || widget.finished) return;
    _checking = true;
    try {
      if (!await confirmGroupStop(context, 'Valider le passage') || !mounted) {
        return;
      }
      final code = retry
          ? draft['code'] as String?
          : await showRideSheet<String>(
              context: context,
              builder: (_) => const RallyScanner(),
            );
      if (code == null || !mounted || draft != _local) return;
      final value = {...draft, 'code': code};
      await _store(value);
      if (mounted && submit != null && _local == value) {
        await submit({
          'action': 'check',
          'id': draft['id'],
          'team': draft['team'],
          'code': code,
        });
      }
    } finally {
      _checking = false;
    }
  }

  Widget _check(ClubSubmit? submit) {
    final copy = _local!;
    final pending = copy['code'] != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (pending) ...[
          const Text('Sur ce téléphone · Passage non confirmé par le poste.'),
          if (submit != null)
            FilledButton(
              onPressed: () => _validate(submit, retry: true),
              child: const Text(
                'Envoyer le passage',
                textAlign: TextAlign.center,
              ),
            )
          else
            const Text(
              'Une fois le réseau revenu, actualisez le rallye puis envoyez le passage.',
            ),
          TextButton(
            onPressed: () => _store({...copy}..remove('code')),
            child: const Text(
              'Effacer la saisie locale',
              textAlign: TextAlign.center,
            ),
          ),
        ] else
          FilledButton.icon(
            onPressed: () => _validate(submit),
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text(
              'Valider le passage',
              textAlign: TextAlign.center,
            ),
          ),
        if (!_saved)
          const Text(
            'Stockage indisponible. La saisie restera sur cet écran uniquement.',
          ),
      ],
    );
  }

  Future<void> _team(List<String> teams, ClubSubmit submit) async {
    final name = await showRideSheet<String>(
      context: context,
      builder: (_) => RallyTeam(teams),
    );
    if (name != null && mounted) await submit({'action': 'team', 'team': name});
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const EventWorkspace(
        title: 'Rallye',
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return ClubPage(
      title: 'Rallye découverte',
      request: _load,
      interval: const Duration(seconds: 30),
      conflict: 'Vérifiez votre équipe, l’étape et son code. Les passages déjà reçus restent acquis.',
      offline: _local == null || widget.finished
          ? null
          : ClubList(
              children: [
                ClubCard(
                  'Sur ce téléphone',
                  icon: Icons.cloud_off_outlined,
                  children: [
                    Text('${_local!['team']} · ${_local!['name']}'),
                    _check(null),
                  ],
                ),
              ],
            ),
      content: (data, submit) {
        final steps = rows(data, 'steps');
        final next = steps.where((step) => step['done'] != true).firstOrNull;
        final done = steps.where((s) => s['done'] == true).length;
        final team = data['team'];
        final manager = data['manager'] == true;
        final people = {
          for (final person in rows(data, 'members'))
            person['member'] as int: person['name'] as String,
        };
        return ClubList(
          children: [
            ClubCard(
              team ?? 'Mon équipe',
              icon: Icons.explore_outlined,
              highlighted: true,
              children: [
                if (team != null) ...[
                  Text(
                    '$done / ${steps.length} étapes',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (steps.isNotEmpty)
                    LinearProgressIndicator(
                      value: done / steps.length,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  Text(
                    '${data['points']} point${data['points'] == 1 ? '' : 's'} · ${data['help']} pour l’entraide',
                  ),
                ] else
                  const Text(
                    'Un point par découverte et par coup de main. Chacun suit son parcours à son rythme.',
                  ),
                if (!widget.finished &&
                    done == 0 &&
                    steps.isNotEmpty &&
                    _local?['code'] == null)
                  OutlinedButton(
                    onPressed: () =>
                        _team(List<String>.from(data['teams']), submit),
                    child: Text(
                      team == null ? 'Choisir mon équipe' : 'Changer d’équipe',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
            if (steps.isEmpty)
              const Text('Aucune étape de rallye pour cette sortie.'),
            if (next == null && steps.isNotEmpty)
              const ClubCard(
                'Rallye terminé',
                icon: Icons.flag_outlined,
                children: [Text('Tous vos passages ont été reçus.')],
              ),
            for (final (index, step) in steps.indexed)
              ClubCard(
                '${index + 1} · ${step['name']}',
                key: ValueKey(step['id']),
                icon: step['done'] == true
                    ? Icons.check_circle_outline
                    : step == next
                    ? Icons.near_me_outlined
                    : Icons.lock_outline,
                highlighted: next == step,
                children: [
                  if (step['done'] == true)
                    Text('Passage reçu · ${clubDate(step['at'])}')
                  else if (step['clue'] case final String clue)
                    Text(clue)
                  else
                    const Text(
                      'Indice à découvrir après le passage précédent.',
                    ),
                  if (step == next &&
                      team != null &&
                      _local?['id'] == step['id'] &&
                      _local?['team'] == team &&
                      !widget.finished)
                    _check(submit),
                  if (step['from'] != null && step['until'] != null)
                    Text(
                      '${people[step['volunteer']] ?? 'Mon poste'} · ${clubDate(step['from'])} – ${clubDate(step['until'])}',
                    ),
                  if (step['code'] != null && !widget.finished)
                    _Station(step, submit),
                  if (manager &&
                      !widget.finished &&
                      (step['visits'] as List).isEmpty)
                    TextButton(
                      onPressed: () async {
                        if (await confirmClub(
                              context,
                              'Retirer cette étape ?',
                              step['name'],
                              'Retirer',
                              destructive: true,
                            ) &&
                            context.mounted) {
                          await submit({'action': 'remove', 'id': step['id']});
                        }
                      },
                      child: const Text('Retirer l’étape'),
                    ),
                ],
              ),
            if (manager && !widget.finished)
              OutlinedButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Ajouter une étape',
                  textAlign: TextAlign.center,
                ),
                onPressed: () async {
                  final row = await showRideSheet<JsonMap>(
                    context: context,
                    builder: (_) => RallyEditor(widget.start, people),
                  );
                  if (row != null && context.mounted) await submit(row);
                },
              ),
          ],
        );
      },
    );
  }
}

class _Station extends StatelessWidget {
  final JsonMap step;
  final ClubSubmit submit;
  const _Station(this.step, this.submit);
  @override
  Widget build(BuildContext context) {
    final expected = List<String>.from(step['expected']);
    final visits = List<String>.from(step['visits']);
    final code = step['code'] as String;
    return ExpansionTile(
      title: const Text('Poste bénévole'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      children: [
        LayoutBuilder(
          builder: (_, box) => CustomPaint(
            size: Size.square(math.min(220, box.maxWidth)),
            painter: QrPainter(code),
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(code, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          expected.isEmpty
              ? 'Aucune équipe attendue'
              : 'À venir · ${expected.join(', ')}',
        ),
        for (final name in visits)
          TextButton.icon(
            onPressed: () async {
              if (await confirmClub(
                    context,
                    'Remercier $name ?',
                    'L’équipe recevra un point d’entraide pour ce poste, une seule fois.',
                    'Remercier',
                  ) &&
                  context.mounted) {
                await submit({
                  'action': 'help',
                  'id': step['id'],
                  'team': name,
                });
              }
            },
            icon: const Icon(Icons.favorite_border),
            label: Text('Remercier $name', textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
