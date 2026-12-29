import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/journey/preview/route_preview.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'field_note.dart';
import 'solo_plan.dart';

const fieldAudio = MethodChannel('com.hollybike/field_audio');

Future<void> stopFieldAudio() async {
  try {
    await fieldAudio.invokeMethod<void>('clear');
  } catch (_) {
    // Other platforms still support written notes.
  }
}

Future<void> reviewFieldMedia(
  BuildContext context,
  String type,
  Uint8List bytes,
) async {
  if (type == 'photo') {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Photo de terrain'),
        content: InteractiveViewer(
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('Image illisible.'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  } else {
    await fieldAudio.invokeMethod<void>('play', bytes);
    if (!context.mounted) {
      await stopFieldAudio();
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mémo vocal'),
        content: const Icon(Icons.graphic_eq_rounded, size: 54),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Arrêter la lecture'),
          ),
        ],
      ),
    );
    await stopFieldAudio();
  }
}

class FieldCard extends StatelessWidget {
  final Directory dir;
  final FieldNote note;
  final Widget? trailing;
  final int? number;
  const FieldCard({
    super.key,
    required this.dir,
    required this.note,
    this.trailing,
    this.number,
  });
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: number == null
        ? null
        : CircleAvatar(radius: 15, child: Text('$number')),
    title: Text(terrainKinds[note.kind]!),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat('dd/MM/yyyy à HH:mm')
              .format(DateTime.fromMillisecondsSinceEpoch(note.observed)),
        ),
        if (note.text.isNotEmpty) Text(note.text),
        if (note.media != null)
          TextButton.icon(
            icon: Icon(
              note.media == 'photo'
                  ? Icons.photo_outlined
                  : Icons.volume_up_outlined,
            ),
            label: Text(
              note.media == 'photo' ? 'Voir la photo' : 'Écouter le mémo',
            ),
            onPressed: () async {
              try {
                final bytes = await note.bytes(dir);
                if (context.mounted) {
                  await reviewFieldMedia(context, note.media!, bytes);
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Média indisponible.')),
                  );
                }
              }
            },
          ),
      ],
    ),
    trailing: trailing,
  );
}

class FieldJournal extends StatefulWidget {
  final Directory dir;
  final List<Point> trace;
  final List<int> breaks;
  final List<FieldNote> notes;
  final bool Function() current;
  final bool locked;
  const FieldJournal({
    super.key,
    required this.dir,
    required this.trace,
    required this.breaks,
    required this.notes,
    required this.current,
    this.locked = false,
  });
  @override
  State<FieldJournal> createState() => _FieldJournalState();
}

