import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/cycling/cycle_profile.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';

import '../services/event/event_repository.dart';
import '../types/minimal_event.dart';
import '../widgets/events_list/events_sections_list.dart';
import '../widgets/event_workspace.dart';

const activities = {'moto': 'Moto', ...cycleLabels};

class ClubSection {
  final int id;
  final String name, equipment, vocabulary;
  final bool subscribed;
  final List<String> disciplines;
  ClubSection(Map data)
    : id = data['id'],
      name = data['name'],
      equipment = data['equipment'] ?? '',
      vocabulary = data['vocabulary'] ?? '',
      subscribed = data['subscribed'] == true,
      disciplines = (data['activities'] as List).cast<String>();
}

class SectionDirectory extends StatefulWidget {
  final Widget Function(List<ClubSection>, Future<void> Function(int, bool))
  builder;
  final bool showFailure;
  const SectionDirectory({
    super.key,
    required this.builder,
    this.showFailure = false,
  });
  @override
  State<SectionDirectory> createState() => _DirectoryState();
}

class _DirectoryState extends State<SectionDirectory> {
  SessionKey? _session;
  List<ClubSection> _sections = const [];
  bool _busy = false, _failed = false;
  int _revision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final key = context.watch<AuthBloc?>()?.state.authSession?.key;
    if (_session != key) {
      _revision++;
      _session = key;
      _sections = const [];
      _failed = false;
      _busy = false;
      if (key != null) _fetch();
    }
  }

  Future<void> _fetch([int? id, bool? value]) async {
    final api = context.read<DioClient?>();
    if (api == null || _session == null || _busy) return;
    final version = ++_revision;
    _busy = true;
    try {
      final result = await api.dio.request<Map<String, dynamic>>(
        '/sections',
        options: Options(
          method: id == null ? 'GET' : 'PATCH',
          extra: {AuthInterceptor.sessionKey: _session},
        ),
        data: id == null
            ? null
            : {'action': 'subscribe', 'id': id, 'value': value},
      );
      if (!mounted || version != _revision) return;
      final data = (result.data!['sections'] as List)
          .whereType<Map>()
          .map(ClubSection.new)
          .toList();
      setState(() {
        _sections = data;
        _failed = false;
      });
    } catch (_) {
      if (mounted && version == _revision) setState(() => _failed = true);
    } finally {
      if (version == _revision) _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_failed && widget.showFailure)
        TextButton.icon(
          icon: const Icon(Icons.refresh),
          onPressed: _fetch,
          label: const Text('Recharger les sections'),
        ),
      widget.builder(_sections, _fetch),
    ],
  );
}

class SectionAlerts extends StatelessWidget {
  const SectionAlerts({super.key});
  @override
  Widget build(BuildContext context) => SectionDirectory(
    showFailure: true,
    builder: (sections, update) {
      if (sections.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: EventPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mes alertes par section',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Ces choix sont enregistrés pour ce club dès la modification.',
              ),
              for (final section in sections)
                SwitchListTile.adaptive(
                  title: Text(section.name),
                  subtitle: Text(
                    section.disciplines
                        .map((d) => activities[d] ?? d)
                        .join(' · '),
                  ),
                  value: section.subscribed,
                  onChanged: (value) => update(section.id, value),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class ActivityField extends StatelessWidget {
  final String activity;
  final int? section;
  final void Function(String, int?) onChange;
  const ActivityField({
    super.key,
    required this.activity,
    required this.section,
    required this.onChange,
  });
  @override
  Widget build(BuildContext context) => SectionDirectory(
    builder: (sections, _) {
      final current = sections.where((s) => s.id == section).firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sections.isNotEmpty) ...[
            DropdownButtonFormField<int>(
              key: ValueKey(('section', section, current?.id)),
              initialValue: current?.id ?? 0,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Section du club'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Sans section')),
                for (final item in sections)
                  DropdownMenuItem(value: item.id, child: Text(item.name)),
              ],
              onChanged: (id) {
                final selected = sections.where((s) => s.id == id).firstOrNull;
                onChange(
                  selected != null && !selected.disciplines.contains(activity)
                      ? selected.disciplines.firstOrNull ?? activity
                      : activity,
                  id == 0 ? null : id,
                );
              },
            ),
            if (current != null && current.equipment.isNotEmpty)
              Text(current.equipment),
          ],
          DropdownButtonFormField<String>(
            key: ValueKey(('activity', activity, section)),
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Pratique',
              prefixIcon: Icon(Icons.route_outlined),
            ),
            initialValue: activity,
            items: [
              for (final e in activities.entries)
                if (current == null ||
                    current.disciplines.contains(e.key) ||
                    activity == e.key)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (value) {
              if (value != null) onChange(value, section);
            },
          ),
        ],
      );
    },
  );
}

