/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:material_ui/material_ui.dart';

class EventDetailsTabScrollWrapper extends StatelessWidget {
  final String scrollViewKey;
  final Widget child;
  final bool sliverChild;

  const EventDetailsTabScrollWrapper({
    super.key,
    required this.child,
    required this.scrollViewKey,
    this.sliverChild = false,
  });

  // The event HUD lets content scroll under Android's navigation bar.
  // Reserve the inset only at the end of each embedded list.
  static EdgeInsets contentPadding(
    BuildContext context, {
    double bottom = RideSpacing.section,
  }) => EdgeInsets.fromLTRB(
    RideSpacing.inset,
    0,
    RideSpacing.inset,
    bottom + MediaQuery.viewPaddingOf(context).bottom,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          height: double.infinity,
          child: CustomScrollView(
            key: PageStorageKey<String>(scrollViewKey),
            slivers: [
              SliverOverlapInjector(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                  context,
                ),
              ),
              _buildChild(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChild() {
    return sliverChild ? child : SliverToBoxAdapter(child: child);
  }
}
