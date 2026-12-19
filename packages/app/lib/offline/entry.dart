import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/positions/bloc/my_position/my_position_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'library.dart';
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
    _library = session == null
        ? null
        : OfflineLibrary.forUser(
            context.read<DioClient>(),
            session,
            context.read<MyPositionBloc>().locationFacade,
          );
    _library?.restore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _library?.sync();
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
      child: widget.child,
    ),
  );
}

void _show(BuildContext context, OfflineLibrary library, [int? event]) {
  final nav = Navigator.of(context);
  final origin = ModalRoute.of(context);
  nav.push(
    MaterialPageRoute<void>(
      builder: (_) => BlocListener<AuthBloc, AuthState>(
        listenWhen: (a, b) => a.authSession?.key != b.authSession?.key,
        listener: (_, state) {
          if (origin?.isActive == true) nav.popUntil((r) => r == origin);
        },
        child: event == null
            ? DownloadsPage(library: library)
            : OfflinePage(library: library, event: event),
      ),
    ),
  );
}

class OfflineLink extends StatelessWidget {
  final int event;
  const OfflineLink({super.key, required this.event});
  @override
  Widget build(BuildContext context) {
    final library = context.watch<OfflineLibrary?>();
    if (library == null) return const SizedBox.shrink();
    final pack = library.packs[event];
    final busy = library.downloading == event;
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
                : 'Balade hors connexion',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          subtitle: busy
              ? LinearProgressIndicator(value: library.progress)
              : Text(
                  pack == null
                      ? 'Carte, étapes, groupe et stations'
                      : pack.complete
                      ? 'Disponible sur cet appareil'
                      : 'Copie partielle · Voir le détail',
                ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _show(context, library, event),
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
        onPressed: () => _show(context, l),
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
