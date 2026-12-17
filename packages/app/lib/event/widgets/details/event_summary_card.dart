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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              scheme.secondary.withValues(alpha: .09),
              scheme.primaryContainer,
            ),
            scheme.primaryContainer,
          ],
        ),
        border: Border.all(color: scheme.secondary.withValues(alpha: .22)),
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
                      fontSize: 18,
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
              _SummaryContent(data: snapshot.requireData),
          ],
        ),
      ),
    );
  }
}

class _SummaryContent extends StatelessWidget {
  final EventSummary data;
  const _SummaryContent({required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final accent = scheme.brightness == Brightness.dark
        ? scheme.secondary
        : const Color(0xff12676c);
    final metrics = [
      (Icons.people_outline, data.registrations),
      (Icons.route_outlined, data.route),
      (Icons.photo_library_outlined, data.gallery),
    ];
    final spent = data.spent;
    final budget = data.budget;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 540),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(270);
              return Flex(
                direction: compact ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (final (index, (icon, label)) in metrics.indexed)
                    Flexible(
                      fit: compact ? FlexFit.loose : FlexFit.tight,
                      child: Transform.translate(
                        offset: Offset(0, (1 - value) * (8 + index * 6)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: .8),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: scheme.onPrimary.withValues(alpha: .09),
                            ),
                          ),
                          child: Flex(
                            direction: compact
                                ? Axis.horizontal
                                : Axis.vertical,
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Icon(icon, size: 22, color: accent),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          for (final line in data.details)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(line, style: TextStyle(color: scheme.onPrimary)),
            ),
          if (spent != null) ...[
            Divider(height: 24, color: scheme.onPrimary.withValues(alpha: .14)),
            for (final line in data.finances)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  line,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: budget != null && spent > budget
                        ? scheme.error
                        : scheme.onPrimary,
                  ),
                ),
              ),
            if (budget != null && budget > 0)
              LinearProgressIndicator(
                value: value * (spent / budget).clamp(0, 1),
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
                backgroundColor: scheme.onPrimary.withValues(alpha: .12),
                color: spent > budget ? scheme.error : accent,
                semanticsLabel: 'Part du budget dépensée',
              ),
          ],
        ],
      ),
    );
  }
}
