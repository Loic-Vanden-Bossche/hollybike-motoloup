import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/offline/entry.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/offline/travel_folder.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

part 'travel_attachment.dart';

const _kinds = {
  'ticket': 'Billet',
  'address': 'Adresse',
  'contact': 'Prestataire',
  'fallback': 'Solution de repli',
  'other': 'Autre',
};
String _date(int time) =>
    DateFormat('dd/MM/yyyy · HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(time));
String _size(int size) =>
    size < 1024 ? '$size octets' : '${(size / 1024).ceil()} Ko';

Future<void> showTravelFolder(
  BuildContext context,
  OfflineLibrary library,
  int event,
  String? day,
) => openClubPage(context, (api) {
  if (library.session != api.session || library.closed) {
    return const EventWorkspace(
      title: 'Mes documents',
      body: Center(child: Text('Compte modifié')),
    );
  }
  return TravelDocuments(folder: TravelFolder(library, event), date: day);
});

class SavedTravelFolders extends StatefulWidget {
  final OfflineLibrary library;
  const SavedTravelFolders({super.key, required this.library});
  @override
  State<SavedTravelFolders> createState() => _SavedTravelFoldersState();
}

class _SavedTravelFoldersState extends State<SavedTravelFolders> {
  late Future<List<int>> events = TravelFolder.saved(widget.library);
  @override
  Widget build(BuildContext context) => FutureBuilder<List<int>>(
    future: events,
    builder: (context, snapshot) {
      final l = widget.library;
      return Column(
        children: [
          for (final id in snapshot.data ?? <int>[])
            if (!l.closed)
              ListTile(
                leading: const Icon(Icons.folder_copy_outlined),
                title: const Text('Mes documents'),
                subtitle: Text(
                  l.packs[id]?.title ??
                      l.dayPacks.values
                          .where((p) => p.id == id)
                          .firstOrNull
                          ?.title ??
                      'Voyage n° $id',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await showTravelFolder(context, l, id, null);
                  if (mounted) setState(() => events = TravelFolder.saved(l));
                },
              ),
        ],
      );
    },
  );
}

class TravelDocuments extends StatefulWidget {
  final TravelFolder folder;
  final String? date;
  const TravelDocuments({super.key, required this.folder, this.date});
  @override
  State<TravelDocuments> createState() => _TravelDocumentsState();
}

class _TravelDocumentsState extends State<TravelDocuments>
    with WidgetsBindingObserver {
  TravelFolder get folder => widget.folder;
  int? day;
  JsonMap? get selected => folder.days.where((d) => d['id'] == day).firstOrNull;
  bool busy = false, active = true;
  Timer? timer;
  String? notice;
  int? reading;
  Uint8List? bytes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      _run(() async {
        await folder.read();
        _chooseDay();
        if (mounted) setState(() {});
        await folder.refresh();
      }),
    );
    timer = Timer.periodic(const Duration(seconds: 30), (_) => _verify());
  }

  void _chooseDay() {
    day =
        selected?['id'] ??
        folder.days.where((d) => d['date'] == widget.date).firstOrNull?['id'] ??
        folder.days.firstOrNull?['id'];
    if (reading != null && folder.copy(reading!) == null) {
      reading = null;
      bytes = null;
    }
  }

  void _verify() {
    if (mounted && active && !busy && ModalRoute.isCurrentOf(context) == true) {
      unawaited(_run(folder.refresh, silent: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) _verify();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task, {bool silent = false}) async {
    if (!mounted || busy) return;
    setState(() {
      busy = true;
      if (!silent) notice = null;
    });
    try {
      await task();
    } catch (_) {
      if (!silent || folder.denied) {
        notice = folder.denied
            ? 'Accès retiré. Les copies de ce dossier ont été supprimées.'
            : 'Actualisation incomplète. Les dernières copies disponibles restent consultables.';
      }
    } finally {
      if (mounted) {
        setState(() {
          _chooseDay();
          busy = false;
        });
      }
    }
  }

  Future<void> _prepare() async {
    final attachments = folder.items.where(
      (item) => item['day'] == day && folder.stale(item),
    );
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Préparer mon dossier',
      message:
          '${attachments.length} pièce(s) à actualiser · ${_size(attachments.fold<int>(0, (n, t) => n + (t['size'] as int)))}. Le programme, les solutions de repli et les cartes de cette journée seront aussi téléchargés. Prévoyez de la place pour les cartes.',
      confirmLabel: 'Télécharger',
    );
    if (ok == true && mounted) {
      await _run(() async {
        await folder.prepare(day!);
        notice = folder.library.message ?? 'Dossier actualisé.';
      });
    }
  }

  Future<void> _edit([JsonMap? item]) async {
    final data = await showModalBottomSheet<JsonMap>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AttachmentForm(
        manager: folder.manifest['manager'] == true,
        item: item,
      ),
    );
    if (data != null && mounted) {
      await _run(() async {
        await folder.edit({
          'action': 'put',
          'day': day,
          if (item != null) ...{'id': item['id'], 'updated': item['updated']},
          ...data,
        });
        notice = 'Document enregistré. Préparez le dossier pour l’emporter.';
      });
    }
  }

  Future<void> _remove(JsonMap item) async {
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: 'Retirer ce document ?',
      message: item['shared'] == true
          ? 'Il sera retiré pour tout le groupe. Une copie hors ligne reste accessible jusqu’au prochain contrôle des droits.'
          : 'Cette pièce sera supprimée de votre dossier.',
      destructiveConfirm: true,
      confirmLabel: 'Retirer',
    );
    if (ok == true && mounted) {
      await _run(
        () => folder.edit({
          'action': 'remove',
          'id': item['id'],
          'updated': item['updated'],
        }),
      );
    }
  }

  Widget _ticket(JsonMap t) {
    final id = t['id'] as int;
    final copy = folder.copy(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        const Divider(),
        Text(t['title'], style: Theme.of(context).textTheme.titleSmall),
        Text(
          "${_kinds[t['kind']]} · ${_size(t['size'])} · ${_date(t['updated'])}",
        ),
        Text(
          copy == null
              ? 'Non téléchargé'
              : folder.stale(t)
              ? 'À actualiser · copie du ${_date(copy['updated'])}'
              : 'Disponible hors connexion',
          style: TextStyle(color: Theme.of(context).colorScheme.secondary),
        ),
        Wrap(
          spacing: 4,
          children: [
            if (copy != null)
              OutlinedButton(
                onPressed: () => _run(() async {
                  bytes = await folder.open(id);
                  reading = id;
                }),
                child: Text(folder.stale(t) ? 'Ouvrir la copie' : 'Ouvrir'),
              ),
            if (folder.online && (copy == null || folder.stale(t)))
              TextButton(
                onPressed: () => _run(() => folder.download(t)),
                child: Text(copy == null ? 'Télécharger' : 'Actualiser'),
              ),
            if (folder.online && t['mine'] == true)
              IconButton(
                tooltip: 'Remplacer',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(t),
              ),
            if (folder.online &&
                (t['mine'] == true || folder.manifest['manager'] == true))
              IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _remove(t),
              ),
          ],
        ),
      ],
    );
  }

  Widget _program(JsonMap program) {
    final stale = program['revision'] != folder.manifest['revision'];
    return ClubCard(
      'Programme emporté',
      icon: Icons.route_outlined,
      children: [
        Text(
          "${stale ? 'À actualiser' : 'Enregistré'} · ${_date(program['saved'])}",
        ),
        for (final s in travelRows(program['services']))
          Text(
            "${DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(s['start'], isUtc: true).add(Duration(minutes: s['offset'])))} · ${s['name']}${s['mine'] == 'confirmed' ? ' · Confirmé' : ''}${(s['destination'] ?? '') == '' ? '' : '\n${s['destination']}'}",
          ),
        for (final s in travelRows(program['supplies']))
          Text("Repli · ${s['name']} · ${s['meters']} m"),
        for (final line in program['stages'] as List)
          if ((line as List).length > 1)
            SizedBox(
              height: 150,
              child: RoutePreview(
                cacheOnly: true,
                lines: [
                  [
                    for (final p in line)
                      [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
                  ],
                ],
              ),
            ),
        if (folder.library.copyOf(folder.event, selected!['date']) != null)
          TextButton(
            onPressed: () => openOffline(
              context,
              folder.library,
              folder.event,
              selected!['date'],
            ),
            child: const Text('Ouvrir les parcours et les cartes'),
          )
        else
          const Text('Aucune carte enregistrée pour cette date.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = reading == null ? null : folder.copy(reading!);
    if (folder.library.closed) return const SizedBox.shrink();
    if (local != null && bytes != null) {
      void close() {
        setState(() {
          reading = null;
          bytes = null;
        });
      }

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (p, _) {
          if (!p) close();
        },
        child: EventWorkspace(
          title: local['title'],
          onBack: close,
          body: _Attachment(local['format'], bytes!),
        ),
      );
    }
    final rows = folder.items.where((e) => e['day'] == day);
    final stale = rows.where(folder.stale).length;
    return EventWorkspace(
      title: 'Mes documents',
      actions: [
        IconButton(
          tooltip: 'Vérifier mes droits',
          onPressed: busy ? null : () => _run(folder.refresh),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(),
          Expanded(
            child: AbsorbPointer(
              absorbing: busy,
              child: ClubList(
                children: [
                  if (notice != null)
                    Semantics(liveRegion: true, child: Text(notice!)),
                  if (folder.days.isEmpty && !busy && !folder.denied)
                    Text(
                      folder.online
                          ? 'Créez une journée dans le voyage avant d’ajouter des documents.'
                          : 'Aucun dossier disponible sur ce téléphone.',
                    ),
                  if (selected != null) ...[
                    ClubCard(
                      selected!['title'],
                      icon: Icons.folder_open_rounded,
                      highlighted: true,
                      children: [
                        DropdownButtonFormField<int>(
                          key: ValueKey(day),
                          initialValue: day,
                          isExpanded: true,
                          decoration: buildGlassInputDecoration(
                            context,
                            labelText: 'Journée',
                          ),
                          items: [
                            for (final d in folder.days)
                              DropdownMenuItem(
                                value: d['id'],
                                child: Text(
                                  "${(d['date'] as String).split('-').reversed.join('/')} · ${d['title']}",
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => day = v),
                        ),
                        Text(
                          '${rows.length - stale} sur ${rows.length} disponibles · $stale à actualiser',
                        ),
                        if (!folder.online)
                          const Text(
                            'Hors connexion · dernière copie de ce compte',
                          ),
                        FilledButton.icon(
                          icon: const Icon(Icons.download_rounded),
                          onPressed: folder.online ? _prepare : null,
                          label: const Text('Préparer mon dossier'),
                        ),
                        if (folder.online)
                          TextButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            onPressed: () => _edit(),
                            label: const Text('Ajouter un document'),
                          ),
                        const Text(
                          'Sans réseau, un retrait ne prend effet qu’au prochain contrôle des droits.',
                        ),
                      ],
                    ),
                    for (final group in [false, true])
                      ClubCard(
                        group ? 'Pour le groupe' : 'Pour moi',
                        icon: group
                            ? Icons.groups_outlined
                            : Icons.lock_outline,
                        children: [
                          if (!rows.any((e) => e['shared'] == group))
                            const Text('Aucun document pour cette journée.'),
                          for (final item in rows.where(
                            (e) => e['shared'] == group,
                          ))
                            _ticket(item),
                        ],
                      ),
                    for (final program in folder.programs.where(
                      (e) => e['day'] == day,
                    ))
                      _program(program),
                    TextButton(
                      onPressed: () async {
                        final ok = await showGlassConfirmationDialog(
                          context: context,
                          title: 'Effacer les copies du voyage ?',
                          message: 'Les documents et programmes locaux de toutes les journées seront retirés de ce téléphone. Les cartes et les originaux du serveur sont conservés.',
                          destructiveConfirm: true,
                          confirmLabel: 'Effacer les copies',
                        );
                        if (ok == true && mounted) {
                          await _run(folder.clear);
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                      child: const Text('Effacer les copies du voyage'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
