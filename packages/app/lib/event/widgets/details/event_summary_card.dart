import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../services/event/event_repository.dart';
import '../../types/event_details.dart';
import '../../types/event_status_state.dart';
import '../../types/event_summary.dart';

class EventSummaryCard extends StatefulWidget {
  final EventDetails details;

  const EventSummaryCard({super.key, required this.details});

  @override
  State<EventSummaryCard> createState() => _EventSummaryCardState();
}

class _EventSummaryCardState extends State<EventSummaryCard> {
  late Future<EventSummary> summary;

  void load() {
    summary = context.read<EventRepository>().eventApi.getSummary(
      widget.details.event.id,
    );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(EventSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.details, oldWidget.details)) load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finished = widget.details.event.status == EventStatusState.finished;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: scheme.primaryContainer.withValues(alpha: 0.4),
      ),
      child: FutureBuilder<EventSummary>(
        future: summary,
        builder: (context, snapshot) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    finished ? 'Bilan de la sortie' : 'Suivi de la sortie',
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Actualiser',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(load),
                ),
              ],
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator()
            else if (snapshot.hasError)
              const Text(
                'Données indisponibles. Vérifiez la connexion puis actualisez.',
              )
            else
              for (final line in snapshot.requireData.lines)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(line, style: TextStyle(color: scheme.onPrimary)),
                ),
          ],
        ),
      ),
    );
  }
}
