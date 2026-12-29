import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/offline/pack.dart';

import 'club_copy.dart';
import 'field_note.dart';
import 'solo_plan.dart';
import 'solo_ride.dart';

/// Explicit transfer only. Keep the IDs after each request so a failed
/// attachment can be retried without creating a second event or route.
class SoloClub {
  final SoloRide ride;
  final Endpoint api;
  SoloClub(this.ride, this.api);
  File get _state => File('${ride.dir.path}/club.json');

  Future<Map<String, dynamic>> read() async => await _state.exists()
      ? jsonDecode(await _state.readAsString())
      : <String, dynamic>{};

  Future<void> _write(Map data) async {
    final temp = File('${_state.path}.next');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(_state.path);
  }

  ClubCopy? pendingCopy(List<Point> trace, Map<String, dynamic> state) {
    if (state['event'] == null) return null;
    // Older drafts started before masking existed. Show their full trace
    // for explicit review instead of changing the meaning of uploaded steps.
    return state.containsKey('protection')
        ? ClubCopy.restore(trace, ride.breaks, state['protection'])
        : ClubCopy(trace, ride.breaks, startRadius: 0, endRadius: 0);
  }

  Future<int> create(EventFormData? form, {ClubCopy? copy}) async {
    if (!ride.saved) throw StateError('Balade en cours');
    final state = await read();
    if (state['done'] == true) return state['event'];
    final pending = state['event'] == null
        ? null
        : pendingCopy(await ride.trace(), state);
    if (copy == null && (pending == null || !state.containsKey('protection'))) {
      throw StateError('Vérifiez le tracé avant de le partager.');
    }
    if (pending != null &&
        copy != null &&
        (pending.fingerprint != copy.fingerprint ||
            !listEquals(pending.noteIds, copy.noteIds))) {
      throw const FormatException(
        'Les zones masquées ou les notes ont changé. Envoi interrompu.',
      );
    }
    final approved = pending ?? copy!;
    final lines = approved.lines;
    if (lines.isEmpty) {
      throw const FormatException('Le tracé est indisponible.');
    }
    if (state['parts'] != null &&
        (state['parts'] as List).length != lines.length) {
      throw const FormatException('Les tronçons du brouillon ont changé.');
    }
    final notes = approved.noteIds.isEmpty
        ? <FieldNote>[]
        : FieldNote.visible(
            await FieldNote.read(ride.dir),
            approved,
          ).where((n) => approved.noteIds.contains(n.id)).toList();
    if (notes.length != approved.noteIds.length) {
      throw const FormatException(
        'Note manquante ou dans une zone masquée. Vérifiez la copie.',
      );
    }
    state['protection'] = approved.protection;
    if (state['event'] == null) {
      if (form == null) throw StateError('Informations de sortie manquantes');
      final event = await api('/events', {
        ...form.toJson(),
        if (ride.cycle != null) 'activity': ride.activity,
      });
      state['event'] = event['id'] as int;
      state['name'] = form.name;
      await _write(state);
    } else {
      final current = await api('/events/${state['event']}');
      if (current['status'] != 'Pending') {
        throw const FormatException(
          'La sortie n’est plus un brouillon. Son parcours est inchangé.',
        );
      }
    }
    final event = state['event'] as int;
    final parts = state['parts'] ??= [
      for (final _ in lines) <String, dynamic>{},
    ];
    for (var i = 0; i < lines.length; i++) {
      final part = parts[i] as Map<String, dynamic>;
      if (part['linked'] == true) continue;
      final name = lines.length == 1
          ? state['name'] as String
          : '${state['name']} · ${i + 1}';
      await _attach(event, name, lines[i], part, state);
    }
    for (final note in notes) {
      final sent = state['sentNotes'] ??= <String>[];
      if (sent.contains(note.id)) continue;
      await api(
        '/events/$event/workshop',
        await note.share(ride.dir, ride.activity),
      );
      sent.add(note.id);
      await _write(state);
    }
    state['done'] = true;
    await _write(state);
    return event;
  }

  Future<void> _attach(
    int event,
    String name,
    List<Point> trace,
    Map<String, dynamic> part,
    Map<String, dynamic> state,
  ) async {
    if (part['journey'] == null) {
      final route = await api('/journeys', {'name': name});
      part['journey'] = route['id'] as int;
      await _write(state);
    }
    final id = part['journey'] as int;
    if (part['uploaded'] != true) {
      final result = await api(
        '/journeys/$id/file',
        FormData.fromMap({
          'file': MultipartFile.fromBytes(
            utf8.encode(geometry(trace)),
            filename: 'parcours.geojson',
          ),
        }),
      );
      if (result['file'] == null) {
        throw const FormatException('Le tracé n’a pas été accepté.');
      }
      part['uploaded'] = true;
      await _write(state);
    }
    final steps = '/events/$event/journey-steps';
    final current = await api(steps);
    final linked = (current['journey_steps'] as List).any(
      (s) => s['journey_id'] == id,
    );
    if (!linked) {
      await api(steps, {
        'journey_id': id,
        'name': name,
        if (ride.cycle != null) 'activity': ride.activity,
      });
    }
    part['linked'] = true;
    await _write(state);
  }
}
