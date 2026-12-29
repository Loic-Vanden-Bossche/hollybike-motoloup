import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/journey/navigation/guidance.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'group_plan_store.dart';
import 'library.dart';
import 'meeting_code.dart';

class SavedGroupPlans extends StatefulWidget {
  final OfflineLibrary library;
  final int? event;
  const SavedGroupPlans({super.key, required this.library, this.event});

  @override
  State<SavedGroupPlans> createState() => _SavedGroupPlansState();
}

typedef _Copy = ({SavedGroupPlan plan, String title, String meeting});

class _SavedGroupPlansState extends State<SavedGroupPlans> {
  late Future<List<_Copy>> _files = _read();

  Future<List<_Copy>> _read() async {
    final library = widget.library;
    if (library.closed || !library.ready) return [];
    final plans = await GroupPlanStore(library.root).list(event: widget.event);
    final copies = <_Copy>[];
    for (final p in plans) {
      try {
        final info = await p.details();
        copies.add((plan: p, title: info.title, meeting: info.meeting));
      } catch (_) {
        copies.add((plan: p, title: 'Copie illisible', meeting: ''));
      }
    }
    return copies;
  }

  bool get _active =>
      mounted &&
      !widget.library.closed &&
      widget.library.session != null &&
      widget.library.session == context.read<AuthBloc>().state.authSession?.key;

  Future<void> _guide(_Copy copy) async {
    final plan = copy.plan;
    if (!await confirmGroupStop(
          context,
          'Utiliser cette copie non vérifiée ?',
        ) ||
        !_active) {
      return;
    }
    try {
      final raw = await plan.track();
      final data = jsonDecode(raw) as Map;
      final info = await plan.details();
      if (!mounted || !_active) return;
      await openGuidance(
        context,
        title: 'Plan B · ${copy.title}',
        activity: info.activity == 'moto'
            ? data['activity'] ?? 'moto'
            : info.activity,
        kph: (data['kph'] as num?)?.toDouble(),
        track: Future.value(raw),
        variant: true,
        offline: true,
        eventId: plan.event,
        stepId: plan.step,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Copie indisponible. Téléchargez la variante à nouveau.',
          ),
        ),
      );
    }
  }

  Future<void> _remove(_Copy copy) async {
    if (await showGlassConfirmationDialog(
              context: context,
              title: 'Retirer ce plan B ?',
              message:
                  'Seule la copie locale de la version ${copy.plan.version} sera supprimée.',
              confirmLabel: 'Retirer',
            ) !=
            true ||
        !_active) {
      return;
    }
    try {
      await copy.plan.remove();
      if (mounted) setState(() => _files = _read());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Suppression impossible.')));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _files,
    builder: (context, snapshot) {
      final items = snapshot.data;
      if (items == null || items.isEmpty) return const SizedBox.shrink();
      return Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EventSectionTitle('Plans B téléchargés'),
          const Text(
            'Version non vérifiée hors connexion. Vérifiez le choix du groupe à l’arrêt. Aucune confirmation ne sera envoyée.',
          ),
          if (widget.event != null && widget.library.session != null)
            ShareMeeting(
              store: () async => GroupPlanStore(widget.library.root),
              event: widget.event!,
              host: widget.library.session!.host,
              current: () => _active,
            ),
          for (final copy in items)
            EventPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(
                    '${copy.title} · Version ${copy.plan.version}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (copy.meeting.isNotEmpty)
                    Text('Regroupement · ${copy.meeting}'),
                  if (copy.plan.published && copy.meeting.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _guide(copy),
                      icon: const Icon(Icons.navigation_outlined),
                      label: const Text('Guider hors connexion'),
                    )
                  else if (!copy.plan.published)
                    const Text(
                      'Publication à vérifier dans « Plan B collectif » avec une connexion.',
                    ),
                  TextButton(
                    onPressed: () => _remove(copy),
                    child: const Text('Retirer la copie du plan B'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
