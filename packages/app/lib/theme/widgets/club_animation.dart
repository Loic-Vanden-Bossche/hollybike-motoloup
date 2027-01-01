import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../club_palette.dart';

enum ClubArtwork {
  journey('journey', Icons.route_rounded),
  budget('budget', Icons.account_balance_wallet_outlined),
  calendar('calendar_error_animation', Icons.event_busy_rounded),
  success('success_animation', Icons.check_circle_rounded);

  const ClubArtwork(this.asset, this.symbol);
  final String asset;
  final IconData symbol;
}

/// Filter the complete drawing, including embedded bitmaps and animated fills.
/// An icon stays visible when playback is disabled or an asset fails to load.
class ClubAnimation extends StatelessWidget {
  final ClubArtwork artwork;
  const ClubAnimation(this.artwork, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget symbol() =>
        FittedBox(child: Icon(artwork.symbol, color: colors.secondary));
    Widget animation() {
      if (MediaQuery.disableAnimationsOf(context)) return symbol();
      final drawing = Lottie.asset(
        'assets/lottie/lottie_${artwork.asset}.json',
        repeat: artwork == ClubArtwork.budget,
        errorBuilder: (_, _, _) => symbol(),
      );
      if (!colors.isClub) return drawing;
      // These small transparent drawings need a dark outline on light cards.
      final accent =
          artwork == ClubArtwork.calendar || artwork == ClubArtwork.success
          ? colors.secondaryFixed
          : colors.secondary;
      return ColorFiltered(
        colorFilter: clubDuotone(
          colors.brightness == Brightness.dark
              ? colors.surface
              : colors.primaryContainer,
          Color.lerp(accent, colors.onPrimary, .45)!,
        ),
        child: drawing,
      );
    }

    return AspectRatio(
      aspectRatio: artwork == ClubArtwork.journey ? 600 / 493 : 1,
      child: animation(),
    );
  }
}
