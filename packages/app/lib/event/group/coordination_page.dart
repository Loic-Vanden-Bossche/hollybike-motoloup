import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/event_workspace.dart';
import 'board_page.dart';
import 'coordination.dart';
import 'coordination_api.dart';
import 'coordination_view.dart';
import 'outing_board.dart';
import 'ride_group.dart';
import 'signal_sheet.dart';

class CoordinationPage extends StatefulWidget {
  final DayRequest request;
  final CoordinationApi? api;
  final String? draftKey;
  final DayTab initial;
  final int? target;
  const CoordinationPage({
    super.key,
    required this.request,
    this.api,
    this.draftKey,
    this.initial = DayTab.next,
    this.target,
  });

  static Future<void> open(
    BuildContext context,
    int event,
    int self, {
    DayTab initial = DayTab.next,
    int? target,
  }) async {
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession?.key;
    if (session == null) return;
    final api = CoordinationApi(
      OutingBoardApi(context.read<DioClient>(), session, event, self),
    );
    final origin = ModalRoute.of(context);
    final nav = Navigator.of(context);
    try {
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => BlocListener<AuthBloc, AuthState>(
            bloc: auth,
            listenWhen: (_, state) => state.authSession?.key != session,
            listener: (_, _) {
              if (origin?.isActive == true) nav.popUntil((r) => r == origin);
            },
            child: CoordinationPage(
              request: api.call,
              api: api,
              draftKey: 'branch.mark.${api.key}',
              initial: initial,
              target: target,
            ),
          ),
        ),
      );
    } finally {
      api.close();
    }
  }

  @override
  State<CoordinationPage> createState() => _CoordinationPageState();
}

class _CoordinationPageState extends State<CoordinationPage>
    with WidgetsBindingObserver {
  GroupDay? _day;
  BoardData? _draft;
  String? _error;
  bool _saving = false, _reading = false, _active = true;
  int _revision = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_active && ModalRoute.isCurrentOf(context) == true) _refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active && ModalRoute.isCurrentOf(context) == true) _refresh();
  }

  Future<void> _restore() async {
    final key = widget.draftKey;
    if (key == null) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null || !mounted || _draft != null || _saving) return;
      final data = jsonDecode(raw);
      if (data is BoardData &&
          data['branch'] is int &&
          data['version'] is int &&
          branchMarks.containsKey(data['state'])) {
        setState(() => _draft = data);
        _reconcile();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Pointage local indisponible.');
    }
  }

  // Persist the member's own choice only. A retry is always explicit.
  Future<void> _persist(BoardData? value) async {
    setState(() => _draft = value);
    final key = widget.draftKey;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value == null
          ? await prefs.remove(key)
          : await prefs.setString(key, jsonEncode(value))) {
        return;
      }
    } catch (_) {
      // The current page still holds the choice.
    }
    if (mounted) {
      setState(() => _error = 'Pointage disponible uniquement sur cet écran.');
    }
  }

  void _reconcile() {
    final day = _day;
    final draft = _draft;
    if (day == null || draft == null) return;
    final group = day.board?.group;
    final branch = group == null
        ? null
        : day.coordination.forMember(group.self);
    if (branch == null ||
        !group!.live ||
        branch.id != draft['branch'] ||
        day.coordination.status(branch, group.self) == draft['state']) {
      unawaited(_persist(null));
    }
  }

  Future<void> _refresh() async {
    if (_reading || _saving || !_active) return;
    _reading = true;
    await _load();
  }

  Future<void> _load([BoardData? change]) async {
    final revision = ++_revision;
    bool refresh = false;
    String? error;
    try {
      final data = await widget.request(change);
      if (!mounted || revision != _revision) return;
      _day = data;
      _reconcile();
      if (change?['action'] == 'mark' && _draft != null) {
        unawaited(_persist(null));
      }
    } catch (e) {
      if (!mounted || revision != _revision) return;
      final status = e is DioException ? e.response?.statusCode : null;
      if (e is GroupSessionChanged || const {401, 403, 404}.contains(status)) {
        _day = null;
        error = 'Regroupements indisponibles. Vérifiez le compte et l’inscription à la sortie.';
      } else if (status == 409) {
        refresh = change != null;
        error = 'Le groupe ou le trajet a changé. Vérifiez votre départ avant de choisir à nouveau.';
      } else if (status == 400 || status == 422) {
        error = 'Vérifiez les horaires, le parcours et la composition des équipages.';
      } else {
        error = change == null
            ? 'Actualisation impossible. Vérifiez la connexion.'
            : 'Envoi non confirmé. Actualisez le groupe avant de réessayer.';
      }
    }
    setState(() {
      _error = error;
      _saving = _reading = false;
    });
    if (change != null && error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
    if (refresh) unawaited(_refresh());
  }

  Future<void> _submit(int expected, String title, BoardData change) async {
    if (_saving || _day == null || !_active) return;
    final group = _day!.board?.group;
    if (group == null) return;
    final question = change['action'] == 'meeting'
        ? 'Envoyer la consigne « ${change['meeting']} » à tout le groupe ?'
        : title;
    final confirmed = group.live
        ? await confirmGroupStop(context, question)
        : await showGlassConfirmationDialog(
            context: context,
            title: question,
            message: 'Cette décision met à jour le programme du groupe.',
            confirmLabel: 'Confirmer',
          );
    if (!mounted || confirmed != true || _saving || !_active) return;
    if (_day?.coordination.version != expected) {
      setState(
        () =>
            _error = 'Le groupe a changé. Vérifiez les dernières informations.',
      );
      return;
    }
    setState(() => _saving = true);
    final command = {...change, 'version': expected};
    if (change['action'] == 'mark') {
      await _persist(command);
      if (!mounted) return;
    }
    await _load(command);
  }

  Future<void> _board(BoardTool tool) async {
    final api = widget.api;
    if (api == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BoardPage(
          tool: tool,
          request: api.board.call,
          planApi: api.board,
          draftKey: 'roll.${api.key}',
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    return EventWorkspace(
      title: 'Regroupements',
      actions: [
        IconButton(
          tooltip: 'Actualiser',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _saving ? null : _refresh,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saving || day == null && _error == null)
            const LinearProgressIndicator(),
          if (_error case final message?)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (day == null && _error != null && _draft != null)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  EventPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        const EventSectionTitle('Sur ce téléphone'),
                        Text(localMarks[_draft!['state']]!),
                        const Text(
                          'Aucun nouvel envoi sans votre confirmation. Actualisez le groupe avant de vérifier ce pointage.',
                        ),
                        OutlinedButton(
                          onPressed: _refresh,
                          child: const Text('Actualiser le groupe'),
                        ),
                        TextButton(
                          onPressed: () => _persist(null),
                          child: const Text('Effacer la réponse locale'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (day != null)
            Expanded(
              child: AbsorbPointer(
                absorbing: _saving,
                child: CoordinationView(
                  day: day,
                  api: widget.api,
                  initial: widget.initial,
                  target: widget.target,
                  draft: _draft,
                  clearDraft: () => _persist(null),
                  refresh: _refresh,
                  board: _board,
                  submit: (title, change) =>
                      _submit(day.coordination.version, title, change),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
