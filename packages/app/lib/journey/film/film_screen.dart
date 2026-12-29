import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';

import 'film_export.dart';
import 'film_painter.dart';
import 'film_photos.dart';
import 'film_service.dart';
import 'ride_film.dart';

class RideFilmLink extends StatelessWidget {
  final int event;
  const RideFilmLink({super.key, required this.event});

  static void open(BuildContext context, int event) {
    final auth = context.read<AuthBloc>();
    final session = auth.state.authSession;
    if (session == null) return;
    final service = FilmService(
      context.read<DioClient>(),
      session.key,
      event,
      club: ClubScope.brandedOf(context),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FilmScreen(
          service: service,
          auth: auth,
          onImport: (player) async {
            final result = await importFilmPhotos(player, service);
            if (result == FilmImportResult.uploaded &&
                context.mounted &&
                auth.state.authSession?.key == service.session) {
              refreshFilmAlbum(context, event);
            }
            return result;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.secondary.withValues(alpha: .09),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.secondary.withValues(alpha: .26)),
      ),
      child: InkWell(
        onTap: () => open(context, event),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            spacing: 12,
            children: [
              CircleAvatar(
                backgroundColor: c.secondary,
                foregroundColor: c.onSecondary,
                child: const Icon(Icons.play_arrow_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      'Film souvenir',
                      style: TextStyle(
                        color: c.secondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Revivre la sortie et exporter la vidéo',
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class FilmScreen extends StatefulWidget {
  final FilmService service;
  final AuthBloc? auth;
  final Future<FilmImportResult> Function(BuildContext)? onImport;
  const FilmScreen({
    super.key,
    required this.service,
    this.auth,
    this.onImport,
  });
  @override
  State<FilmScreen> createState() => _FilmScreenState();
}

class _FilmScreenState extends State<FilmScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _clock = AnimationController(vsync: this);
  StreamSubscription? _session;
  RideFilm? _film;
  String? _error;
  FilmExport? _export;
  double _progress = 0;
  bool _loading = false;
  bool _importing = false;
  bool _seeking = false;
  bool _resume = false;
  bool _closed = false;
  bool get _busy => _loading || _export != null || _importing;
  static const _denied =
      'Aucune photo visible pour ce compte. Le film est réservé aux inscrits d’une sortie terminée.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = widget.auth?.stream.listen((state) {
      if (!_closed && state.authSession?.key != widget.service.session) {
        _closed = true;
        _export?.cancelled = true;
        _clock.stop();
        widget.service.close();
        if (mounted) {
          final page = ModalRoute.of(context);
          if (page != null && page.isActive) {
            final nav = Navigator.of(context);
            nav.popUntil((r) => r == page);
            nav.maybePop();
          }
        }
      }
    });
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _clock.stop();
    } else if (!_busy && !_closed && _film != null) {
      unawaited(_load(check: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closed = true;
    _session?.cancel();
    _export?.cancelled = true;
    _clock.dispose();
    _film?.dispose();
    widget.service.close();
    super.dispose();
  }

  Future<void> _load({bool check = false}) async {
    if (_closed || _busy) return;
    _clock.stop();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.service.manifest();
      if (_closed) return;
      if (check && data['revision'] == _film?.revision) return;
      _film?.dispose();
      _film = null;
      final film = await widget.service.prepare(data);
      if (_closed) {
        film.dispose();
        return;
      }
      _film = film;
      _clock.duration = Duration(seconds: film.seconds);
      _clock.value = 0;
      if (mounted &&
          _hasScenes &&
          !check &&
          !MediaQuery.disableAnimationsOf(context) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _clock.forward();
      }
    } catch (e) {
      if (_closed) return;
      _film?.dispose();
      _film = null;
      _error = filmAccessDenied(e) ? _denied : 'Impossible de préparer le film. Vérifiez votre connexion et réessayez.';
    } finally {
      if (!_closed) setState(() => _loading = false);
    }
  }

  bool get _hasScenes =>
      _film != null &&
      (!_film!.path.empty || _film!.shots.isNotEmpty || _film!.cover != null);

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addPhotos() async {
    final open = widget.onImport;
    if (open == null || _closed || _busy || _film == null) return;
    final playing = _clock.isAnimating;
    _clock.stop();
    setState(() => _importing = true);
    var result = FilmImportResult.cancelled;
    try {
      result = await open(context);
    } catch (e) {
      if (_closed) return;
      if (filmAccessDenied(e)) {
        result = FilmImportResult.unavailable;
      } else {
        _message(
          'Impossible d’ouvrir l’import. Vérifiez votre connexion et réessayez.',
        );
      }
    } finally {
      if (!_closed) setState(() => _importing = false);
    }
    if (!mounted || _closed) return;
    switch (result) {
      case FilmImportResult.uploaded:
        await _load();
      case FilmImportResult.unavailable:
        setState(() {
          _film?.dispose();
          _film = null;
          _error = _denied;
        });
      case FilmImportResult.cancelled:
        if (playing &&
            ModalRoute.isCurrentOf(context) == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          _clock.forward();
        }
    }
  }

  Future<void> _save() async {
    _clock.stop();
    if (_closed || _busy || !_hasScenes) return;
    final job = FilmExport();
    final film = _film!;
    setState(() {
      _export = job;
      _progress = 0;
    });
    var refresh = false;
    try {
      final result = await job.save(
        film,
        current: () => widget.service.current(film),
        progress: (v) {
          if (!_closed) setState(() => _progress = v);
        },
      );
      if (_closed) return;
      if (result == ExportResult.saved) _message('Film enregistré');
      if (result == ExportResult.changed) {
        refresh = true;
        _message(
          'Le contenu a changé. Vérifiez le nouveau montage avant de l’exporter.',
        );
      }
    } catch (_) {
      if (!_closed) {
        _message(
          'Export interrompu. Vérifiez la connexion et l’espace disponible.',
        );
      }
    } finally {
      if (!_closed) setState(() => _export = null);
    }
    if (refresh) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final film = _film;
    final ready = _hasScenes && !_loading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Film souvenir'),
        actions: [
          if (ready && film!.shots.isNotEmpty && widget.onImport != null)
            IconButton(
              icon: const Icon(Icons.add_a_photo_outlined),
              tooltip: 'Ajouter des photos',
              onPressed: _busy ? null : _addPhotos,
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualiser le montage',
            onPressed: _busy ? null : () => _load(),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, constraints) {
            final wide =
                constraints.maxWidth >= 540 &&
                constraints.maxWidth > constraints.maxHeight;
            final player = ready
                ? Center(
                    child: AspectRatio(
                      aspectRatio: 9 / 16,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: AnimatedBuilder(
                          animation: _clock,
                          builder: (_, _) => CustomPaint(
                            painter: FilmPainter(
                              film!,
                              _clock.value * film.seconds,
                            ),
                            child: Semantics(
                              label: 'Film de la sortie ${film.title}',
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : _placeholder(theme);
            final controls = SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  if (ready && film!.incomplete)
                    const Text(
                      'Certains médias sont indisponibles. Actualisez pour réessayer.',
                      textAlign: TextAlign.center,
                    ),
                  if (_importing && ModalRoute.isCurrentOf(context) == true)
                    const LinearProgressIndicator()
                  else if (_export != null) ...[
                    LinearProgressIndicator(
                      value: _progress,
                      color: theme.colorScheme.secondary,
                    ),
                    Text(
                      'Création de la vidéo · ${(_progress * 100).floor()} %',
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: () => _export!.cancelled = true,
                      child: const Text('Annuler l’export'),
                    ),
                  ] else ...[
                    if (ready) ...[
                      _controls(film!),
                      Text(
                        '${film.participants} participant${film.participants > 1 ? 's' : ''}   ·   ${film.shots.length} photo${film.shots.length > 1 ? 's' : ''}   ·   9:16',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (film.shots.isEmpty && widget.onImport != null)
                        _addPhotosButton(),
                      FilledButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Exporter en MP4'),
                      ),
                    ],
                  ],
                ],
              ),
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
              child: wide
                  ? Row(
                      spacing: 18,
                      children: [
                        Expanded(child: player),
                        Expanded(child: controls),
                      ],
                    )
                  : Column(
                      spacing: 8,
                      children: [
                        Expanded(child: player),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: constraints.maxHeight * .55,
                          ),
                          child: controls,
                        ),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _placeholder(ThemeData theme) => Center(
    child: SingleChildScrollView(
      child: Column(
        spacing: 16,
        children: [
          if (_loading)
            CircularProgressIndicator(color: theme.colorScheme.secondary)
          else
            Icon(
              Icons.movie_filter_outlined,
              size: 40,
              color: theme.colorScheme.secondary,
            ),
          Text(
            _loading
                ? 'Montage de votre sortie…'
                : _error ??
                      (_film?.incomplete == true
                          ? 'Les médias sont indisponibles. Actualisez le montage.'
                          : widget.onImport == null
                          ? 'Aucun tracé. Aucune photo visible pour ce compte.'
                          : 'Aucun tracé ni photo pour cette sortie. Ajoutez vos photos pour créer le film.'),
            textAlign: TextAlign.center,
          ),
          if (!_loading && _film != null && widget.onImport != null)
            _addPhotosButton(),
          if (!_loading && _error != null)
            OutlinedButton(
              onPressed: () => _load(),
              child: const Text('Réessayer'),
            ),
        ],
      ),
    ),
  );

  Widget _addPhotosButton() => FilledButton.tonalIcon(
    icon: const Icon(Icons.add_a_photo_outlined),
    label: const Text('Ajouter des photos', textAlign: TextAlign.center),
    onPressed: _busy ? null : _addPhotos,
  );

  Widget _controls(RideFilm film) => AnimatedBuilder(
    animation: _clock,
    builder: (_, _) {
      final playing = _clock.isAnimating;
      String stamp(int seconds) =>
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
      return Row(
        children: [
          IconButton(
            tooltip: playing
                ? 'Pause'
                : _clock.isCompleted
                ? 'Revoir'
                : 'Lire',
            icon: Icon(
              playing
                  ? Icons.pause_rounded
                  : _clock.isCompleted
                  ? Icons.replay_rounded
                  : Icons.play_arrow_rounded,
            ),
            onPressed: () => setState(() {
              if (playing) {
                _clock.stop();
              } else {
                _clock.forward(from: _clock.isCompleted ? 0 : null);
              }
            }),
          ),
          Expanded(
            child: Slider(
              activeColor: Theme.of(context).colorScheme.secondary,
              value: _clock.value,
              onChangeStart: (_) {
                _seeking = true;
                _resume = playing;
                _clock.stop();
              },
              onChanged: (v) => _clock.value = v,
              onChangeEnd: (_) {
                if (_seeking && _resume) _clock.forward();
                _seeking = false;
              },
            ),
          ),
          Text(
            '${stamp((_clock.value * film.seconds).floor())} / ${stamp(film.seconds)}',
            style: const TextStyle(
              fontSize: 13,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    },
  );
}
