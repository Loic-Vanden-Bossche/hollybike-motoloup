/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:dotted_border/dotted_border.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/widgets/club_animation.dart';

class EmptyPreviewExpensesCard extends StatelessWidget {
  final void Function()? onTap;

  const EmptyPreviewExpensesCard({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DottedBorder(
      options: RoundedRectDottedBorderOptions(
        strokeWidth: 1.5,
        color: scheme.onPrimary.withValues(alpha: 0.22),
        radius: const Radius.circular(22),
        dashPattern: const [6, 5],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: [
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(21),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withValues(alpha: 0.48),
                    scheme.primary.withValues(alpha: 0.32),
                  ],
                ),
              ),
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 72,
                    child: ClubAnimation(ClubArtwork.budget),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Aucun budget défini',
                          style: TextStyle(
                            color: scheme.onPrimary.withValues(alpha: 0.88),
                            fontSize: 13,
                            fontVariations: const [FontVariation.weight(650)],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Appuyez pour ajouter des dépenses',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontVariations: const [FontVariation.weight(500)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: scheme.secondary.withValues(alpha: 0.70),
                    size: 22,
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(21),
                  onTap: onTap,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
