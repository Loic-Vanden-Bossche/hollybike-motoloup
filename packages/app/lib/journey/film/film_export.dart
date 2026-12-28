import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import 'film_painter.dart';
import 'ride_film.dart';

enum ExportResult { saved, cancelled, changed }

class FilmExport {
  static const _encoder = MethodChannel('com.hollybike/film');
  static bool _active = false;
  bool cancelled = false;

  /// Reauthorize both sides of the expensive operation. The only copy before
  /// that final check lives in app-private cache and is removed on every exit.
  Future<ExportResult> save(
    RideFilm film, {
    required Future<bool> Function() current,
    required void Function(double) progress,
  }) async {
    if (_active) throw StateError('Export en cours');
    _active = true;
    var started = false;
    try {
      if (!await current()) return ExportResult.changed;
      if (cancelled) return ExportResult.cancelled;
      await _encoder.invokeMethod<void>('start');
      started = true;
      final frames = film.seconds * RideFilm.fps;
      for (var i = 0; i < frames; i++) {
        if (cancelled) return ExportResult.cancelled;
        final image = await FilmPainter(film, i / RideFilm.fps).frame();
        try {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (cancelled) return ExportResult.cancelled;
          await _encoder.invokeMethod<void>(
            'frame',
            data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        } finally {
          image.dispose();
        }
        if (i % 6 == 5 && !cancelled) progress((i + 1) / frames);
      }
      final path = await _encoder.invokeMethod<String>('finish');
      if (cancelled) return ExportResult.cancelled;
      final bytes = await File(path!).readAsBytes();
      if (!await current()) return ExportResult.changed;
      if (cancelled) return ExportResult.cancelled;
      final target = await FilePicker.saveFile(
        fileName:
            '${film.brand == null ? "HollyBike" : "Balade"}-${film.revision.substring(0, 8)}.mp4',
        bytes: bytes,
      );
      return target == null ? ExportResult.cancelled : ExportResult.saved;
    } finally {
      try {
        if (started) await _encoder.invokeMethod<void>('close');
      } finally {
        _active = false;
      }
    }
  }
}