/// Filtered pages are kept separate from the shared agenda. A response for
/// another section or another signed-in member must never replace this list.
class ClubAgendaFilter extends StatelessWidget {
  final Widget child;
  const ClubAgendaFilter({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final key = context.select((AuthBloc? b) => b?.state.authSession?.key);
    if (key == null) return child;
    return _SectionAgenda(key: ValueKey(key), child: child);
  }
}

class _SectionAgenda extends StatefulWidget {
  final Widget child;
  const _SectionAgenda({required super.key, required this.child});
  @override
  State<_SectionAgenda> createState() => _SectionAgendaState();
}

class _SectionAgendaState extends State<_SectionAgenda> {
  ClubSection? selected;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SectionDirectory(
        builder: (sections, _) {
          if (sections.length < 2 && selected == null) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: DropdownButton<int>(
              value: sections.any((s) => s.id == selected?.id)
                  ? selected!.id
                  : 0,
              isExpanded: true,
              underline: const SizedBox(),
              icon: const Icon(Icons.tune),
              items: [
                const DropdownMenuItem(
                  value: 0,
                  child: Text('Toutes les sections'),
                ),
                for (final s in sections)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: (id) => setState(
                () => selected = sections.where((s) => s.id == id).firstOrNull,
              ),
            ),
          );
        },
      ),
      Expanded(
        child: selected == null
            ? widget.child
            : _FilteredClub(
                key: ValueKey(selected!.id),
                section: selected!,
                clear: () => setState(() => selected = null),
              ),
      ),
    ],
  );
}

class _FilteredClub extends StatefulWidget {
  final ClubSection section;
  final VoidCallback clear;
  const _FilteredClub({
    required super.key,
    required this.section,
    required this.clear,
  });
  @override
  State<_FilteredClub> createState() => _FilteredClubState();
}

class _FilteredClubState extends State<_FilteredClub> {
  final _scroll = ScrollController();
  final _events = <MinimalEvent>[];
  int page = 0;
  bool more = true, busy = false, error = false;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 250 && !error) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (busy || (!more && !reset)) return;
    if (reset) {
      page = 0;
      _events.clear();
      more = true;
    }
    setState(() {
      busy = true;
      error = false;
    });
    try {
      final response = await context.read<EventRepository>().eventApi.getEvents(
        'future',
        page,
        20,
        sectionId: widget.section.id,
      );
      if (!mounted) return;
      final added = response.items
          .where((e) => e.sectionId == widget.section.id)
          .toList();
      _events.addAll(added);
      more = added.length == 20;
      page++;
    } catch (_) {
      error = true;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: EventsSectionsList(
          controller: _scroll,
          events: List.of(_events),
          hasMore: busy,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (s.vocabulary.isNotEmpty) Text(s.vocabulary),
              if (s.equipment.isNotEmpty)
                Text('Matériel conseillé · ${s.equipment}'),
              if (error)
                TextButton(onPressed: _load, child: const Text('Réessayer')),
              if (!error && !busy && _events.isEmpty) ...[
                const Text('Aucune sortie pour cette section.'),
                TextButton(
                  onPressed: widget.clear,
                  child: const Text('Voir toutes les sections'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
