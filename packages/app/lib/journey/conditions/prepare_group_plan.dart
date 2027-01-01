import 'package:dio/dio.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'detour.dart';
import 'road_check.dart';

/// Explicit allow-list. A plan describes the proposed road, never a rider's
/// recording, weather request, location history or photos.
BoardData planGeometry(Map track) {
  final navigation = track['navigation'];
  return {
    'points': [
      for (final p in track['points']) [p[0], p[1], p[2]],
    ],
    'schedule': [
      for (final stop in track['schedule'] ?? const [])
        {
          'name': stop['name'] ?? '',
          'kind': stop['kind'] ?? 'via',
          'meters': stop['meters'],
          'arrival': stop['arrival'],
          'departure': stop['departure'],
          'pause': stop['pause'] ?? 0,
        },
    ],
    if (navigation != null)
      'navigation': {
        'avoidHighways': navigation['avoidHighways'] == true,
        'avoidTolls': navigation['avoidTolls'] == true,
        'marks': [
          for (final m in navigation['marks'] ?? const [])
            {
              'at': m['at'],
              'road': m['road'] ?? '',
              'circle': m['circle'] == true,
            },
        ],
      },
  };
}

class PrepareGroupPlan extends StatefulWidget {
  final int step;
  final Detour result;
  final BoardRequest request;
  const PrepareGroupPlan({
    super.key,
    required this.step,
    required this.result,
    required this.request,
  });

  @override
  State<PrepareGroupPlan> createState() => _PrepareGroupPlanState();
}

class _PrepareGroupPlanState extends State<PrepareGroupPlan> {
  bool _sending = false, _editing = false;
  String? _notice;
  String _meeting = '';

  void _verify() {
    final issued = widget.result.report.published;
    if (issued == null ||
        !fresh(issued, DateTime.now().millisecondsSinceEpoch ~/ 1000)) {
      throw const FormatException(
        'Actualisez les conditions avant de préparer le plan B.',
      );
    }
  }

  Future<void> _prepare() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _notice = null;
    });
    try {
      _verify();
      final board = await widget.request();
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      final step = board.steps[widget.step];
      if (!board.group.me.organizer || step == null) {
        throw const FormatException(
          'Cette étape a changé ou vous ne gérez plus la sortie.',
        );
      }
      final previous = board.plans
          .where((p) => p.step == widget.step)
          .firstOrNull;
      setState(() => _editing = true);
      final meeting = await showRideSheet<String>(
        context: context,
        enableDrag: false,
        builder: (_) => _MeetingSheet(
          step: step,
          replacing: previous != null && previous.state != 'withdrawn',
          initial: _meeting,
        ),
      );
      if (!mounted || meeting == null) return;
      setState(() => _editing = false);
      _meeting = meeting;
      if (board.group.live &&
          !await confirmGroupStop(context, 'Préparer le plan B')) {
        return;
      }
      if (!mounted) return;
      _verify();
      final result = widget.result;
      final updated = await widget.request({
        'action': 'preparePlan',
        'version': previous?.version ?? 0,
        'step': widget.step,
        'meeting': meeting,
        'extraMeters': result.extraMeters.round(),
        'extraSeconds': result.extraSeconds,
        'track': planGeometry(result.report.stages.single.track),
      });
      final version = updated.plans
          .firstWhere((p) => p.step == widget.step)
          .version;
      _notice =
          'Plan B · version $version prête à télécharger. Activez-la dans Groupe quand vous souhaitez changer de trajet.';
    } on FormatException catch (e) {
      _notice = e.message;
    } on DioException catch (e) {
      _notice = switch (e.response?.statusCode) {
        409 => 'Une autre version existe. Vérifiez le plan B dans Groupe.',
        403 => 'La préparation est réservée aux organisateurs inscrits.',
        400 ||
        413 => 'Variante incompatible ou trop longue. Vérifiez cette étape.',
        _ => 'Envoi non confirmé. Vérifiez le plan B dans Groupe avant de réessayer.',
      };
    } catch (_) {
      _notice = 'Impossible de vérifier le plan B. Rouvrez la sortie.';
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _editing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: _sending ? null : _prepare,
        icon: const Icon(Icons.alt_route_rounded),
        label: const Text('Préparer le plan B du groupe'),
      ),
      if (_sending && !_editing) const LinearProgressIndicator(),
      if (_notice case final notice?) Text(notice),
    ],
  );
}

class _MeetingSheet extends StatefulWidget {
  final String step, initial;
  final bool replacing;
  const _MeetingSheet({
    required this.step,
    required this.initial,
    required this.replacing,
  });
  @override
  State<_MeetingSheet> createState() => _MeetingSheetState();
}

class _MeetingSheetState extends State<_MeetingSheet> {
  late String _value = widget.initial;

  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Préparer le plan B',
    icon: Icons.alt_route_rounded,
    subtitle: widget.step,
    footer: FilledButton(
      onPressed: _value.trim().isEmpty
          ? null
          : () => Navigator.pop(context, _value.trim()),
      child: const Text('Préparer'),
    ),
    children: [
      Text(
        widget.replacing
            ? 'La nouvelle version remplacera le plan B et annulera ses confirmations. Chaque pilote choisira son guidage.'
            : 'Les inscrits pourront télécharger la variante avant son activation. Le tracé initial reste disponible.',
      ),
      TextFormField(
        initialValue: _value,
        maxLength: 140,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: 'Lieu de regroupement',
          prefixIcon: Icon(Icons.place_outlined),
        ),
        onChanged: (value) => setState(() => _value = value),
      ),
    ],
  );
}
