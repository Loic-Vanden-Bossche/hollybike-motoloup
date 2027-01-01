import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/types/json_map.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/placeholders/empty_state_placeholder.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';

export 'package:hollybike/shared/types/json_map.dart';

export '../widgets/event_workspace.dart';

typedef ClubRequest = Future<JsonMap> Function([JsonMap? change]);
typedef ClubSubmit = Future<bool> Function(JsonMap change);

class ClubApi {
  final DioClient client;
  final SessionKey session;
  final _cancel = CancelToken();

  ClubApi(this.client, this.session);

  bool get closed => _cancel.isCancelled;

  Future<void> _check() async {
    if (_cancel.isCancelled ||
        (await client.authPersistence?.currentSession)?.key != session) {
      throw const _SessionChanged();
    }
  }

  Future<Uint8List> bytes(String path) async {
    await _check();
    final response = await client.dio.get<List<int>>(
      path,
      options: Options(
        responseType: ResponseType.bytes,
        extra: {AuthInterceptor.sessionKey: session},
      ),
      cancelToken: _cancel,
    );
    await _check();
    return Uint8List.fromList(response.data!);
  }

  Future<JsonMap> uploadFit(String path, Uint8List bytes) async {
    await _check();
    final response = await client.dio.post<JsonMap>(
      path,
      data: bytes,
      options: Options(
        contentType: 'application/octet-stream',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 45),
      ),
      cancelToken: _cancel,
    );
    await _check();
    return response.data!;
  }

  ClubRequest at(String path) => ([change]) async {
    await _check();
    final response = await client.dio.request<JsonMap>(
      path,
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'POST',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 15),
      ),
      cancelToken: _cancel,
    );
    await _check();
    return response.data!;
  };
}

class _SessionChanged implements Exception {
  const _SessionChanged();
}

/// Bind dialogs, network operations and their results to the originating account.
Future<void> openClubPage(
  BuildContext context,
  Widget Function(ClubApi api) build,
) async {
  final auth = context.read<AuthBloc>();
  final session = auth.state.authSession?.key;
  if (session == null) return;
  final api = ClubApi(context.read<DioClient>(), session);
  final origin = ModalRoute.of(context);
  final nav = Navigator.of(context);
  final page = build(api);
  try {
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => BlocListener<AuthBloc, AuthState>(
          bloc: auth,
          listenWhen: (_, state) => state.authSession?.key != session,
          listener: (_, _) {
            if (origin?.isActive == true) nav.popUntil((r) => r == origin);
          },
          child: page,
        ),
      ),
    );
  } finally {
    api._cancel.cancel();
  }
}

class ClubPage extends StatefulWidget {
  final String title;
  final ClubRequest request;
  final Widget Function(JsonMap data, ClubSubmit submit) content;
  final Widget? offline;
  final Duration? interval;
  final String? conflict;
  final List<Widget> actions;
  const ClubPage({
    super.key,
    required this.title,
    required this.request,
    required this.content,
    this.offline,
    this.interval,
    this.conflict,
    this.actions = const [],
  });

  @override
  State<ClubPage> createState() => _ClubPageState();
}

