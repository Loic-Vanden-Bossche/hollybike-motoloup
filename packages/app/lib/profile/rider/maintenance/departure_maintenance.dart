import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/trip/trip.dart' show tripDate;
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';

import '../rider_screen.dart';

import 'package:material_ui/material_ui.dart';

import '../logbook.dart';
import '../rider_service.dart';
import 'maintenance.dart';
import 'live_mileage.dart';
import 'maintenance_page.dart';

class DepartureMaintenance extends StatelessWidget {
  final EventDetails details;
  const DepartureMaintenance({super.key, required this.details});

  @override
  Widget build(BuildContext context) {
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    final owner = details.callerParticipation?.userId;
    final client = context.read<DioClient?>();
    if (session == null || owner == null || client == null) {
      return const SizedBox.shrink();
    }
    return _ActiveBike(
      key: ValueKey((session, owner, details.event.id)),
      session: session,
      client: client,
      owner: owner,
      details: details,
    );
  }
}

class _ActiveBike extends StatefulWidget {
  final SessionKey session;
  final DioClient client;
  final int owner;
  final EventDetails details;
  const _ActiveBike({
    super.key,
    required this.session,
    required this.client,
    required this.owner,
    required this.details,
  });
  @override
  State<_ActiveBike> createState() => _ActiveBikeState();
}

class _ActiveBikeState extends State<_ActiveBike> with LiveMileage {
  late final RiderService rider;
  late Future<MaintenanceBook?> request;

  @override
  void initState() {
    super.initState();
    final library = context.read<OfflineLibrary?>();
    rider = RiderService(
      widget.client,
      widget.session,
      widget.owner,
      library: library?.session == widget.session ? library : null,
    );
    watchMileage(rider);
    request = rider.maintenance();
  }

  @override
  void dispose() {
    rider.close();
    super.dispose();
  }

  void _reload() => setState(() => request = rider.maintenance());

  Future<void> _garage() async {
    await RiderEntry.open(context, owner: widget.owner, tab: RiderTab.garage);
    if (mounted) _reload();
  }

  Future<void> _open(int bike) async {
    final origin = ModalRoute.of(context);
    final session = widget.session;
    final auth = context.read<AuthBloc>();
    final nav = Navigator.of(context);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, state) => state.authSession?.key != session,
          listener: (_, _) => nav.popUntil((r) => r == origin || r.isFirst),
          child: MaintenancePage(source: rider, bike: bike),
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: request,
    builder: (_, state) => ContentReveal(
      ready: state.hasData || state.connectionState == ConnectionState.done,
      resize: true,
      child: _check(state),
    ),
  );

  Widget _check(AsyncSnapshot<MaintenanceBook?> state) {
    if (state.hasError) {
      return RideAction(
        icon: Icons.refresh_rounded,
        onTap: _reload,
        label: 'Réessayer la vérification d’entretien',
      );
    }
    final book = updatedMileage(state.data);
    if (state.connectionState == ConnectionState.waiting && book == null) {
      return RideAction(
        icon: Icons.two_wheeler_rounded,
        label: 'Mon garage',
        detail: const LinearProgressIndicator(),
        onTap: _garage,
      );
    }
    if (book == null) {
      return RideAction(
        icon: Icons.two_wheeler_rounded,
        label: 'Choisir ma moto',
        detail: const Text('Garage, autonomie et entretien'),
        onTap: _garage,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (estimateNotice case final text?) Text(text),
        MaintenanceAlert(
          book: book,
          details: widget.details,
          onTap: () => _open(book.bike),
          fallback: RideAction(
            icon: Icons.two_wheeler_rounded,
            label: book.name,
            detail: const Text('Moto active · Ouvrir le garage'),
            onTap: _garage,
          ),
        ),
      ],
    );
  }
}

class MaintenanceAlert extends StatelessWidget {
  final MaintenanceBook book;
  final EventDetails details;
  final VoidCallback onTap;
  final Widget fallback;
  const MaintenanceAlert({
    super.key,
    required this.book,
    required this.details,
    required this.onTap,
    this.fallback = const SizedBox.shrink(),
  });

  @override
  Widget build(BuildContext context) {
    final check = DepartureCheck(book, details);
    final mileage = book.entries.any((e) => !e.done && e.km != null);
    final unknown = mileage && (check.partial || book.reading == null);
    if (!unknown && check.before.isEmpty && check.during.isEmpty) {
      return fallback;
    }
    final theme = Theme.of(context), c = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.actionInk.withValues(alpha: .42)),
        ),
        color: Color.alphaBlend(
          c.actionInk.withValues(alpha: .07),
          c.primaryContainer,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Row(
                  children: [
                    Icon(Icons.build_outlined, color: c.actionInk, size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Entretien à vérifier',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                Text(
                  book.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
                for (final (label, items, meters, day) in [
                  (
                    'Avant le départ',
                    check.before,
                    book.meters,
                    tripDate(details.event.startDate),
                  ),
                  (
                    'Pendant le voyage',
                    check.during,
                    book.meters + check.distance,
                    tripDate(details.event.endDate ?? details.event.startDate),
                  ),
                ])
                  if (items.isNotEmpty) ...[
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: c.actionInk,
                      ),
                    ),
                    for (final item in items)
                      Text(
                        '${item.kind.label} · ${item.triggeredLimits(meters, day)}',
                      ),
                  ],
                if (mileage && book.reading == null)
                  const Text(
                    'Renseignez le compteur réel. Seuls les trajets enregistrés sont comptés.',
                  ),
                if (mileage && check.partial)
                  const Text(
                    'Distance incomplète. Les étapes sans kilométrage ne sont pas incluses.',
                  )
                else if (mileage && book.reading != null)
                  Text(
                    'Retour estimé à ${kilometers(book.meters + check.distance)} après ${kilometers(check.distance)}.',
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ouvrir mon carnet',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.secondary,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: c.secondary),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