class _FieldJournalState extends State<FieldJournal>
    with WidgetsBindingObserver {
  late final _notes = widget.notes.toList();
  late int _index = widget.trace.length - 1;
  late final _lines = sections(widget.trace, widget.breaks).toList();
  final _text = TextEditingController();
  String _kind = 'other';
  String? _media, _problem;
  Uint8List? _bytes;
  Timer? _timer;
  bool _busy = false;
  int _duration = 0;
  bool get _enabled => mounted && widget.current();
  bool get _recording => _timer != null;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_recording && state != AppLifecycleState.resumed) _cancelMic();
  }

  void _cancelMic() {
    _timer?.cancel();
    _timer = null;
    unawaited(stopFieldAudio());
    if (mounted) {
      setState(
        () => _problem = 'Enregistrement interrompu. Votre texte est conservé.',
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _text.dispose();
    unawaited(stopFieldAudio());
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    if (!_enabled) {
      setState(() => _problem = 'Revenez à l’arrêt pour continuer.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      _problem = e.message;
    } catch (_) {
      _problem = 'Action indisponible. Votre texte reste modifiable.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mic() async {
    if (_recording) {
      _timer?.cancel();
      _timer = null;
      final data = await fieldAudio.invokeMethod<Uint8List>('finish');
      if (data == null || data.isEmpty) {
        throw const FormatException('Mémo trop court.');
      }
      _bytes = data;
      _media = 'audio';
      return;
    }
    if (!await Permission.microphone.request().isGranted) {
      throw const FormatException(
        'Microphone non autorisé. Vous pouvez écrire une note ou joindre une photo.',
      );
    }
    if (!_enabled) return;
    await fieldAudio.invokeMethod<void>('record');
    if (!_enabled) {
      await stopFieldAudio();
      return;
    }
    _duration = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_enabled) {
        _cancelMic();
        return;
      }
      setState(() => _duration++);
      if (_duration >= 60) unawaited(_run(_mic));
    });
  }

  Future<void> _photo() async {
    final photo = await pickPhoto(
      context,
      purpose: PhotoPurpose.ride,
      maxDimension: 1600,
      canPick: () => _enabled,
    );
    if (photo == null || !_enabled) return;
    final bytes = await resizeJpeg(await photo.readAsBytes(), 1400);
    if (bytes.length > FieldNote.limit) {
      throw const FormatException('Cette photo dépasse 2 Mo.');
    }
    _bytes = bytes;
    _media = 'photo';
  }

  Future<void> _save() async {
    if (_recording ||
        _index < 0 ||
        !await confirmGroupStop(context, 'Ajouter une note de terrain') ||
        !_enabled) {
      return;
    }
    final note = await FieldNote.add(
      widget.dir,
      _kind,
      _text.text,
      widget.trace[_index],
      media: _media,
      bytes: _bytes,
    );
    if (!mounted) return;
    _text.clear();
    _notes.add(note);
    _media = null;
    _bytes = null;
    _problem = 'Note enregistrée sur ce téléphone.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = _busy || _recording;
    return Scaffold(
      appBar: AppBar(title: const Text('Carnet de reconnaissance')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
          children: [
            const Text(
              'Vos observations restent privées. Vous pourrez choisir celles à transmettre lors de la copie au club.',
            ),
            const SizedBox(height: 12),
            if (_index >= 0) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: 178,
                  child: RoutePreview(
                    lines: _lines,
                    cacheOnly: true,
                    markers: [widget.trace[_index]],
                  ),
                ),
              ),
              Slider(
                value: _index.toDouble(),
                min: 0,
                max: widget.trace.length > 1
                    ? (widget.trace.length - 1).toDouble()
                    : 1.0,
                onChanged: locked || widget.trace.length < 2
                    ? null
                    : (v) => setState(() => _index = v.round()),
              ),
              Text(
                'Point ${_index + 1} sur ${widget.trace.length} · ${widget.trace[_index][1].toStringAsFixed(5)}, ${widget.trace[_index][0].toStringAsFixed(5)}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Observation'),
                items: [
                  for (final k in terrainKinds.entries)
                    DropdownMenuItem(value: k.key, child: Text(k.value)),
                ],
                onChanged: locked ? null : (v) => setState(() => _kind = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                maxLength: 600,
                minLines: 2,
                maxLines: 5,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Note de terrain',
                  hintText: 'État du passage, accès, repère…',
                ),
              ),
              if (_bytes != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _media == 'photo' ? 'Voir la photo' : 'Écouter le mémo',
                  ),
                  leading: Icon(
                    _media == 'photo'
                        ? Icons.photo_outlined
                        : Icons.play_circle_outline,
                  ),
                  onTap: () =>
                      _run(() => reviewFieldMedia(context, _media!, _bytes!)),
                  trailing: IconButton(
                    tooltip: 'Retirer le média',
                    icon: const Icon(Icons.close),
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _bytes = null;
                            _media = null;
                          }),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  children: [
                    if (!_recording)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Photo'),
                        onPressed: _busy ? null : () => _run(_photo),
                      ),
                    OutlinedButton.icon(
                      icon: Icon(
                        _recording ? Icons.stop_rounded : Icons.mic_none,
                      ),
                      label: Text(
                        _recording ? 'Arrêter · $_duration s' : 'Mémo vocal',
                      ),
                      onPressed: _busy ? null : () => _run(_mic),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: locked ? null : () => _run(_save),
                child: const Text('Ajouter une note de terrain'),
              ),
            ] else
              const Text('Attendez un point GPS pour placer une note.'),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _problem!,
                  style: TextStyle(color: theme.colorScheme.tertiary),
                ),
              ),
            const Divider(height: 28),
            Text(
              'Sur ce téléphone · ${_notes.length}',
              style: theme.textTheme.titleMedium,
            ),
            for (final note in _notes.reversed)
              FieldCard(
                dir: widget.dir,
                note: note,
                trailing: widget.locked
                    ? null
                    : IconButton(
                        tooltip: 'Retirer la note',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: locked
                            ? null
                            : () => _run(() async {
                                if (await showGlassConfirmationDialog(
                                          context: context,
                                          title: 'Supprimer cette note ?',
                                          message: 'La note et son média seront effacés de ce téléphone.',
                                          confirmLabel: 'Supprimer',
                                        ) ==
                                        true &&
                                    _enabled) {
                                  await note.remove(widget.dir);
                                  _notes.remove(note);
                                }
                              }),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
