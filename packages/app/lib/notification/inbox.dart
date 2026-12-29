import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';

import 'background/app_notifications.dart';

export 'background/push_card.dart' show alertCategories;

typedef InboxJson = Map<String, dynamic>;

class InboxEntry {
  final int id;
  final DateTime created;
  bool seen;
  final String category;
  final String? screen;
  final String title;
  final String body;
  final int? event;
  final DateTime? due;
  final DateTime? departure;

  InboxEntry.fromJson(InboxJson json)
    : id = json['id'],
      created = _date(json['created'])!,
      seen = json['seen'],
      category = json['notice']['category'],
      screen = json['notice']['screen'],
      title = json['notice']['title'],
      body = json['notice']['body'],
      event = json['notice']['event'],
      due = _date(json['notice']['due']),
      departure = _date(json['notice']['departure']);

  static DateTime? _date(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

class PendingOffer {
  final int event;
  final String title;
  final DateTime due;

  PendingOffer.fromJson(InboxJson json)
    : event = json['event'],
      title = json['title'],
      due = DateTime.fromMillisecondsSinceEpoch(json['due']);

  bool matches(InboxEntry entry) =>
      entry.event == event &&
      entry.category == 'registration' &&
      entry.due == due;
}

class InboxPage {
  final int unread;
  final int through;
  final int? next;
  final bool push;
  final bool weatherAlerts;
  final List<InboxEntry> items;
  final List<PendingOffer>? offers;
  final InboxJson settings;

  InboxPage.fromJson(InboxJson json)
    : unread = json['unread'],
      through = json['through'],
      next = json['next'],
      push = json['push'],
      weatherAlerts = json['weatherAlerts'] == true,
      settings = json['settings'],
      offers = json['offers'] == null
          ? null
          : [for (final item in json['offers']) PendingOffer.fromJson(item)],
      items = [for (final item in json['items']) InboxEntry.fromJson(item)];
}

class InboxApi {
  InboxApi(this._dio, this.owner);
  final Dio _dio;
  final SessionKey owner;
  static const _path = '/notifications/inbox';

  // No message contents or credentials are kept in a process-wide cache.
  static final changed = ValueNotifier<int>(0);

  Options get _options => Options(
    extra: {AuthInterceptor.sessionKey: owner},
    sendTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 10),
  );

  Future<InboxPage> page({
    int? before,
    bool unread = false,
    bool summary = false,
  }) async {
    final revision = changed.value;
    final result = await _dio.get<InboxJson>(
      _path,
      queryParameters: {
        'before': ?before,
        if (unread) 'unread': true,
        if (summary) 'summary': true,
        if (!summary) 'offers': true,
      },
      options: _options,
    );
    final page = InboxPage.fromJson(result.data!);
    // The same rider can change preferences on a different phone. A GET
    // started before a local save must never undo that newer choice.
    if (before == null &&
        revision == changed.value &&
        defaultTargetPlatform == TargetPlatform.android) {
      await AppNotifications.syncInbox(
        owner,
        'snapshot',
        settings: page.settings,
      );
    }
    return page;
  }

  Future<int?> change(
    String action, {
    int? id,
    int? through,
    String? receipt,
    InboxJson? settings,
  }) async {
    final result = await _dio.post<InboxJson>(
      _path,
      data: {
        'action': action,
        'id': ?id,
        'through': ?through,
        'receipt': ?receipt,
        'settings': ?settings,
      },
      options: _options,
    );
    if (action != 'verify') {
      changed.value++;
      if (defaultTargetPlatform == TargetPlatform.android) {
        await AppNotifications.syncInbox(
          owner,
          action,
          id: id,
          through: through,
          settings: settings,
        );
      }
    }
    return result.data?['event'];
  }
}
