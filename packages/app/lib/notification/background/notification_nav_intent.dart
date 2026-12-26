import 'dart:async';

enum NoticeTarget { info, group, map, photos, weather, radar, registration }

typedef NoticeDestination = ({int? event, NoticeTarget target});

class NotificationNavIntent {
  static final _controller = StreamController<NoticeDestination>.broadcast();
  static Stream<NoticeDestination> get stream => _controller.stream;

  static void push(int? eventId, {NoticeTarget target = NoticeTarget.info}) {
    _controller.add((event: eventId, target: target));
  }
}
