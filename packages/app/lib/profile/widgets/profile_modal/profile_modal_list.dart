/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/widgets/event_loading_profile_picture.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/profile_repository.dart';
import '../../types/profile.dart';

class ProfileModalList extends StatefulWidget {
  const ProfileModalList({
    super.key,
    required this.current,
    required this.pending,
    required this.onSwitch,
  });

  final AuthSession? current;
  final SessionKey? pending;
  final ValueChanged<AuthSession> onSwitch;

  @override
  State<ProfileModalList> createState() => _ProfileModalListState();
}

class _ProfileModalListState extends State<ProfileModalList> {
  late Future<List<AuthSession>> _sessions = context
      .read<AuthPersistence>()
      .sessions;
  final _profiles = <SessionKey, Future<Profile>>{};

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _sessions,
    builder: (context, snapshot) => ContentReveal(
      ready: snapshot.connectionState == ConnectionState.done,
      resize: true,
      child: _accounts(snapshot),
    ),
  );

  Widget _accounts(AsyncSnapshot<List<AuthSession>> snapshot) {
    if (snapshot.hasError) {
      return TextButton.icon(
        onPressed: () => setState(() {
          _sessions = context.read<AuthPersistence>().sessions;
        }),
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Recharger les comptes'),
      );
    }
    final others = {
      for (final session in snapshot.data ?? const <AuthSession>[])
        if (session.key != widget.current?.key) session.key: session,
    };
    if (others.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Changer de compte',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        for (final session in others.values)
          FutureBuilder(
            key: ValueKey(session.key),
            future: _profiles.putIfAbsent(
              session.key,
              () => Future.sync(
                () => context.read<ProfileRepository>().getProfile(session),
              ),
            ),
            builder: (context, snapshot) => ProfileAccountTile(
              session: session,
              profile: snapshot.data,
              showHost: session.host != widget.current?.host,
              switching: session.key == widget.pending,
              onTap: widget.pending == null
                  ? () => widget.onSwitch(session)
                  : null,
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class ProfileAccountTile extends StatelessWidget {
  const ProfileAccountTile({
    super.key,
    required this.session,
    required this.profile,
    required this.onTap,
    this.current = false,
    this.switching = false,
    this.showHost = false,
  });

  final AuthSession session;
  final Profile? profile;
  final VoidCallback? onTap;
  final bool current;
  final bool switching;
  final bool showHost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final host = Uri.tryParse(session.host)?.host ?? '';
    final email = profile?.email ?? session.email;
    final name =
        profile?.username ?? (current ? 'Mon compte' : 'Compte enregistré');
    final details = [
      if (email.isNotEmpty) email,
      if ((profile == null || showHost) && host.isNotEmpty) host,
    ];
    final action = current ? 'Modifier le profil' : 'Changer de compte';
    final lines = [
      for (final detail in details)
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onPrimaryContainer,
          ),
        ),
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          if (current) const Positioned.fill(child: RideBackdrop()),
          Material(
            color: Colors.transparent,
            child: Semantics(
              button: onTap != null,
              hint: onTap == null ? null : action,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: current
                      ? const EdgeInsets.all(14)
                      : const EdgeInsets.symmetric(vertical: 10),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stacked =
                          constraints.maxWidth <
                          286 * MediaQuery.textScalerOf(context).scale(12) / 12;
                      final row = _identity(theme, name, stacked ? [] : lines);
                      if (!stacked || lines.isEmpty) return row;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [row, const SizedBox(height: 6), ...lines],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identity(ThemeData theme, String name, List<Widget> details) {
    final scheme = theme.colorScheme;
    return Row(
      children: [
        _avatar(scheme),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: current
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.titleSmall,
              ),
              if (profile case final user?)
                Text(
                  current
                      ? '${user.association.name} · ${user.role ?? 'Membre'}'
                      : user.association.name,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.secondary,
                  ),
                ),
              ...details,
            ],
          ),
        ),
        if (!current || profile != null) ...[
          const SizedBox(width: 8),
          Icon(
            switching
                ? Icons.hourglass_top_rounded
                : current
                ? Icons.edit_outlined
                : Icons.swap_horiz_rounded,
            size: current ? 20 : 24,
            color: scheme.secondary,
          ),
        ],
      ],
    );
  }

  Widget _avatar(ColorScheme scheme) {
    final avatar = UserProfilePicture(
      radius: current ? 26 : 20,
      url: profile?.profilePicture,
      profilePictureKey: profile?.profilePictureKey,
    );
    if (!current) return avatar;
    return Stack(
      children: [
        CircleAvatar(
          backgroundColor: scheme.secondary,
          radius: 28,
          child: avatar,
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: CircleAvatar(
            radius: 10,
            backgroundColor: scheme.secondary,
            child: Icon(
              Icons.check_rounded,
              size: 16,
              color: scheme.onSecondary,
              semanticLabel: 'Compte actif',
            ),
          ),
        ),
      ],
    );
  }
}
