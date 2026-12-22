/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/profile/widgets/profile_modal/profile_modal_list.dart';
import 'package:hollybike/theme/widgets/theme_button.dart';
import 'package:hollybike/ui/widgets/modal/glass_bottom_modal.dart';

import '../../../app/app_router.gr.dart';
import '../../bloc/profile_bloc/profile_bloc.dart';

import 'package:auto_route/auto_route.dart';

class ProfileModal extends StatefulWidget {
  const ProfileModal({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProfileModal(),
    );
  }

  @override
  State<ProfileModal> createState() => _ProfileModalState();
}

class _ProfileModalState extends State<ProfileModal> {
  @override
  Widget build(BuildContext context) {
    final height = min(MediaQuery.of(context).size.height * 0.86, 620.0);

    return GlassBottomModal(
      maxContentHeight: height,
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            const SizedBox(height: 12),
            const ThemePicker(),
            if (RideMap.supported) const _PreferredFuel(),
            const SizedBox(height: 12),
            const ProfileModalList(),
            const SizedBox(height: 12),
            _addAccountButton(context),
            _signOutButton(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentProfile = context.read<ProfileBloc>().currentProfile;
    final profileName = currentProfile is ProfileLoadSuccessEvent
        ? currentProfile.profile.username
        : 'Profil';

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Réglages et comptes',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: scheme.onPrimary,
                  fontVariations: const [FontVariation.weight(800)],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Connecté en tant que @$profileName',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onPrimaryContainer),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          style: IconButton.styleFrom(
            backgroundColor: scheme.onPrimary.withValues(alpha: 0.10),
            foregroundColor: scheme.onPrimary,
          ),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _signOutButton(BuildContext context) {
    final session = context.watch<AuthBloc>().state.authSession;
    return TextButton.icon(
      onPressed: session == null
          ? null
          : () => context.read<AuthBloc>().add(
              AuthSessionExpired(expiredSession: session),
            ),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.error,
      ),
      label: const Text("Se déconnecter"),
      icon: const Icon(Icons.logout_rounded, size: 18),
    );
  }

  Widget _addAccountButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () {
          context.router.push(
            LoginRoute(
              onAuthSuccess: () => context.router.maybePop(),
              canPop: true,
            ),
          );
        },
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Ajouter un compte'),
      ),
    );
  }
}

class _PreferredFuel extends StatefulWidget {
  const _PreferredFuel();
  @override
  State<_PreferredFuel> createState() => _PreferredFuelState();
}

class _PreferredFuelState extends State<_PreferredFuel> {
  late final prefs = FuelPreferences.current(context);
  late final values = prefs?.read();

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: values,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null) return const SizedBox.shrink();
      return Row(
        children: [
          Icon(
            Icons.local_gas_station_rounded,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('Filtre des stations')),
          DropdownButton<String>(
            value: fuelTypes.contains(data['fuel'])
                ? data['fuel']
                : fuelTypes.first,
            items: [
              for (final fuel in fuelTypes)
                DropdownMenuItem(value: fuel, child: Text(fuel)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => data['fuel'] = value);
              prefs?.save(data);
            },
          ),
        ],
      );
    },
  );
}
