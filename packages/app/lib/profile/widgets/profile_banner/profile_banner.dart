/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/club_studio.dart';

import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/shared/widgets/report_action.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/app/app_router.gr.dart';
import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/app/share_link.dart';
import 'package:hollybike/association/types/association.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture.dart';
import 'package:hollybike/user/types/minimal_user.dart';

class ProfileBanner extends StatelessWidget {
  final MinimalUser profile;
  final Association? association;
  final String? email;
  final bool canEdit;
  final VoidCallback? onBack;
  final VoidCallback? onSettings;

  const ProfileBanner({
    super.key,
    required this.profile,
    this.association,
    this.email,
    this.canEdit = false,
    this.onBack,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ProfileBannerSurface(
      cover: association?.cover,
      onBack: onBack,
      onSettings: onSettings,
      share: canShareLink(context)
          ? () => shareLink(
              context,
              Uri.https(HollyLink.site, '/users/${profile.id}'),
            )
          : null,
      actions: onSettings == null && !canEdit
          ? GlassPopupMenuButton<ReportAction>(
              tooltip: 'Actions du profil',
              padding: EdgeInsets.zero,
              icon: const GlassPopupMenuTriggerIcon(
                icon: Icons.more_vert_rounded,
                iconSize: 20,
                padding: EdgeInsets.all(13),
              ),
              itemBuilder: (context) => [
                ReportAction.profile.menuItem(context, ReportAction.profile),
              ],
              onSelected: (action) => action.show(
                context,
                profile.id,
                targetLabel: profile.username,
              ),
            )
          : null,
      avatar: ProfilePicture(user: profile, size: 80),
      children: [
        Hero(
          tag: 'user-${profile.id}-username',
          child: Material(
            color: Colors.transparent,
            child: Semantics(
              header: true,
              child: Text(
                profile.username,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: scheme.onPrimary,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        if (email case final address? when address.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            address,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onPrimaryContainer,
              fontSize: 13,
            ),
          ),
        ],
        if (association case final club?) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => ClubStudio.open(context),
            style: TextButton.styleFrom(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                ClubLogo(club, size: 28),
                Flexible(
                  child: Text(
                    '${club.name} · ${profile.role ?? 'Membre'}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: scheme.secondary,
                ),
              ],
            ),
          ),
        ],
        if (canEdit) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.router.push(const EditProfileRoute()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: scheme.secondaryContainer,
              foregroundColor: scheme.onSecondaryContainer,
              side: BorderSide(color: scheme.secondary.withValues(alpha: .42)),
            ),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text(
              'Modifier le profil',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}

/// Keep navigation and identity in the same place while the profile loads.
class ProfileBannerSurface extends StatelessWidget {
  const ProfileBannerSurface({
    super.key,
    required this.avatar,
    required this.children,
    this.cover,
    this.onBack,
    this.onSettings,
    this.share,
    this.actions,
  });
  final Widget avatar;
  final List<Widget> children;
  final String? cover;
  final VoidCallback? onBack, onSettings, share;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final navigation = Row(
      children: [
        if (onBack case final back?)
          _NavButton(
            icon: Icons.arrow_back_rounded,
            onTap: back,
            scheme: scheme,
          ),
        const Spacer(),
        if (share case final send?) ...[
          _NavButton(icon: Icons.share_outlined, onTap: send, scheme: scheme),
          const SizedBox(width: 8),
        ],
        if (onSettings case final settings?)
          _NavButton(
            icon: Icons.settings_rounded,
            onTap: settings,
            scheme: scheme,
          )
        else
          ?actions,
      ],
    );
    final portrait = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: scheme.secondary.withValues(alpha: .62),
          width: 2,
        ),
        color: scheme.primaryContainer,
      ),
      child: avatar,
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Stack(
        children: [
          const Positioned.fill(child: RideBackdrop()),
          if (cover case final url?)
            Positioned.fill(
              child: Opacity(
                opacity: .12,
                child: Image.network(
                  url,
                  fit: BoxFit.cover,
                  frameBuilder: fadeImageFrame,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          SafeArea(
            bottom: false,
            minimum: const EdgeInsets.symmetric(horizontal: RideSpacing.inset),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: RideSpacing.inset,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LayoutBuilder(
                        builder: (_, box) {
                          // Two 48 dp actions and an 8 dp gap can flank the
                          // centered avatar only when both sides have room.
                          final minWidth = share == null ? 202 : 314;
                          if (box.maxWidth < minWidth) {
                            return Column(children: [navigation, portrait]);
                          }
                          return Stack(
                            alignment: Alignment.center,
                            children: [navigation, portrait],
                          );
                        },
                      ),
                      const SizedBox(height: RideSpacing.gap),
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final ColorScheme scheme;

  const _NavButton({
    required this.icon,
    required this.onTap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: switch (icon) {
        Icons.settings_rounded => 'Paramètres',
        Icons.share_outlined => 'Partager le profil',
        _ => 'Retour',
      },
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: scheme.onPrimary,
        backgroundColor: scheme.primaryContainer.withValues(alpha: .92),
        side: BorderSide(color: scheme.onPrimary.withValues(alpha: .13)),
      ),
      icon: Icon(icon, size: 20),
    );
  }
}
