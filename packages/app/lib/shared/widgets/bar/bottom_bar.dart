/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/glass_backdrop.dart';
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/profile/widgets/profile_bottom_bar_button.dart';

import '../../../app/app_router.gr.dart';
import '../../../profile/bloc/profile_bloc/profile_bloc.dart';

class NavRoute {
  final String routeName;
  final PageRouteInfo route;

  const NavRoute({required this.routeName, required this.route});
}

class BottomBar extends StatefulWidget {
  const BottomBar({super.key});

  @override
  State<BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends State<BottomBar> {
  late int _currentIndex;

  final _routes = [
    const NavRoute(routeName: EventsRoute.name, route: EventsRoute()),
    const NavRoute(routeName: SearchRoute.name, route: SearchRoute()),
    const NavRoute(routeName: MeRoute.name, route: MeRoute()),
  ];

  @override
  void initState() {
    super.initState();
    // context.routeData.name is provided by auto_route's RouteDataScope — an
    // InheritedWidget set up for every page.  It always gives the name of the
    // route that THIS screen belongs to, which is the reliable source of truth
    // for which tab should be highlighted.
    //
    // The previous approach (context.router.current.name + addListener) was
    // unreliable because context.router can resolve to the page-scoped router
    // rather than the root StackRouter, making current.name stale and the
    // ChangeNotifier listener silently receive no root-stack events.
    _currentIndex = _getRouteIndex(context.routeData.name) ?? 0;
  }

  int? _getRouteIndex(String routeName) {
    final index = _routes.indexWhere((route) => route.routeName == routeName);
    return index != -1 ? index : null;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileBloc, ProfileState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final club = ClubScope.customOf(context);
        final selectedColor = club == null
            ? scheme.secondary
            : scheme.onSecondaryFixed;
        final unselectedColor = scheme.onPrimaryContainer;
        final blur = _routes[_currentIndex].routeName != MeRoute.name;
        const iconSize = 24.0;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: RideSpacing.inset,
              vertical: RideSpacing.small,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(club?.radius ?? 28),
              child: GlassBackdrop(
                sigma: club == null && blur ? 24 : null,
                child: Container(
                  height: 60,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(club?.radius ?? 28),
                    color: club != null
                        ? scheme.primary
                        : blur
                        ? scheme.primaryContainer.withValues(alpha: .90)
                        : null,
                    border: Border.all(
                      color: scheme.onPrimary.withValues(alpha: 0.1),
                      width: 1,
                    ),
                  ),
                  child: NavBar(
                    currentIndex: _currentIndex,
                    selectedColor: selectedColor,
                    onSelected: (index) {
                      final target = _routes[index];
                      if (context.router.current.name == target.routeName) {
                        return;
                      }
                      FocusManager.instance.primaryFocus?.unfocus();
                      context.router.navigate(target.route);
                    },
                    children: [
                      NavBarItem(
                        label: 'Sorties',
                        selectedIcon: Icon(
                          Icons.event_rounded,
                          color: selectedColor,
                          size: iconSize,
                        ),
                        icon: Icon(
                          Icons.event_rounded,
                          color: unselectedColor,
                          size: iconSize,
                        ),
                      ),
                      NavBarItem(
                        label: 'Explorer',
                        selectedIcon: Icon(
                          Icons.search_rounded,
                          color: selectedColor,
                          size: iconSize,
                        ),
                        icon: Icon(
                          Icons.search_rounded,
                          color: unselectedColor,
                          size: iconSize,
                        ),
                      ),
                      NavBarItem(
                        label: 'Profil',
                        selectedIcon: ProfileBottomBarButton(
                          isSelected: true,
                          size: iconSize,
                          color: selectedColor,
                        ),
                        icon: ProfileBottomBarButton(
                          isSelected: false,
                          size: iconSize,
                          color: unselectedColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class NavBarItem {
  final Widget selectedIcon;
  final Widget icon;

  final String label;

  const NavBarItem({
    required this.label,
    required this.selectedIcon,
    required this.icon,
  });
}

class NavBar extends StatelessWidget {
  final int currentIndex;
  final Color selectedColor;
  final void Function(int) onSelected;
  final List<NavBarItem> children;

  const NavBar({
    super.key,
    required this.currentIndex,
    required this.selectedColor,
    required this.onSelected,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (var i = 0; i < children.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: currentIndex == i,
              label: children[i].label,
              child: InkWell(
                onTap: () => onSelected(i),
                child: ExcludeSemantics(child: _buildContainer(context, i)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildContainer(BuildContext context, int index) {
    final isSelected = currentIndex == index;
    final icon = isSelected
        ? children[index].selectedIcon
        : children[index].icon;
    final animationDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 190);
    final iconScale = isSelected ? 1.0 : .92;

    final c = Theme.of(context).colorScheme;
    final club = ClubScope.customOf(context);
    return AnimatedContainer(
      duration: animationDuration,
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(club?.radius ?? 24),
        color: club != null
            ? (isSelected ? c.secondaryFixed : Colors.transparent)
            : selectedColor.withValues(alpha: isSelected ? .12 : 0),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 2,
        children: [
          AnimatedScale(
            scale: iconScale,
            duration: animationDuration,
            curve: Curves.easeOutCubic,
            child: icon,
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                children[index].label,
                maxLines: 1,
                style: TextStyle(
                  height: 1.15,
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? selectedColor : c.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
