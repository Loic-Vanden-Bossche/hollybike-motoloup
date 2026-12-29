import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_state.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/positions/background/tracking_nav_intent.dart';
import 'package:hollybike/positions/background/ride_service.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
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
    if (!await gps.stopSharing(event)) {
      if (show && context.mounted && !library.closed) {
        openOffline(context, library, event);
      }
      return true;
    }
  }
  if (library.closed || library.journal(event, step) != journal) return true;
  await library.finish(journal);
  if (show && context.mounted && !library.closed) {
    openOffline(context, library, event);
  }
  return true;
}

/// The local card is only valid for a live journal in the current UI session.
/// A delayed tap or dialog must never pause or finish a replacement ride.
Future<void> openRecordingNotification(
  BuildContext context,
  LocalRecordingTap tap,
) async {
  final library = context.read<OfflineLibrary?>();
  if (library != null && library.active == null) await library.initialized;
  if (!context.mounted) return;
  final log = library?.active;
  if (library == null || log == null) return;
  bool current() =>
      RideService.ownsRecording(tap.id) &&
      !library.closed &&
      library.active == log &&
      library.session == context.read<AuthBloc>().state.authSession?.key;
  if (!current()) return;
  final solo = log.isPersonal ? library.personal : null;
  if (log.isPersonal && solo?.journal != log) return;
  if (!tap.change) {
    if (solo != null) {
      await openPersonal(context, ride: solo);
    } else {
      await openOffline(context, library, log.event);
    }
    return;
  }
  bool ready() {
    final last = log.fixes.lastOrNull;
    return !library.starting &&
        (solo != null || log.fixes.length >= 2) &&
        last != null &&
        last[4] <= 500 &&
        last[5] >= 0 &&
        last[5] * .036 <= 5 &&
        (DateTime.now().millisecondsSinceEpoch - last[0]).abs() < 20000;
  }

  if (!ready()) return;
  final accepted = await showGlassConfirmationDialog(
    context: context,
    title: solo != null
        ? 'Mettre la balade en pause ?'
        : 'Terminer le trajet ?',
    message: solo != null
        ? 'Le GPS s’arrêtera. Vous pourrez reprendre cette balade sur ce téléphone.'
        : 'HollyBike synchronisera le tracé avec votre compte et cette sortie dès que la connexion sera disponible.',
    confirmLabel: solo != null ? 'Mettre en pause' : 'Terminer',
  );
  if (accepted != true || !context.mounted || !current()) return;
  if (!ready()) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('Action disponible à l’arrêt avec un signal GPS récent.'),
      ),
    );
    return;
  }
  if (solo != null) {
    await library.pausePersonal(solo);
  } else {
    await library.finish(log);
  }
}

Future<void> openOffline(
  BuildContext context,
  OfflineLibrary library, [
  int? event,
  String? day,
]) async {
  final nav = Navigator.of(context);
  final origin = ModalRoute.of(context);
  await nav.push(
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
    final days = library.dayPacks.keys.where((key) => key.$1 == event);
    final busy = library.downloading == event && library.downloadingDay == null;
    final stale =
        pack != null &&
        (library.outdatedTrip(pack) || details != null && pack.stale(details!));
    final saved = pack == null
        ? ''
        : DateFormat('dd/MM · HH:mm').format(pack.saved);
    final whole = RideAction(
      icon: pack == null
          ? Icons.download_for_offline_outlined
          : Icons.offline_pin_outlined,
      label: busy
          ? library.task
          : pack == null
          ? 'Télécharger la sortie'
          : stale
          ? 'Actualiser la sortie'
          : 'Sortie hors connexion',
      detail: busy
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
      onTap: () => openOffline(context, library, event),
    );
    if (pack != null || days.isEmpty) return whole;
    // A saved day is useful offline but does not cover the whole trip.
    final day = days.length == 1 ? days.first.$2 : null;
    final copies = RideAction(
      icon: Icons.offline_pin_outlined,
      label: day == null
          ? '${days.length} journées sur ce téléphone'
          : '1 journée sur ce téléphone',
      detail: Text(
        day == null
            ? 'Voir les téléchargements'
            : library.dayPacks[days.first]!.title,
      ),
      onTap: () =>
          openOffline(context, library, day == null ? null : event, day),
    );
    if (details == null) return copies;
    return Column(children: [copies, whole]);
  }
}

class OfflineShortcut extends StatelessWidget {
  const OfflineShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final l = context.watch<OfflineLibrary?>();
    if (l == null) return const SizedBox();
    return SizedBox.square(
      dimension: 48,
      child: IconButton.filledTonal(
        tooltip: 'Sorties hors connexion',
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
    final session = context.select<AuthBloc?, SessionKey?>(
      (auth) => auth?.state.authSession?.key,
    );
    if (library == null ||
        library.closed ||
        !library.ready ||
        library.session != session) {
      return const SizedBox.shrink();
    }
    final liveEvent = context.select<MyPositionBloc, int?>(
      (b) => b.state.isRunning ? b.state.eventId : null,
    );
    // A previous account's Android service can still be releasing its owner.
    final gps = liveEvent != null && library.sharedDraft(liveEvent) != null
        ? liveEvent
        : null;
    final paused = library.pausedClub;
    if (gps == null &&
        (paused == null || library.active?.isPersonal == true) &&
        library.personal != null &&
        (library.active == null || library.active!.isPersonal)) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: RideActions(children: [SoloEntry()]),
      );
    }
    final log =
        library.active ??
        (gps == null ? paused : library.sharedDraft(gps)) ??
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
        ? 'En attente d’envoi'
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