class _ClubPageState extends State<ClubPage> with WidgetsBindingObserver {
  JsonMap? _data;
  String? _error;
  bool _sending = false, _loading = false, _active = true;
  bool _forbidden = false;
  DateTime? _lastSync;
  int _revision = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    if (widget.interval case final interval?) {
      _timer = Timer.periodic(interval, (_) => _resume());
    }
  }

  void _resume() {
    if (_active &&
        !_loading &&
        !_sending &&
        ModalRoute.isCurrentOf(context) == true) {
      _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _resume();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<bool> _load([JsonMap? change]) async {
    if (_sending || (change == null && _loading)) return false;
    final id = ++_revision;
    setState(() {
      _loading = change == null;
      _sending = !_loading;
      _error = null;
    });
    String? error;
    bool reload = false;
    try {
      final result = await widget.request(change);
      if (!mounted || id != _revision) return false;
      _data = result;
      _lastSync = DateTime.now();
      _forbidden = false;
    } catch (e) {
      if (!mounted || id != _revision) return false;
      final status = e is DioException ? e.response?.statusCode : null;
      if (e is _SessionChanged || const {401, 403, 404, 410}.contains(status)) {
        _forbidden = true;
        _data = null;
        _lastSync = null;
        error = 'Vérifiez votre compte et vos droits auprès du club.';
      } else if (status == 409) {
        reload = change != null;
        error = widget.conflict ?? 'Les informations ont changé. Vérifiez la fiche avant de réessayer.';
      } else if (status == 400 || status == 422) {
        error = 'Vérifiez les informations saisies avant de réessayer.';
      } else {
        error = change != null
            ? 'Envoi non confirmé. Actualisez avant de réessayer.'
            : _data == null && widget.offline == null
            ? 'Vérifiez votre connexion, puis réessayez.'
            : 'Actualisation impossible. Vérifiez la connexion.';
      }
    }
    setState(() {
      _error = error;
      _loading = _sending = false;
    });
    if (error != null && change != null && !_forbidden) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
    if (reload) unawaited(_load());
    return error == null;
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final message = _error;
    final value = _data;
    final offline = _forbidden ? null : widget.offline;
    if (_loading && value == null && offline == null) {
      return Center(
        child: CircularProgressIndicator(
          color: colors.secondary,
          strokeWidth: 3,
          semanticsLabel: 'Chargement en cours',
        ),
      );
    }
    if (message != null && value == null && offline == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EmptyStatePlaceholder(
            icon: _forbidden ? Icons.lock_outline : Icons.cloud_off_outlined,
            title: _forbidden ? 'Accès indisponible' : 'Chargement impossible',
            subtitle: message,
            onAction: _forbidden ? () => Navigator.maybePop(context) : _load,
            actionLabel: _forbidden ? 'Retour' : 'Réessayer',
            actionIcon: _forbidden ? Icons.arrow_back : Icons.refresh_rounded,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .24,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(RideSpacing.gap),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: colors.error.withValues(alpha: .1),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: RideSpacing.small,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: colors.error,
                        size: 20,
                      ),
                      Expanded(
                        child: Text(
                          _lastSync == null
                              ? message
                              : '$message\nDernière actualisation · ${clubDate(_lastSync!.millisecondsSinceEpoch)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onPrimary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (value != null)
                AbsorbPointer(
                  absorbing: _sending,
                  child: widget.content(value, _load),
                )
              else
                ?offline,
              if (_loading || _sending)
                Align(
                  alignment: Alignment.topCenter,
                  child: LinearProgressIndicator(
                    color: colors.secondary,
                    semanticsLabel: _sending
                        ? 'Envoi en cours'
                        : 'Actualisation en cours',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => EventWorkspace(
    title: widget.title,
    actions: [
      ...widget.actions,
      IconButton(
        tooltip: 'Actualiser',
        onPressed: _loading || _sending ? null : _load,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ],
    body: _body(context),
  );
}

class ClubList extends StatelessWidget {
  final List<Widget> children;
  const ClubList({super.key, required this.children});
  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsets.fromLTRB(
      RideSpacing.inset,
      RideSpacing.gap,
      RideSpacing.inset,
      2 * RideSpacing.inset,
    ),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    itemCount: children.length,
    separatorBuilder: (_, _) => const SizedBox(height: RideSpacing.gap),
    itemBuilder: (_, index) => children[index],
  );
}

class ClubCard extends StatelessWidget {
  final String title;
  final IconData? icon;
  final List<Widget> children;
  final bool highlighted;
  const ClubCard(
    this.title, {
    super.key,
    this.icon,
    this.highlighted = false,
    required this.children,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return EventPanel(
      highlighted: highlighted,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (icon == null)
            EventSectionTitle(title)
          else
            Semantics(
              header: true,
              child: LayoutBuilder(
                builder: (_, box) => Row(
                  spacing: RideSpacing.gap,
                  children: [
                    if (box.maxWidth >=
                        MediaQuery.textScalerOf(context).scale(240))
                      RideIconTile(icon!),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          height: 1.22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}

Future<bool> confirmClub(
  BuildContext context,
  String title,
  String message,
  String action, {
  bool destructive = false,
}) async =>
    await showGlassConfirmationDialog(
      context: context,
      title: title,
      message: message,
      confirmLabel: action,
      destructiveConfirm: destructive,
    ) ==
    true;

List<JsonMap> rows(JsonMap data, String field) =>
    (data[field] as List? ?? const []).cast<JsonMap>();
String clubDate(int value, {bool time = true}) => DateFormat(
  time ? 'EEE d MMM y · HH:mm' : 'd MMMM y',
  'fr_FR',
).format(DateTime.fromMillisecondsSinceEpoch(value));
String minuteText(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
Future<int?> pickMinute(BuildContext context, int minute) async {
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  return time == null ? null : time.hour * 60 + time.minute;
}
