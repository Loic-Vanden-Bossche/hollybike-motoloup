import 'dart:async';

import '../../auth/types/auth_session.dart';

enum NoticeTarget { info, group, map, photos, weather, radar, registration }

typedef NoticeDestination = ({int? event, NoticeTarget target});
typedef SavedDestination = ({
  SessionKey session,
  int? event,
  int? solo,
  int? owner,
  bool paused,
});

class NotificationNavIntent {
  static final _controller = StreamController<NoticeDestination>.broadcast();
  static Stream<NoticeDestination> get stream => _controller.stream;
  static final _saved = StreamController<SavedDestination>.broadcast();
  static Stream<SavedDestination> get saved => _saved.stream;

  static void openSaved(SavedDestination destination) =>
      _saved.add(destination);

  static void push(int? eventId, {NoticeTarget target = NoticeTarget.info}) {
    _controller.add((event: eventId, target: target));
  }
}
