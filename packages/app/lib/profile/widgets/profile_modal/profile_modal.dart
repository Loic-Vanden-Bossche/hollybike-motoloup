/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/event/member/calendar.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/notification/inbox_bell.dart' show showInbox;
import 'package:hollybike/theme/widgets/theme_button.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/offline/ride_pause.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_router.gr.dart';
import '../../bloc/profile_bloc/profile_bloc.dart';
import 'profile_modal_list.dart';

enum _Destination { edit, notifications, add, season, calendar }

class ProfileModal extends StatefulWidget {
  const ProfileModal({super.key});

  static Future<void> show(BuildContext context) async {
    final session = context.read<AuthBloc>().state.authSession?.key;
    final destination = await showModalBottomSheet<_Destination>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x99061118),
      builder: (_) => const ProfileModal(),
    );
    if (!context.mounted ||
        destination == null ||
        context.read<AuthBloc>().state.authSession?.key != session) {
      return;
    }

    switch (destination) {
      case _Destination.edit:
        await context.router.push(const EditProfileRoute());
      case _Destination.season:
        await MembershipPage.open(context);
      case _Destination.calendar:
        await SubscriptionPage.open(context);
      case _Destination.notifications:
        await showInbox(context);
      case _Destination.add:
        await context.router.push(
          LoginRoute(canPop: true, onAuthSuccess: () {}),
        );
    }
  }

  @override
  State<ProfileModal> createState() => _ProfileModalState();
}

class _ProfileModalState extends State<ProfileModal> {
  // Keep the outgoing sheet on its original account throughout dismissal.
  late final _session = context.read<AuthBloc>().state.authSession;
  SessionKey? _pending;
  String? _error;
  RidePause? _paused;

  Future<void> _submit(AuthSession session, {String? signOut}) async {
    if (_pending != null ||
        context.read<AuthBloc>().state.authSession?.key != _session?.key) {
      return;
    }
    setState(() {
      _pending = session.key;
      _error = null;
    });
    AuthSession? successor;
    if (signOut != null) {
      try {
        final accounts = await context.read<AuthPersistence>().sessions;
        successor = accounts
            .where((account) => account.key != session.key)
            .firstOrNull;
      } catch (_) {
        if (mounted) {
          setState(() {
            _pending = null;
            _error = 'Comptes indisponibles. Réessayez.';
          });
        }
        return;
      }
    }
    if (!mounted ||
        context.read<AuthBloc>().state.authSession?.key != _session?.key) {
      return;
    }
    _paused = RidePause.capture(context);
    var quitAll = false;
    final allowed = await prepareSessionChange(
      context,
      signOut: signOut,
      successor: successor,
      onQuitAll: (all) => quitAll = all,
    );
    if (!mounted) return;
    if (!allowed ||
        context.read<AuthBloc>().state.authSession?.key != _session?.key) {
      setState(() => _pending = null);
      return;
    }
    context.read<AuthBloc>().add(
      signOut == null
          ? AuthChangeCurrentSession(newCurrentSession: session)
          : AuthSessionExpired(
              expiredSession: session,
              successor: successor?.key,
              quitAll: quitAll,
            ),
    );
  }

  Future<void> _signOut(AuthSession session, String name) async {
    final account = name.isEmpty ? 'ce compte' : 'le compte $name';
    await _submit(session, signOut: account);
  }

  void _onAuth(BuildContext context, AuthState state) {
    if (state is AuthFailure && _pending != null) {
      _paused?.offerRecovery(context, state.message);
      setState(() {
        _pending = null;
        _error = state.message;
      });
    } else if (state is AuthConnected || state is AuthDisconnected) {
      final sheet = ModalRoute.of(context);
      if (sheet is! ModalBottomSheetRoute || !sheet.isActive) return;
      if (sheet.isCurrent) {
        Navigator.pop(context);
      } else {
        // A dialog or the login route may already be above the sheet.
        Navigator.of(context).removeRoute(sheet);
      }
    }
  }

