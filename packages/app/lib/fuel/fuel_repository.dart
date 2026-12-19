import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const fuelTypes = ['SP98', 'E10', 'SP95', 'E85', 'Gazole', 'GPLc'];

class FuelPreferences {
  FuelPreferences(this.key);
  final String key;

  static FuelPreferences? current(BuildContext context) {
    final session = context.read<AuthBloc>().state.authSession;
    final profile = context.read<ProfileBloc>().currentProfile;
    if (session == null || profile is! ProfileLoadSuccessEvent) return null;
    return FuelPreferences('fuel.${session.host}.${profile.profile.id}');
  }

  Future<Map<String, dynamic>> read() async {
    final raw = (await SharedPreferences.getInstance()).get(key);
    if (raw is! String) return {};
    try {
      final values = jsonDecode(raw);
      if (values is Map<String, dynamic>) return values;
    } on FormatException {
      // A damaged preference should never prevent access to the map.
    }
    return {};
  }

  Future<bool> save(Map<String, dynamic> values) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(key, jsonEncode(values));
  }
}

/// One bounded, replaceable snapshot of public stations. GPS fixes, routes,
/// user identifiers and authentication headers are never written to it.
class FuelRepository {
  FuelRepository(this.client);
  final DioClient client;
  final _cancel = CancelToken();

  void close() => _cancel.cancel();

  Future<Map<String, dynamic>?> _post(String resource, Object data) async {
    try {
      final result = await client.dio
          .post<Map<String, dynamic>>(
            '/fuel/$resource',
            data: data,
            cancelToken: _cancel,
            options: Options(receiveTimeout: const Duration(seconds: 15)),
          )
          .timeout(const Duration(seconds: 18));
      return result.data;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> route(Map<String, dynamic> trip) =>
      _post('route', trip);

  Future<Map<String, dynamic>?> groupRange(
    int stepId, {
    String action = 'read',
    int? reach,
    int? full,
    String? fuel,
  }) => _post('range', {
    'stepId': stepId,
    'action': action,
    if (action == 'share') ...{'reach': reach, 'full': full, 'fuel': fuel},
  });

  Future<File> _snapshot() async {
    final dir = await getTemporaryDirectory();
    return File('${dir.path}/fuel-fr-v1.json');
  }

  Future<Map<String, dynamic>?> cached() async {
    try {
      final data = jsonDecode(
        await (await _snapshot()).readAsString(),
      ) as Map<String, dynamic>;
      if (DateTime.now().millisecondsSinceEpoch - (data['fetchedAt'] as int) <
          const Duration(days: 3).inMilliseconds) {
        return data;
      }
    } catch (_) {
      // A missing or evicted cache is normal.
    }
    return null;
  }

  Future<Map<String, dynamic>?> catalog(List<dynamic> centers) async {
    final data = await _post('stations', {'centers': centers});
    if (data == null ||
        data['stations'] is! List ||
        data['fetchedAt'] is! int) {
      return null;
    }
    try {
      final target = await _snapshot();
      final temp = File(
        '${target.path}.${DateTime.now().microsecondsSinceEpoch}',
      );
      await temp.writeAsString(jsonEncode(data));
      await temp.rename(target.path);
    } catch (_) {
      // Still usable in memory.
    }
    return data;
  }

  // At most one sample per 10 km, even for long, dense GPX tracks.
  static List<List<double>> samples(List<dynamic> track) {
    if (track.isEmpty) return [];
    final result = <List<double>>[];
    final total = (track.last[2] as num).toDouble();
    var i = 0;
    for (double d = 0; d < total && result.length < 63; d += 10000) {
      while (i + 1 < track.length - 1 && track[i + 1][2] < d) {
        i++;
      }
      final a = track[i], b = track[i + 1];
      final t = (d - a[2]) / math.max(0.001, b[2] - a[2]);
      result.add([
        for (int k = 0; k < 2; k++)
          ((a[k] + (b[k] - a[k]) * t) * 100).round() / 100,
      ]);
    }
    result.add([
      for (int k = 0; k < 2; k++) (track.last[k] * 100).round() / 100,
    ]);
    return result;
  }
}
