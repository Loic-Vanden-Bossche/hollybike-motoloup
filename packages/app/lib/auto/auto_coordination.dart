import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hollybike/event/group/briefing_audio.dart';
import 'package:hollybike/event/group/coordination_api.dart';
import 'package:hollybike/event/group/crew_watch.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:hollybike/offline/pack.dart';

GuideRoute _readPlan(String raw) => GuideRoute.read(jsonDecode(raw));

/// Only the owner of the guide may replace its route. A published plan, an
/// acknowledgement, an offline copy and a running guide are distinct states.
class AutoCoordination {
  final _player = BriefingPlayer();
  int _revision = 0;
  CoordinationApi? _request;
  Timer? _monitor;
  void close() {
    _revision++;
    _monitor?.cancel();
    _request?.close();
    _request = null;
    unawaited(_player.stop());
  }

  static GroupPlan? current(OutingBoard board, int step) => board.plans
      .where((p) => p.published && p.step == step && p.activity == 'moto')
      .firstOrNull;

  static String difference(GroupPlan plan) {
    final minutes = (plan.extraSeconds / 60).round();
    final km = (plan.extraMeters / 1000)
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return [
      'Version ${plan.version}',
      '${minutes > 0 ? "+" : ""}$minutes min',
      '${plan.extraMeters > 0 ? "+" : ""}$km km',
      if (plan.meeting.isNotEmpty) plan.meeting,
    ].join(' · ');
  }

  Future<void> run(
    String command, {
    required CrewWatch? crew,
    required Map identity,
    required GuideSession guide,
    required bool Function() stopped,
    required void Function(Map<String, Object>) send,
    required bool Function(GuideRoute, int) launch,
  }) async {
    close();
    final revision = _revision;
    if (command == 'autoDayStop') return;
    if (crew == null ||
        !crew.available ||
        !crew.guiding ||
        guide.original.cycling ||
        guide.arrived ||
        identity['network'] != true ||
        identity['simulation'] == true ||
        identity['solo'] != null ||
        identity['event'] != crew.api.eventId) {
      send({'message': 'Groupe indisponible'});
      return;
    }
    final key = crew.api.session;
    if (key == null ||
        accountFolder(key) != identity['account'] ||
        !stopped()) {
      send({'message': 'Attendez l’arrêt et un signal GPS fiable.'});
      return;
    }
    bool valid() =>
        revision == _revision &&
        stopped() &&
        crew.available &&
        crew.guiding &&
        crew.api.session == key &&
        !guide.arrived;
    final board = OutingBoardApi(
      crew.api.client,
      key,
      crew.api.eventId,
      crew.self,
    );
    final api = _request = CoordinationApi(board);
    final step = identity['regrouping'] == true ? null : identity['step'];
    final fields = command.split(':');
    final action = fields.first;
    final version = fields.length == 2 ? int.tryParse(fields.last) : null;
    try {
      final day = await api.read();
      if (!valid()) return;
      if (day.mealOnly) {
        send({'message': 'Consultez les effectifs sur le téléphone.'});
        return;
      }
      final state = <String, Object>{
        'updated': day.updated,
        'briefing': day.briefing,
      };
      if (action == 'autoDayListen' &&
          version == day.updated &&
          day.briefing.isNotEmpty) {
        send({...state, 'reading': true});
        _monitor = Timer.periodic(const Duration(milliseconds: 500), (_) {
          if (!valid()) unawaited(_player.stop());
        });
        final feedback = await _player.play(day.briefing, valid);
        _monitor?.cancel();
        if (revision != _revision) return;
        if (feedback != null) state['message'] = feedback;
      } else if (action == 'autoDayListen') {
        state['message'] = 'Le briefing a changé. Relisez le résumé.';
      }
      if (!valid()) return;
      if (step is! int) {
        send(state);
        return;
      }
      var snapshot = await board();
      if (!valid()) return;
      var plan = current(snapshot, step);
      if (action == 'autoDayConfirm' || action == 'autoDayGuide') {
        if (plan == null || plan.version != version) {
          state['message'] = 'Le plan a changé. Vérifiez la version.';
        } else if (action == 'autoDayConfirm') {
          if (!plan.confirmed.contains(crew.self)) {
            snapshot = await board(plan.change('confirmPlan'));
            if (!valid()) return;
            plan = current(snapshot, step);
          }
        } else if (plan.confirmed.contains(crew.self)) {
          final raw = await board.track(plan);
          final route = await compute(_readPlan, raw);
          if (!valid() || route.cycling) return;
          // Recheck after the potentially slow download and parsing.
          final latest = current(await board(), step);
          if (!valid()) return;
          if (latest?.version == version &&
              latest!.confirmed.contains(crew.self)) {
            if (!launch(route, latest.version)) {
              send({
                "message": "Arrêt non confirmé. Le guidage reste inchangé.",
              });
              return;
            }
            send({
              'launched': true,
              'message': 'Guidage · Plan B · Version ${latest.version}',
            });
            return;
          }
          plan = latest;
          state['message'] = 'Le plan a changé. Vérifiez la version.';
        }
      }
      if (plan != null) {
        final selected = plan;
        state.addAll({
          'version': plan.version,
          'difference': difference(plan),
          'confirmed': plan.confirmed.contains(crew.self),
        });
        try {
          final saved = await (await board.plans()).list(event: board.event);
          state['downloaded'] = saved.any(
            (s) =>
                s.step == step && s.version == selected.version && s.published,
          );
        } catch (_) {
          // A storage error does not change confirmation on the server.
        }
      }
      if (valid()) send(state);
    } catch (_) {
      if (valid()) {
        send({'message': 'Mise à jour impossible. Actualisez le groupe.'});
      }
    } finally {
      api.close();
      if (revision == _revision) _request = null;
    }
  }
}
