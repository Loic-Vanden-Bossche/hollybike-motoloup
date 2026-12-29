import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import 'signal_sheet.dart';

/// Navigation and briefings share a synthesizer. Only navigation can interrupt
/// another utterance. Ending a briefing must never cancel a driving instruction.
class BriefingPlayer {
  static const _voice = MethodChannel('com.hollybike/guidance');
  int _revision = 0;
  bool _active = false;
  bool get active => _active;

  Future<void> stop() async {
    _revision++;
    if (!_active) return;
    _active = false;
    try {
      await _voice.invokeMethod<void>('stopBriefing');
    } on PlatformException {
      // The activity may have already detached.
    } on MissingPluginException {
      // No audio service is available.
    }
  }

  Future<String?> play(String text, bool Function() stopped) async {
    if (_active || !stopped() || text.trim().isEmpty) return null;
    final id = ++_revision;
    _active = true;
    try {
      final ready = await _voice.invokeMethod<bool>('prepareBriefing');
      if (id != _revision || !stopped()) return null;
      if (ready != true) {
        return 'Connectez un casque et vérifiez la voix française.';
      }
      var rest = text.trim();
      while (rest.isNotEmpty && id == _revision && stopped()) {
        final cut = rest.length <= 220
            ? rest.length
            : rest.lastIndexOf(' ', 220);
        final length = cut <= 0 ? 220 : cut;
        final status = await _voice.invokeMethod<String>(
          'briefing',
          rest.substring(0, length),
        );
        if (id != _revision) return null;
        if (status != 'done') {
          return 'Lecture suspendue. Vérifiez le casque et reprenez à l’arrêt.';
        }
        rest = rest.substring(length).trim();
      }
      return null;
    } catch (_) {
      return 'Lecture indisponible. Consultez le texte à l’arrêt.';
    } finally {
      if (id == _revision) _active = false;
    }
  }
}

class BriefingAudio extends StatefulWidget {
  final String text;
  final int updated;
  const BriefingAudio({super.key, required this.text, required this.updated});

  @override
  State<BriefingAudio> createState() => _BriefingAudioState();
}

class _BriefingAudioState extends State<BriefingAudio>
    with WidgetsBindingObserver {
  final _player = BriefingPlayer();
  StreamSubscription<Position>? _positions;
  Timer? _timeout;
  String? _notice;
  bool _reading = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(BriefingAudio oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.updated != oldWidget.updated || widget.text != oldWidget.text) {
      _stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _reading) _stop();
  }

  void _stop([String? notice]) {
    _run++;
    _timeout?.cancel();
    unawaited(_positions?.cancel());
    _positions = null;
    unawaited(_player.stop());
    if (mounted) {
      setState(() {
        _reading = false;
        _notice = notice;
      });
    }
  }

  Future<void> _read() async {
    final run = ++_run;
    if (!await confirmGroupStop(
          context,
          'Écouter les changements dans le casque ?',
        ) ||
        !mounted ||
        run != _run) {
      return;
    }
    setState(() {
      _notice = null;
      _reading = true;
    });
    void pause() {
      if (run == _run) _stop('Lecture suspendue. Reprenez à l’arrêt.');
    }

    void watch() {
      _timeout?.cancel();
      _timeout = Timer(const Duration(seconds: 6), pause);
    }

    watch();
    try {
      _positions = Geolocator.getPositionStream().listen(
        (p) {
          if (run != _run) return;
          if (!p.speed.isFinite ||
              p.speed < 0 ||
              p.speed > .4 ||
              !p.accuracy.isFinite ||
              p.accuracy > 40 ||
              DateTime.now().difference(p.timestamp).inSeconds.abs() > 5) {
            pause();
          } else {
            watch();
          }
        },
        onError: (_) => pause(),
        onDone: pause,
      );
      final result = await _player.play(
        widget.text,
        () => mounted && run == _run,
      );
      if (mounted && run == _run) _stop(result);
    } catch (_) {
      pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _run++;
    _timeout?.cancel();
    unawaited(_positions?.cancel());
    unawaited(_player.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OutlinedButton.icon(
        onPressed: _reading ? _stop : _read,
        icon: Icon(_reading ? Icons.stop_circle_outlined : Icons.headphones),
        label: Text(
          _reading ? 'Arrêter la lecture' : 'Écouter les changements',
        ),
      ),
      if (_notice != null) Text(_notice!),
    ],
  );
}
