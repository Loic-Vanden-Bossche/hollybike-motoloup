import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_journey_bloc/event_journey_bloc.dart';
import '../../bloc/event_journey_bloc/event_journey_event.dart';
import '../../bloc/event_journey_bloc/event_journey_state.dart';

class UploadJourneyModal extends StatefulWidget {
  final UploadJourneyFileToEvent request;

  const UploadJourneyModal({super.key, required this.request});

  @override
  State<UploadJourneyModal> createState() => _UploadJourneyModalState();
}

class _UploadJourneyModalState extends State<UploadJourneyModal> {
  bool _closed = false;
  int _step = 0;
  static const labels = [
    'Création du parcours',
    'Envoi du fichier',
    'Ajout à la sortie',
  ];

  @override
  void initState() {
    super.initState();
    // Subscribe before dispatch, including on an immediate repository failure.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<EventJourneyBloc>().add(widget.request);
    });
  }

  void _update(BuildContext context, EventJourneyState state) {
    if (_closed) return;
    if (state is EventJourneyOperationFailure ||
        state is EventJourneyCreationSuccess) {
      _closed = true;
      Navigator.of(context).pop(state is EventJourneyCreationSuccess);
    } else if (state is EventJourneyUploadInProgress) {
      setState(() => _step = 1);
    } else if (state is EventJourneyUploadSuccess) {
      setState(() => _step = 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return BlocListener<EventJourneyBloc, EventJourneyState>(
      listener: _update,
      child: PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: scheme.primaryContainer,
          insetPadding: const EdgeInsets.all(RideSpacing.section),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(RideSpacing.section),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.route_rounded, color: scheme.secondary, size: 32),
                const SizedBox(height: RideSpacing.gap),
                Text(
                  'Import du parcours',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: scheme.onPrimary),
                ),
                const SizedBox(height: RideSpacing.inset),
                Row(
                  spacing: RideSpacing.small,
                  children: [
                    for (int i = 0; i < labels.length; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: duration,
                          height: 5,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            color: i <= _step
                                ? scheme.secondary
                                : scheme.onPrimary.withValues(alpha: .12),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: RideSpacing.inset),
                Semantics(
                  liveRegion: true,
                  label:
                      'Étape ${_step + 1} sur ${labels.length}. ${labels[_step]}',
                  excludeSemantics: true,
                  child: AnimatedSwitcher(
                    duration: duration,
                    child: Text(
                      labels[_step],
                      key: ValueKey(_step),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: scheme.onPrimaryContainer),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
