/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui' show ImageFilter;

import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../bar/bottom_bar.dart';

import 'package:hollybike/offline/entry.dart';

class Hud extends StatelessWidget {
  static const appBarHeight = 60.0;

  final Widget? appBar;
  final Widget? floatingActionButton;
  final Widget? body;
  final bool displayNavBar;
  final Animation<double>? backdropProgress;

  /// For screens with a cover photo, fade only as it scrolls under the bar.
  final ScrollController? topFadeController;

  const Hud({
    super.key,
    this.appBar,
    this.floatingActionButton,
    this.body,
    this.displayNavBar = false,
    this.backdropProgress,
    this.topFadeController,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mediaQuery = MediaQuery.of(context);

    final topScrimHeight =
        mediaQuery.padding.top + (appBar != null ? appBarHeight : 0);
    final bottomScrimHeight =
        mediaQuery.padding.bottom + (displayNavBar ? 100 : 16);

    return Scaffold(
      backgroundColor: scheme.primary,
      // Content scrolls behind the AppBar — BackdropFilter blurs it
      extendBodyBehindAppBar: appBar != null,
      // Content scrolls behind the BottomBar — BackdropFilter blurs it
      // Flutter also updates MediaQuery.padding.bottom to include nav bar height,
      // so SafeArea(bottom: true) in the body handles the correct inset.
      extendBody: displayNavBar,
      appBar: appBar == null
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(appBarHeight),
              child: Center(child: appBar as Widget),
            ),
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          Positioned.fill(child: RideBackdrop(progress: backdropProgress)),
          SafeArea(top: false, bottom: false, child: body ?? Container()),
          if (topScrimHeight > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topScrimHeight + RideSpacing.small,
              child: IgnorePointer(child: _topFade(scheme.primary)),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: bottomScrimHeight,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.primary.withValues(alpha: 0),
                      if (displayNavBar) scheme.primary.withValues(alpha: .84),
                      scheme.primary.withValues(alpha: displayNavBar ? 1 : .9),
                    ],
                    stops: displayNavBar ? const [0, .38, 1] : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: displayNavBar
          ? const Column(
              mainAxisSize: MainAxisSize.min,
              children: [ResumeRideBar(), BottomBar()],
            )
          : null,
    );
  }

  Widget _topFade(Color color) {
    final scroll = topFadeController;
    final full = _TopFade(color: color);
    if (scroll == null) return full;
    return ListenableBuilder(
      listenable: scroll,
      child: full,
      builder: (context, child) {
        final offset = scroll.hasClients ? scroll.offset : 0.0;
        if (offset <= 0) return const SizedBox.shrink();
        if (offset >= appBarHeight) return child!;
        return _TopFade(color: color, strength: offset / appBarHeight);
      },
    );
  }
}

/// Fade only the content beneath the floating controls, before Scaffold paints
/// the controls themselves. Keep the filter bounded to this strip.
class _TopFade extends StatelessWidget {
  final Color color;
  final double strength;

  const _TopFade({required this.color, this.strength = 1});

  @override
  Widget build(BuildContext context) {
    final tint = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: .88 * strength),
            color.withValues(alpha: .62 * strength),
            color.withValues(alpha: 0),
          ],
          stops: const [0, .56, 1],
        ),
      ),
    );
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6 * strength, sigmaY: 6 * strength),
        child: CustomPaint(foregroundPainter: const _FadeMask(), child: tint),
      ),
    );
  }
}

// Mask the filter's own layer. An enclosing ShaderMask would put the blur
// in a separate layer without access to the scrolling content.
class _FadeMask extends CustomPainter {
  const _FadeMask();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Colors.white, Colors.transparent],
          stops: [0, .79, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_FadeMask oldDelegate) => false;
}
