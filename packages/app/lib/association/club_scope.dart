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
    final url = club.logo(scheme.brightness == Brightness.dark);
    final placeholder = Icon(
      Icons.groups_rounded,
      color: scheme.secondary,
      size: size * .65,
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * .28),
      ),
      child: url == null
          ? placeholder
          : Image(
              image: CachedNetworkImageProvider(url),
              frameBuilder: fadeImageFrame,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
