import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'crew_tracker.dart';
import 'group_board.dart';
import 'group_sheets.dart';
import 'outing_board.dart';
import 'ride_group.dart';
import 'signal_sheet.dart';

const _kinds = {
  'mechanical': 'Panne mécanique',
  'flat': 'Crevaison',
  'accident': 'Accident',
  'stuck': 'Immobilisation',
  'fuel': 'Besoin de carburant',
  'other': 'Autre demande',
};

class IncidentsView extends StatelessWidget {
  final OutingBoard data;
  final BoardSave save;
  final bool online;
  const IncidentsView({
    super.key,
    required this.data,
    required this.save,
    required this.online,
  });

  @override
  Widget build(BuildContext context) {
    final current = data.incidents.where((i) => !i.closed);
    final group = data.group;
    final mine = current.any((i) => i.member == group.self);
    final recent = currentSignal(group.me, group.now);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      children: [
        EventPanel(
          highlighted: true,
          child: Column(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EventSectionTitle('Entraide entre inscrits'),
              const Text(
                'Aucun appel aux secours. Utilisez cette page à l’arrêt. Les demandes nécessitent une connexion.',
              ),
              if (group.live && !mine)
                FilledButton.icon(
                  onPressed: () => showGroupSheet<void>(
                    context,
                    _NewIncident(
                      save: save,
                      initial: recent && group.me.needsHelp
                          ? group.me.signal
                          : null,
                    ),
                  ),
                  icon: const Icon(Icons.support_rounded),
                  label: const Text('Signaler un incident'),
                ),
            ],
          ),
        ),
        if (current.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('Aucune demande en cours.'),
          ),
        for (final incident in current) ...[
          const SizedBox(height: 12),
          _IncidentCard(
            key: ValueKey(incident.id),
            incident: incident,
            group: group,
            save: save,
            online: online,
          ),
        ],
        if (data.incidents.any((i) => i.closed)) ...[
          const SizedBox(height: 20),
          const EventSectionTitle('Demandes clôturées'),
          for (final i in data.incidents.where((i) => i.closed))
            ListTile(
              title: Text(_kinds[i.kind] ?? 'Incident'),
              subtitle: Text(
                '${group.byId(i.member)?.name ?? 'Membre'} · ${groupClock(i.at)}',
              ),
            ),
        ],
      ],
    );
  }
}

class _IncidentCard extends StatelessWidget {
  final RideIncident incident;
  final RideGroup group;
  final BoardSave save;
  final bool online;
  const _IncidentCard({
    super.key,
    required this.incident,
    required this.group,
    required this.save,
    required this.online,
  });

  @override
  Widget build(BuildContext context) {
    final i = incident;
    final mine = i.member == group.self;
    final meHelping = i.helper == group.self;
    final helper = group.byId(i.helper)?.name ?? 'Un membre';
    final theme = Theme.of(context);
    final who = group.byId(i.member)?.name ?? 'Membre';
    final location =
        !online ||
            i.lon == null ||
            i.lat == null ||
            i.expires == null ||
            i.expires! <= group.now
        ? null
        : RideDestination.club({
            'name': 'Point de l’incident',
            'point': [i.lon, i.lat],
          });
    Widget action(String name, String label, {bool secondary = false}) {
      Future<void> run() async {
        if (await confirmGroupStop(context, label) && context.mounted) {
          await save({'action': name, 'id': i.id, 'version': i.version});
        }
      }

      return secondary
          ? OutlinedButton(onPressed: run, child: Text(label))
          : FilledButton(onPressed: run, child: Text(label));
    }

    return EventPanel(
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_kinds[i.kind] ?? 'Incident', style: theme.textTheme.titleLarge),
          Text(
            '$who · ${ridePaces[i.pace]} · ${groupClock(i.at)}',
            style: theme.textTheme.labelLarge,
          ),
          if (i.text.isNotEmpty) Text(i.text),
          if (location != null)
            _IncidentPoint(
              key: ObjectKey(i),
              destination: location,
              lifetime: Duration(milliseconds: i.expires! - group.now),
            ),
          const Divider(height: 1),
          Text(
            switch (i.state) {
              'taken' =>
                meHelping
                    ? 'Vous avez pris en charge cette demande.'
                    : '$helper est en route.',
              'fixed' =>
                'Résolution signalée par $helper. En attente de confirmation.',
              _ => 'En attente d’aide',
            },
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.secondary,
            ),
          ),
          if (group.live) ...[
            if (!mine && i.state == 'open') action('take', 'Je m’en occupe'),
            if (meHelping) ...[
              if (i.state == 'taken') action('fixed', 'Signaler la résolution'),
              action('release', 'Passer le relais', secondary: true),
            ],
            if (mine || group.me.organizer)
              action('closeIncident', switch (i.state) {
                'fixed' => 'Confirmer la résolution',
                'open' when mine => 'Annuler ma demande',
                _ => 'Clôturer la demande',
              }, secondary: i.state != 'fixed'),
          ],
        ],
      ),
    );
  }
}

