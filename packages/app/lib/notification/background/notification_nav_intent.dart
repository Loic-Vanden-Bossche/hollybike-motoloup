import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../auth/types/auth_session.dart';

enum NoticeTarget {
  info,
  group,
  map,
  photos,
  weather,
  radar,
  registration,
  welcome,
  saddles,
}

/// Scoped to a single details route. A failed fetch, pop or account switch
/// cannot acknowledge another route, even for the same event.
class NoticeOpen extends UniqueKey {
  NoticeOpen(this.owner, VoidCallback ready) : _onReady = _once(ready);
  final SessionKey owner;
  final VoidCallback _onReady;

  static VoidCallback _once(VoidCallback? callback) => () {
    final ready = callback;
    callback = null;
    ready?.call();
  };

  void acknowledge(SessionKey? session) {
    if (session == owner) _onReady();
  }
}

typedef NoticeDestination = ({
  int? event,
  NoticeTarget target,
  NoticeOpen? opening,
});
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

  static void push(
    int? eventId, {
    NoticeTarget target = NoticeTarget.info,
    NoticeOpen? opening,
  }) {
    _controller.add((event: eventId, target: target, opening: opening));
  }
}