  VoidCallback? _open(_Destination destination) =>
      _pending == null ? () => Navigator.pop(context, destination) : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = _session;
    final load = session == null
        ? null
        : context.watch<ProfileBloc>().currentProfile;
    final profile =
        load is ProfileLoadSuccessEvent && load.session.key == session?.key
        ? load.profile
        : null;
    final fuel =
        profile != null &&
            RideMap.supported &&
            context.read<AuthBloc>().state.authSession?.key == session?.key
        ? FuelPreferences.current(context)
        : null;

    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, next) =>
          next is AuthFailure ||
          previous.authSession?.key != next.authSession?.key,
      listener: _onAuth,
      child: _SettingsSheet(
        error: _error,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (session != null) ...[
              ContentReveal(
                ready: profile != null,
                resize: true,
                child: ProfileAccountTile(
                  current: true,
                  session: session,
                  profile: profile,
                  onTap: profile == null ? null : _open(_Destination.edit),
                ),
              ),
              const SizedBox(height: 22),
            ],
            Text('Apparence', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            const ThemePicker(showLabels: true),
            if (session != null) ...[
              const SizedBox(height: 16),
              ContentReveal(
                ready: fuel != null,
                resize: true,
                child: fuel == null
                    ? const SizedBox.shrink()
                    : _PreferredFuel(
                        key: ValueKey(fuel.key),
                        prefs: fuel,
                        enabled: _pending == null,
                      ),
              ),
              if (context.read<DioClient?>() != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _open(_Destination.season),
                  child: const _PreferenceRow(
                    icon: Icons.badge_outlined,
                    label: 'Mon adhésion',
                    description: 'Sections et échéance',
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _open(_Destination.calendar),
                  child: const _PreferenceRow(
                    icon: Icons.event_repeat_rounded,
                    label: 'Synchroniser mon agenda',
                    description: 'Mes abonnements privés',
                  ),
                ),
              ],
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _open(_Destination.notifications),
                child: const _PreferenceRow(
                  icon: Icons.notifications_none_rounded,
                  label: 'Notifications',
                  description: 'Historique et réglages',
                ),
              ),
            ],
            Divider(
              height: 32,
              color: scheme.outlineVariant.withValues(alpha: .5),
            ),
            ProfileModalList(
              current: session,
              pending: _pending,
              onSwitch: _submit,
            ),
            TextButton.icon(
              onPressed: _open(_Destination.add),
              style: TextButton.styleFrom(
                backgroundColor: scheme.secondaryContainer,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text(
                'Ajouter un compte',
                textAlign: TextAlign.center,
              ),
            ),
            if (session != null) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: _pending == null
                    ? () =>
                          _signOut(session, profile?.username ?? session.email)
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.error,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: Icon(
                  _pending == session.key
                      ? Icons.hourglass_top_rounded
                      : Icons.logout_rounded,
                  size: 18,
                ),
                label: const Text(
                  'Se déconnecter',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.child, this.error});
  final Widget child;
  final String? error;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primaryContainer,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Header(),
          if (error case final message?)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: child,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Réglages et comptes',
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 20),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PreferenceRow extends StatelessWidget {
  const _PreferenceRow({
    required this.icon,
    required this.label,
    required this.description,
    this.value,
  });

  final IconData icon;
  final String label;
  final String description;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: scheme.primary,
            child: Icon(icon, size: 22, color: scheme.secondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          if (value != null)
            ContentReveal(
              revision: value,
              child: Text(
                value!,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.secondary,
                ),
              ),
            ),
          Icon(
            value == null
                ? Icons.chevron_right_rounded
                : Icons.expand_more_rounded,
            color: scheme.onPrimaryContainer,
          ),
        ],
      ),
    );
  }
}

class _PreferredFuel extends StatefulWidget {
  const _PreferredFuel({super.key, required this.prefs, required this.enabled});

  final bool enabled;

  final FuelPreferences prefs;

  @override
  State<_PreferredFuel> createState() => _PreferredFuelState();
}

class _PreferredFuelState extends State<_PreferredFuel> {
  late final _values = widget.prefs.read();
  String? _selected;
  bool _saving = false;
  bool _failed = false;

  Future<void> _save(String fuel) async {
    final prefs = widget.prefs;
    setState(() => _saving = true);
    var saved = false;
    try {
      final values = await prefs.read();
      saved = await prefs.save({...values, 'fuel': fuel});
    } catch (_) {
      // Keep the last confirmed choice visible.
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = !saved;
      if (saved) _selected = fuel;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _values,
    builder: (context, snapshot) {
      final stored = snapshot.data?['fuel'];
      final selected =
          _selected ??
          (fuelTypes.contains(stored) ? stored as String : fuelTypes.first);
      return LayoutBuilder(
        builder: (context, constraints) => PopupMenuButton<String>(
          offset: Offset(constraints.maxWidth - 168, 0),
          tooltip: 'Choisir le carburant',
          enabled:
              widget.enabled &&
              !_saving &&
              snapshot.connectionState == ConnectionState.done,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          constraints: const BoxConstraints(minWidth: 168),
          elevation: 3,
          shadowColor: Colors.black26,
          initialValue: selected,
          onSelected: _save,
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
          itemBuilder: (_) => [
            for (final fuel in fuelTypes)
              CheckedPopupMenuItem(
                value: fuel,
                checked: selected == fuel,
                child: Text(fuel),
              ),
          ],
          child: _PreferenceRow(
            icon: Icons.local_gas_station_outlined,
            label: 'Carburant',
            description: _failed
                ? 'Échec de l’enregistrement'
                : 'Filtre des stations',
            value: snapshot.hasData || _selected != null ? selected : '–',
          ),
        ),
      );
    },
  );
}
