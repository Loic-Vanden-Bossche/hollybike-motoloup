import 'package:bloc/bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/search/search_destination.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only known tool identifiers, never search text, profiles or event IDs.
class RecentTools extends Cubit<List<SearchDestination>> {
  final String? _key;
  SharedPreferences? _preferences;
  late final Future<void> ready;

  RecentTools(SessionKey? session)
    : _key = session == null ? null : 'explore.tools.${accountFolder(session)}',
      super(const []) {
    ready = _restore();
  }

  static List<SearchDestination> _latest(Iterable<SearchDestination> tools) =>
      tools
          .where((tool) => tool != SearchDestination.places)
          .toSet()
          .take(3)
          .toList();

  Future<void> _restore() async {
    if (_key == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (isClosed) return;
      _preferences = preferences;
      final names = preferences.getStringList(_key) ?? const [];
      final tools = SearchDestination.values.asNameMap();
      emit(_latest([for (final name in names) ?tools[name]]));
    } catch (_) {
      // The directory also works without persistent storage.
    }
  }

  Future<void> record(SearchDestination tool) async {
    if (_key == null || tool == SearchDestination.places) return;
    await ready;
    if (isClosed) return;
    emit(_latest([tool, ...state]));
    try {
      await _preferences?.setStringList(_key, [
        for (final tool in state) tool.name,
      ]);
    } catch (_) {
      // Keep this session's shortcuts if device storage is unavailable.
    }
  }
}
