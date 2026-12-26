import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'guide_audio.dart';

const _key = 'guidance.options.v1';

Future<GuideOptions> readGuideOptions() async {
  try {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw != null) return GuideOptions.read(jsonDecode(raw) as Map);
  } catch (_) {
    // Guidance also works without a preference store.
  }
  return const GuideOptions();
}

Future<bool> saveGuideOptions(GuideOptions options) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return await prefs.setString(_key, jsonEncode(options.toJson()));
  } catch (_) {
    // In guidance, the new settings still apply for the rest of the ride.
    return false;
  }
}
