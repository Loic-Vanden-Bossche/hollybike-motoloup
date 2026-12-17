import 'package:bloc/bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeBloc extends Cubit<ThemeMode> {
  static const _key = 'appearance.mode';
  final SharedPreferences? _preferences;

  ThemeBloc(this._preferences)
    : super(switch (_preferences?.get(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      });

  Future<void> select(ThemeMode mode) async {
    if (mode == state) return;
    emit(mode);
    try {
      await _preferences?.setString(_key, mode.name);
    } catch (_) {
      // Keep the current selection even if device storage is unavailable.
    }
  }
}
