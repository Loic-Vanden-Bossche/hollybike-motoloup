import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';
import 'package:intl/intl.dart';

import 'library.dart';
import '../solo/solo_page.dart';
import 'offline_page.dart';

/// Start recovery independently of the profile and events HTTP requests.
class OfflineScope extends StatefulWidget {
  final Widget child;
  const OfflineScope({super.key, required this.child});
  @override
  State<OfflineScope> createState() => _OfflineScopeState();
}

class _OfflineScopeState extends State<OfflineScope>
    with WidgetsBindingObserver {
  OfflineLibrary? _library;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open(context.read<AuthBloc>().state.authSession?.key);
  }

  void _open(SessionKey? session) {
    _library?.dispose();
    final events = context.read<EventRepository>();
    _library = session == null
        ? null
        : OfflineLibrary.forUser(
            context.read<DioClient>(),
            session,
            context.read<MyPositionBloc>().locationFacade,
            onSent: (event) async {
              await events.fetchEventDetails(event);
            },
          );
    _library?.restore();
    if (session != null) {
      final profile = context
          .read<ProfileBloc>()
          .profileRepository
          .profiles[session];
      if (profile != null) _library?.bindProfile(profile.id);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _library?.reloadLive();
      _library?.sync();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _library?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (a, b) => a.authSession?.key != b.authSession?.key,
    listener: (_, state) => setState(() => _open(state.authSession?.key)),
    child: ListenableProvider<OfflineLibrary?>.value(
      value: _library,
      child: BlocListener<MyPositionBloc, MyPositionState>(
        listenWhen: (a, b) =>
            a.isRunning != b.isRunning || b is MyPositionFailure,
        listener: (_, state) => _library?.reloadLive(),
        child: BlocListener<ProfileBloc, ProfileState>(
          listener: (_, state) {
            final lib = _library;
            if (lib == null || lib.personalOwner != null) return;
            final current = state.profilesLoad
                .whereType<ProfileLoadSuccessEvent>()
                .where((p) => p.session.key == lib.session)
                .firstOrNull;
            if (current != null) lib.bindProfile(current.profile.id);
          },
          child: widget.child,
        ),
      ),
    ),
  );
}

Future<bool> finishJournal(
  BuildContext context,
  int event,
  int? step, {
  bool show = true,
}) async {
  final library = context.read<OfflineLibrary?>();
  final journal = library?.journal(event, step);
  if (library == null || journal == null) return false;
  final gps = context.read<MyPositionBloc>();
  if (journal.shared && gps.state.isRunning && gps.state.eventId == event) {
    final stopped = gps.stream.firstWhere((s) => !s.isRunning);
    gps.add(DisableSendPositions());
    try {
      await stopped.timeout(const Duration(seconds: 8));
    } catch (_) {
      if (context.mounted) openOffline(context, library, event);
      return true;
    }
  }
  await library.finish(journal);
  if (show && context.mounted && !library.closed) {
    openOffline(context, library, event);
  }
  return true;
}

void openOffline(
  BuildContext context,
  OfflineLibrary library, [
  int? event,
  String? day,
]) {
  final nav = Navigator.of(context);
  final origin = ModalRoute.of(context);
  nav.push(
    MaterialPageRoute<void>(
      builder: (_) => BlocListener<AuthBloc, AuthState>(
        listenWhen: (a, b) => a.authSession?.key != b.authSession?.key,
        listener: (_, state) {
          if (origin?.isActive == true) {
            nav.popUntil((r) => r == origin);
          } else {
            nav.popUntil((r) => r.isFirst);
          }
        },
        child: event == null
            ? DownloadsPage(library: library)
            : OfflinePage(library: library, event: event, day: day),
      ),
    ),
  );
}

class OfflineLink extends StatelessWidget {
  final int event;
  final EventDetails? details;
  const OfflineLink({super.key, required this.event, this.details});
  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    if (library == null) return const SizedBox.shrink();
    final pack = library.packs[event];
    final busy = library.downloading == event && library.downloadingDay == null;
    final stale =
        pack != null &&
        (library.outdatedTrip(pack) || details != null && pack.stale(details!));
    final saved = pack == null
        ? ''
        : DateFormat('dd/MM · HH:mm').format(pack.saved);
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        child: ListTile(
          leading: Icon(
            pack == null
                ? Icons.download_for_offline_outlined
                : Icons.offline_pin_outlined,
            color: c.secondary,
          ),
          title: Text(
            busy
                ? library.task
                : pack == null
                ? 'Télécharger la balade'
                : stale
                ? 'Actualiser la balade'
                : 'Balade hors connexion',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          subtitle: busy
              ? LinearProgressIndicator(value: library.progress)
              : Text(
                  pack == null
                      ? 'Carte, étapes, groupe et stations'
                      : stale
                      ? 'Sortie modifiée · Copie du $saved'
                      : pack.complete
                      ? 'Sur ce téléphone · $saved'
                      : 'Copie partielle · $saved',
                ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openOffline(context, library, event),
        ),
      ),
    );
  }
}

class OfflineShortcut extends StatelessWidget {
  const OfflineShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.watch<OfflineLibrary?>();
    if (l == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: IconButton.filledTonal(
        tooltip: 'Balades hors connexion',
        onPressed: () => openOffline(context, l),
        icon: Badge(
          isLabelVisible: l.recordings.isNotEmpty || l.downloading != null,
          child: Icon(
            l.active == null
                ? Icons.download_for_offline_outlined
                : Icons.gps_fixed,
          ),
        ),
      ),
    );
  }
}

class ResumeRideBar extends StatelessWidget {
  const ResumeRideBar({super.key});
  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    if (library == null || !library.ready) return const SizedBox.shrink();
    final gps = context.select<MyPositionBloc, int?>(
      (b) => b.state.isRunning ? b.state.eventId : null,
    );
    if (gps == null &&
        library.personal != null &&
        (library.active == null || library.active!.isPersonal)) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SoloEntry(compact: true),
      );
    }
    final log =
        library.active ??
        library.recordings
            .where((r) => !r.pending && (gps == null || r.event == gps))
            .firstOrNull ??
        library.recordings.firstOrNull;
    final id = gps ?? log?.event;
    if (id == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final title = gps != null
        ? 'Reprendre Ride'
        : library.active != null
        ? 'GPS en cours'
        : log!.pending
        ? 'À synchroniser'
        : 'Reprendre le trajet';
    final name = log?.event == id ? log!.name : library.packs[id]?.title;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => gps == null
              ? openOffline(context, library, id)
              : TrackingNavIntent.resume(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              spacing: 10,
              children: [
                Icon(
                  gps != null ? Icons.two_wheeler : Icons.route,
                  color: colors.secondary,
                ),
                Expanded(
                  child: Text(
                    name == null ? title : '$title · $name',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.secondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
