import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:material_ui/material_ui.dart';

/// Shared frame for the full-screen tools opened from a ride.
class EventWorkspace extends StatelessWidget {
  const EventWorkspace({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.bottomBar,
    this.onBack,
    this.backTooltip,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? bottomBar;
  final VoidCallback? onBack;
  final String? backTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: onBack == null
            ? null
            : backTooltip == null
            ? BackButton(onPressed: onBack)
            : IconButton(
                onPressed: onBack,
                tooltip: backTooltip,
                icon: const BackButtonIcon(),
              ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: actions,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const RideBackdrop(),
          SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: body,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar:
          bottomBar == null || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                border: Border(
                  top: BorderSide(
                    color: colors.onPrimary.withValues(alpha: .1),
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: Container(
                    width: 680,
                    padding: const EdgeInsets.all(RideSpacing.inset),
                    child: bottomBar,
                  ),
                ),
              ),
            ),
    );
  }
}

class EventPanel extends StatelessWidget {
  const EventPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(RideSpacing.inset),
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: highlighted
              ? colors.secondary.withValues(alpha: .28)
              : colors.onPrimary.withValues(alpha: .10),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        padding: padding,
        decoration: highlighted
            ? BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.secondaryContainer, colors.primaryContainer],
                ),
              )
            : null,
        child: child,
      ),
    );
  }
}

class EventSectionTitle extends StatelessWidget {
  const EventSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.secondary;
    return Row(
      spacing: RideSpacing.small,
      children: [
        Container(
          width: 3,
          height: 15,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                color: accent,
                fontSize: 12,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
