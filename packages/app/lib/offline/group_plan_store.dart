import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hollybike/event/group/outing_board.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';

/// Stored separately from the original route. Only a published copy may guide.
/// All files live inside the active session's private recording directory.
class SavedGroupPlan {
  final File file;
  final int event, step, version;
  final bool published;
  const SavedGroupPlan(
    this.file,
    this.event,
    this.step,
    this.version,
    this.published,
  );

  Future<({String title, String meeting, String activity})> details() async {
    final line = await file
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    final meta = jsonDecode(line);
    return (
      title: meta['title'] as String,
      meeting: meta['meeting'] as String,
      activity: (meta['activity'] ?? 'moto') as String,
    );
  }

  Future<String> track() async {
    if (!published || await file.length() > 16000000) {
      throw const FormatException('Plan indisponible');
    }
    final raw = await file.readAsString();
    final index = raw.indexOf('\n');
    if (index < 0) throw const FormatException('Plan incomplet');
    final track = raw.substring(index + 1);
    await compute(validatePlanTrack, track);
    return track;
  }

  Future<void> remove() async {
    if (await file.exists()) await file.delete();
  }
}

void validatePlanTrack(String track) {
  GuideRoute.read(jsonDecode(track));
}

class GroupPlanStore {
  final Directory root;
  const GroupPlanStore(this.root);

  static final _pattern = RegExp(
    r'^plan-(\d+)-(\d+)-(\d+)-(prepared|published)$',
  );

  File _file(int event, GroupPlan plan) => File(
    '${root.path}/plan-$event-${plan.step}-${plan.version}-${plan.state}',
  );

  Future<List<SavedGroupPlan>> list({int? event}) async {
    final plans = <SavedGroupPlan>[];
    if (!await root.exists()) return plans;
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! File) continue;
      final parts = _pattern.firstMatch(entry.uri.pathSegments.last);
      if (parts == null) continue;
      final id = int.parse(parts[1]!);
      if (event != null && id != event) continue;
      plans.add(
        SavedGroupPlan(
          entry,
          id,
          int.parse(parts[2]!),
          int.parse(parts[3]!),
          parts[4] == 'published',
        ),
      );
    }
    return plans;
  }

  Future<void> save(
    int event,
    GroupPlan plan,
    String title,
    String track,
  ) async {
    if (!const {'prepared', 'published'}.contains(plan.state)) {
      throw const FormatException('Version indisponible');
    }
    await compute(validatePlanTrack, track);
    await root.create(recursive: true);
    final target = _file(event, plan);
    final writing = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      final header = jsonEncode({
        'title': title,
        'meeting': plan.meeting,
        'activity': plan.activity,
      });
      await writing.writeAsString('$header\n$track', flush: true);
      await writing.rename(target.path);
    } finally {
      if (await writing.exists()) await writing.delete();
    }
  }

  // Publication preserves the version and geometry. No authorization to
  // switch routes, nor any participant or confirmation, is cached here.
  Future<void> reconcile(int event, List<GroupPlan> current) async {
    for (final saved in await list(event: event)) {
      final plan = current.where((p) => p.step == saved.step).firstOrNull;
      if (plan == null ||
          plan.version > saved.version ||
          plan.withdrawn && plan.version == saved.version) {
        await saved.remove();
      } else if (plan.published &&
          !saved.published &&
          plan.version == saved.version) {
        await saved.file.rename(_file(event, plan).path);
      }
    }
  }
}