/// Even when the next refresh is delayed the point must disappear on time.
class _IncidentPoint extends StatefulWidget {
  final RideDestination destination;
  final Duration lifetime;
  const _IncidentPoint({
    super.key,
    required this.destination,
    required this.lifetime,
  });
  @override
  State<_IncidentPoint> createState() => _IncidentPointState();
}

class _IncidentPointState extends State<_IncidentPoint> {
  late final Timer _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.lifetime, () => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _timer.isActive
      ? OutlinedButton.icon(
          onPressed: () async {
            if (await confirmGroupStop(context, 'Ouvrir le point partagé') &&
                context.mounted &&
                _timer.isActive) {
              await widget.destination.open(context);
            }
          },
          icon: const Icon(Icons.pin_drop_outlined),
          label: const Text('Voir le point partagé'),
        )
      : const SizedBox.shrink();
}

class _NewIncident extends StatefulWidget {
  final BoardSave save;
  final String? initial;
  const _NewIncident({required this.save, this.initial});
  @override
  State<_NewIncident> createState() => _NewIncidentState();
}

class _NewIncidentState extends State<_NewIncident> {
  late String? _kind = widget.initial;
  String _text = '';
  String? _error;
  bool _share = false, _saving = false;

  Future<void> _submit() async {
    if (_saving || _kind == null) return;
    Position? point;
    if (_share) {
      point = await showGroupSheet<Position>(
        context,
        const SignalSheet.stopped('Partager ce point ?', sharePoint: true),
      );
      if (point == null || !mounted) return;
    } else if (!await confirmGroupStop(context, 'Envoyer sans position') ||
        !mounted) {
      return;
    }
    setState(() => _saving = true);
    final error = await widget.save({
      'action': 'incident',
      'kind': _kind,
      if (_text.isNotEmpty) 'text': _text,
      if (point != null) ...{'lat': point.latitude, 'lon': point.longitude},
    });
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: _saving,
    child: Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RideSheetHeader(
          title: 'Signaler un incident',
          subtitle: 'Aucun appel aux secours',
        ),
        const Text(
          'Visible par votre groupe de rythme, les organisateurs et la personne qui vous aide.',
        ),
        DropdownButtonFormField<String>(
          initialValue: _kind,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Motif'),
          items: [
            for (final e in _kinds.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => _kind = v),
        ),
        TextField(
          minLines: 2,
          maxLines: 5,
          maxLength: 300,
          decoration: const InputDecoration(
            labelText: 'Précisions facultatives',
          ),
          onChanged: (v) => _text = v.trim(),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Partager ma position une fois'),
          subtitle: const Text(
            'Sans suivi en direct. Le point disparaît à la clôture, à la fin de la sortie ou après 2 h au plus tard.',
          ),
          value: _share,
          onChanged: (v) => setState(() => _share = v),
        ),
        if (_error case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: _kind == null || _saving ? null : _submit,
          child: Text(_saving ? 'Envoi en cours…' : 'Continuer'),
        ),
      ],
    ),
  );
}
