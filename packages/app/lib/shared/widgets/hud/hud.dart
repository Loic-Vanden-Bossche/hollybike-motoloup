/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/widgets/brand.dart';

import 'package:material_ui/material_ui.dart';

import '../bar/bottom_bar.dart';

// AppBar preferred height — must match PreferredSize in Hud
const _kAppBarHeight = 60.0;

class Hud extends StatelessWidget {
  final Widget? appBar;
  final Widget? floatingActionButton;
  final Widget? body;
  final bool displayNavBar;

  const Hud({
    super.key,
    this.appBar,
    this.floatingActionButton,
    this.body,
    this.displayNavBar = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mediaQuery = MediaQuery.of(context);

    final topScrimHeight = mediaQuery.padding.top + (appBar != null ? 28 : 16);
    final bottomScrimHeight =
        mediaQuery.padding.bottom + (displayNavBar ? 28 : 16);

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
              preferredSize: const Size.fromHeight(_kAppBarHeight),
              child: Center(child: appBar as Widget),
            ),
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          const Positioned.fill(child: RideBackdrop()),
          // ── Body content ──────────────────────────────────────────────────
          // With extendBodyBehindAppBar: true, the body starts at y=0.
          // We offset by statusBarHeight + AppBarHeight so the first list item
          // appears just below the bar — scroll up and it glides behind the glass.
          // Body fills the full screen (y=0 → screenHeight).
          // Scroll views inside the body add their own top inset via a
          // transparent pinned phantom sliver so events can scroll behind
          // the AppBar and get blurred by its BackdropFilter, while sticky
          // section headers pin just below the glass pill.
          SafeArea(top: false, bottom: false, child: body ?? Container()),

          // Fade scrims keep Android status/navigation icons readable while
          // preserving transparent content behind system bars.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: topScrimHeight,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.primary.withValues(alpha: .9),
                      scheme.primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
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
                      scheme.primary.withValues(alpha: .9),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: displayNavBar ? const BottomBar() : null,
    );
  }
}
