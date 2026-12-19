import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';

typedef InboxJson = Map<String, dynamic>;

const alertCategories = {
  'registration': 'Inscriptions et liste d’attente',
  'changes': 'Modifications et annulations',
  'club': 'Nouvelles sorties',
  'day': 'La veille du départ',
  'hour': 'Une heure avant le départ',
  'recap': 'Bilans et souvenirs',
};

class InboxEntry {
  final int id;
  final DateTime created;
  bool seen;
  final String category;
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
      title = json['notice']['title'],
      body = json['notice']['body'],
      event = json['notice']['event'],
      due = _date(json['notice']['due']),
      departure = _date(json['notice']['departure']);

  static DateTime? _date(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

class InboxPage {
  final int unread;
  final int through;
  final int? next;
  final bool push;
  final List<InboxEntry> items;
  final InboxJson settings;

  InboxPage.fromJson(InboxJson json)
    : unread = json['unread'],
      through = json['through'],
      next = json['next'],
      push = json['push'],
      settings = json['settings'],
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
    final result = await _dio.get<InboxJson>(
      _path,
      queryParameters: {
        'before': ?before,
        if (unread) 'unread': true,
        if (summary) 'summary': true,
      },
      options: _options,
    );
    return InboxPage.fromJson(result.data!);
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
    if (action != 'verify') changed.value++;
    return result.data?['event'];
  }
}
