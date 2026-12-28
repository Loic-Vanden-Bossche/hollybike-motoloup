/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/association/club_studio.dart';

import 'package:hollybike/theme/spacing.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final topPadding = MediaQuery.of(context).padding.top;
    final club = ClubScope.customOf(context);

    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(club?.radius ?? 28),
      ),
      child: Stack(
        children: [
          if (club != null)
            Positioned.fill(child: ColoredBox(color: scheme.primaryContainer))
          else
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primary.withValues(alpha: 0.70),
                      scheme.primary.withValues(alpha: 0.52),
                    ],
                  ),
                ),
              ),
            ),

          if (association?.cover case final url?)
            Positioned.fill(
              child: Opacity(
                opacity: .23,
                child: Image.network(
                  url,
                  frameBuilder: fadeImageFrame,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),

          if (club == null) ...[
            // Teal blob — top-left
            Positioned(
              top: -50,
              left: -35,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.secondary.withValues(alpha: 0.22),
                    ),
                  ),
                ),
              ),
            ),

            // Tertiary blob — bottom-right
            Positioned(
              bottom: -35,
              right: -25,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                  child: Container(
                    width: 165,
                    height: 165,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.tertiary.withValues(alpha: 0.16),
                    ),
                  ),
                ),
              ),
            ),
          ],
          // Content layer
          BackdropFilter(
            enabled: club == null,
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                RideSpacing.inset,
                topPadding + RideSpacing.gap,
                RideSpacing.inset,
                RideSpacing.section,
              ),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.onPrimary.withValues(alpha: 0.10),
                    width: 1,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Nav row ───────────────────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      onBack != null
                          ? _NavButton(
                              icon: Icons.arrow_back_rounded,
                              onTap: onBack!,
                              scheme: scheme,
                            )
                          : const SizedBox(width: 36),
                      const Spacer(),
                      if (canShareLink(context)) ...[
                        _NavButton(
                          icon: Icons.share_outlined,
                          onTap: () => shareLink(
                            context,
                            Uri.https(HollyLink.site, '/users/${profile.id}'),
                          ),
                          scheme: scheme,
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (onSettings != null)
                        _NavButton(
                          icon: Icons.settings_rounded,
                          onTap: onSettings!,
                          scheme: scheme,
                        )
                      else if (!canEdit)
                        GlassPopupMenuButton<ReportAction>(
                          tooltip: 'Actions du profil',
                          padding: EdgeInsets.zero,
                          icon: const GlassPopupMenuTriggerIcon(
                            icon: Icons.more_vert_rounded,
                            iconSize: 20,
                            padding: EdgeInsets.all(13),
                          ),
                          itemBuilder: (context) => [
                            ReportAction.profile.menuItem(
                              context,
                              ReportAction.profile,
                            ),
                          ],
                          onSelected: (action) => action.show(
                            context,
                            profile.id,
                            targetLabel: profile.username,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // ── Avatar with teal glow ring ────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: scheme.secondary.withValues(alpha: 0.55),
                        width: 2,
                      ),
                      boxShadow: club != null
                          ? null
                          : [
                              BoxShadow(
                                color: scheme.secondary.withValues(alpha: 0.22),
                                blurRadius: 22,
                                spreadRadius: 2,
                              ),
                            ],
                    ),
                    child: ProfilePicture(user: profile, size: 80),
                  ),
                  const SizedBox(height: 12),

                  // ── Username ──────────────────────────────────────────────
                  Hero(
                    tag: "user-${profile.id}-username",
                    child: Material(
                      color: Colors.transparent,
                      child: Text(
                        profile.username,
                        style: club?.roadbook == true
                            ? Theme.of(context).textTheme.titleLarge
                            : TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 20,
                                fontVariations: const [
                                  FontVariation.weight(750),
                                ],
                              ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),

                  // ── Association + role chip ───────────────────────────────
                  if (association != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ClubStudio.open(context),
                      style: TextButton.styleFrom(
                        backgroundColor: scheme.primaryContainer.withValues(
                          alpha: .85,
                        ),
                        shape: club == null
                            ? const StadiumBorder()
                            : RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  club.radius,
                                ),
                              ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClubLogo(association!, size: 26),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${association!.name}  ·  ${profile.role ?? "Membre"}',
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onPrimary,
                                fontSize: 13,
                                fontVariations: const [
                                  FontVariation.weight(600),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, size: 18),
                        ],
                      ),
                    ),
                  ],

                  // ── Email (isMe only) ─────────────────────────────────────
                  if (email != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.email_outlined,
                          size: 12,
                          color: scheme.onPrimary.withValues(alpha: 0.38),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            email!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: scheme.onPrimary.withValues(alpha: 0.72),
                              fontSize: 12,
                              fontVariations: const [FontVariation.weight(500)],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  // ── Edit button (isMe) ────────────────────────────────────
                  if (canEdit) ...[
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: () =>
                          context.router.push(const EditProfileRoute()),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.secondary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(
                            club?.radius ?? 50,
                          ),
                          border: Border.all(
                            color: scheme.secondary.withValues(alpha: 0.40),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              size: 13,
                              color: scheme.secondary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Modifier le profil',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.secondary,
                                  fontSize: 12,
                                  fontVariations: const [
                                    FontVariation.weight(650),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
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
