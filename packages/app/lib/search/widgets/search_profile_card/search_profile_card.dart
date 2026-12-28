/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:ui';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/shared/widgets/profile_pictures/profile_picture.dart';
import 'package:hollybike/user/types/minimal_user.dart';

import '../../../app/app_router.gr.dart';

class SearchProfileCard extends StatelessWidget {
  final MinimalUser profile;

  const SearchProfileCard({super.key, required this.profile});

  static double cardWidth(BuildContext context) =>
      28 + 10 * MediaQuery.textScalerOf(context).scale(14);

  static double cardHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return 102 + 2.7 * scaler.scale(14) + 1.4 * scaler.scale(12);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: cardWidth(context),

      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: scheme.primaryContainer.withValues(alpha: 0.60),
              border: Border.all(
                color: scheme.onPrimary.withValues(alpha: 0.10),
                width: 1,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _handleCardTap(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.secondary.withValues(alpha: 0.50),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.secondary.withValues(alpha: 0.20),
                              blurRadius: 12,
                              spreadRadius: 0,
                            ),
                          ],
                        ),
                        child: ProfilePicture(user: profile, size: 48),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        profile.username,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.onPrimary.withValues(alpha: 0.90),
                          fontSize: 14,
                          height: 1.25,
                          fontVariations: const [FontVariation.weight(700)],
                        ),
                      ),
                      if (profile.role?.trim() case final role?
                          when role.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 12,
                            height: 1.25,
                            fontVariations: const [FontVariation.weight(500)],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _handleCardTap(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.router.push(ProfileRoute(urlId: '${profile.id}'));
  }
}
