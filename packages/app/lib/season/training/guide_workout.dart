import 'package:hollybike/event/member/club_page.dart';
import 'package:hollybike/journey/navigation/guide_colors.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'training_run.dart';

Future<void> workoutControls(
  BuildContext context,
  TrainingRun run, {
  required bool Function() locked,
  bool riding = false,
}) async {
  final index = run.index;
  final result = await showRideSheet<String>(
    context: context,
    builder: (ctx) {
      Widget action(String value, String title, IconData icon) =>
          RideSheetOption(
            icon: icon,
            title: title,
            onTap: () => Navigator.pop(ctx, value),
          );
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RideSheetHeader(
              title: run.title,
              icon: Icons.timer_outlined,
              subtitle: run.counter,
            ),
            const SizedBox(height: 16),
            action(
              'pause',
              run.paused ? 'Reprendre la séance' : 'Mettre en pause',
              run.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            if (run.canRepeat)
              action('repeat', 'Répéter le bloc', Icons.replay_rounded),
            action('skip', 'Passer le bloc', Icons.skip_next_rounded),
            if (run.indoor && run.leg?.timed == false)
              action(
                'declare',
                'Déclarer ce bloc parcouru',
                Icons.edit_road_rounded,
              ),
            action('finish', 'Arrêter la séance', Icons.stop_circle_outlined),
            action(
              'back',
              riding ? 'Retour au guidage' : 'Retour au compteur',
              Icons.arrow_back_rounded,
            ),
          ],
        ),
      );
    },
  );
  if (!context.mounted || locked() || index != run.index || run.finished) {
    return;
  }
  switch (result) {
    case 'pause':
      if (run.paused) {
        run.resume(DateTime.now().millisecondsSinceEpoch);
      } else {
        run.pause();
      }
    case 'repeat':
      run.skip(repeat: true);
    case 'skip':
      run.skip();
    case 'declare':
      run.declareBlock();
    case 'finish':
      final ok = await confirmClub(
        context,
        'Arrêter la séance ?',
        'Les blocs effectués resteront disponibles dans le bilan.',
        'Arrêter la séance',
      );
      if (ok && !locked() && !run.finished) run.stop();
  }
}

class GuideWorkout extends StatelessWidget {
  final TrainingRun run;
  final bool Function() locked;
  final bool day;
  const GuideWorkout({
    super.key,
    required this.run,
    required this.locked,
    required this.day,
  });
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: run,
    builder: (context, _) {
      final (bg, ink) = guideBannerColors(context, day: day);
      final enabled = !run.finished && !locked();
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: enabled
              ? () =>
                    workoutControls(context, run, locked: locked, riding: true)
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              spacing: 8,
              children: [
                Icon(Icons.directions_bike_rounded, color: ink),
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          run.paused && !run.finished
                              ? 'Séance en pause'
                              : run.counter,
                          style: TextStyle(color: ink, fontSize: 12),
                        ),
                        Text(
                          run.title,
                          style: TextStyle(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  run.left,
                  style: TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (enabled) Icon(Icons.tune_rounded, color: ink, size: 20),
              ],
            ),
          ),
        ),
      );
    },
  );
}
