import 'package:cached_network_image/cached_network_image.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';

import 'types/association.dart';

/// Never fall back to another account's most recent successful load.
Association? clubForSession(ProfileState state, SessionKey? key) => state
    .profilesLoad
    .whereType<ProfileLoadSuccessEvent>()
    .where((load) => load.session.key == key)
    .firstOrNull
    ?.profile
    .association;

class ClubScope extends InheritedWidget {
  final Association? club;
  const ClubScope({super.key, required this.club, required super.child});
  static Association? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClubScope>()?.club;
  static Association? customOf(BuildContext context) {
    final club = of(context);
    return club?.custom == true ? club : null;
  }

  @override
  bool updateShouldNotify(ClubScope oldWidget) => oldWidget.club != club;
}

class ClubLogo extends StatelessWidget {
  final Association club;
  final double size;
  const ClubLogo(this.club, {super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final compact = size <= 64;
    final url = club.logo(dark, compact: compact);
    final placeholder = club.custom && club.name.trim().isNotEmpty
        ? Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                club.name
                    .trim()
                    .split(RegExp(r'\s+'))
                    .take(2)
                    .map((word) => word.characters.first)
                    .join()
                    .toUpperCase(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: scheme.secondary,
                  fontSize: size * .44,
                  height: 1.15,
                ),
              ),
            ),
          )
        : Icon(Icons.groups_rounded, color: scheme.secondary, size: size * .65);
    Widget image(String source, String? fallback) => Image(
      image: CachedNetworkImageProvider(source),
      frameBuilder: fadeImageFrame,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => fallback == null || fallback == source
          ? placeholder
          : image(fallback, null),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(
          club.custom ? club.radius : size * .28,
        ),
      ),
      child: url == null
          ? placeholder
          : image(url, club.logo(dark, compact: !compact)),
    );
  }
}
