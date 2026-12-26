import 'dart:convert';
import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_nav_intent.dart';

const alertCategories = {
  'registration': 'Inscriptions et liste d’attente',
  'changes': 'Modifications et annulations',
  'club': 'Nouvelles sorties',
  'day': 'La veille du départ',
  'hour': 'Une heure avant le départ',
  'weather': 'Météo de mes sorties',
  'recap': 'Bilans et souvenirs',
};

const _labels = {
  'registration': 'Inscription',
  'changes': 'Programme',
  'club': 'Nouvelle sortie',
  'day': 'Préparer la balade',
  'hour': 'Départ imminent',
  'weather': 'Alerte météo',
  'recap': 'Après la balade',
};

const _descriptions = {
  'registration':
      'Places libérées, confirmations et changements de participation',
  'changes': 'Changements de programme, annulations et départs',
  'club': 'Balades proposées par votre club',
  'day': 'Le parcours et les préparatifs du lendemain',
  'hour': 'Heure et point de rendez-vous avant le départ',
  'weather': 'Conditions météo difficiles prévues avant une sortie du club',
  'recap': 'Trajets du groupe, photos et film souvenir',
};

const pushGroup = 'hollybike_rides';

AndroidNotificationChannel pushChannel(String category) =>
    AndroidNotificationChannel(
      'rides_$category',
      alertCategories[category]!,
      groupId: pushGroup,
      description: _descriptions[category],
      importance:
          const {
            'registration',
            'changes',
            'hour',
            'weather',
          }.contains(category)
          ? Importance.high
          : Importance.defaultImportance,
    );

/// The server verifies this pair before returning the destination. Never
/// navigate using the event id supplied by a notification or an intent.
class PushTap {
  const PushTap(this.id, this.receipt, this.target);
  final int id;
  final String receipt;
  final NoticeTarget target;

  String get payload => jsonEncode({
    'notification_id': id,
    'receipt': receipt,
    if (target == NoticeTarget.weather || target == NoticeTarget.registration)
      'screen': target.name,
  });

  static PushTap? parse(Map<String, dynamic> data, [String? action]) {
    final id = int.tryParse('${data['notification_id']}');
    final receipt = data['receipt'];
    if (id == null ||
        id < 1 ||
        id > 0x7fffffff ||
        receipt is! String ||
        receipt.trim().isEmpty ||
        receipt.length > 128) {
      return null;
    }
    final target = action != null && action.isNotEmpty
        ? NoticeTarget.values.where((t) => t.name == action).firstOrNull
        : switch (data) {
            {'screen': 'registration'} ||
            {
              'category': 'registration',
              'type': 'WaitlistNotification',
            } => NoticeTarget.registration,
            {'screen': 'weather'} ||
            {'category': 'weather'} => NoticeTarget.weather,
            _ => NoticeTarget.info,
          };
    return PushTap(id, receipt, target ?? NoticeTarget.info);
  }

  static PushTap? local(NotificationResponse response) {
    if (response.notificationResponseType ==
        NotificationResponseType.notificationDismissed) {
      return null;
    }
    final raw = response.payload;
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      return data is Map<String, dynamic>
          ? parse(data, response.actionId)
          : null;
    } on FormatException {
      return null;
    }
  }
}

/// One projection for foreground delivery and the background Firebase isolate.
/// All presentation decisions are made locally, including allowed action ids.
class PushCard {
  final PushTap tap;
  final String title;
  final String body;
  final AndroidNotificationDetails android;
  const PushCard._(this.tap, this.title, this.body, this.android);

  static PushCard? from(
    Map<String, dynamic> data, {
    required DateTime now,
    bool discreet = false,
  }) {
    final tap = PushTap.parse(data);
    final category = data['category'];
    if (tap == null ||
        category is! String ||
        !alertCategories.containsKey(category)) {
      return null;
    }
    final channel = pushChannel(category);
    final hidden =
        discreet ||
        data['discreet'] == 'true' ||
        data['discreet'] == true ||
        (data['title'] == 'HollyBike' &&
            data['body'] == 'Vous avez une nouvelle notification.');
    final offer =
        !hidden &&
        category == 'registration' &&
        data['type'] == 'WaitlistNotification';
    final weather = category == 'weather';
    final reminder = category == 'hour' || category == 'day';
    final due = offer ? _date(data['due']) : null;
    final start = hidden ? null : _date(data['departure']);
    final expires = category == 'day'
        ? start?.subtract(const Duration(hours: 1))
        : due ?? (reminder || weather || category == 'club' ? start : null);
    if (expires != null && !expires.isAfter(now)) return null;
    final countdown = due ?? (category == 'hour' ? start : null);
    final label = hidden
        ? null
        : offer
        ? 'Place disponible'
        : _labels[category];
    final title = hidden ? 'HollyBike' : _text(data['title'], 'HollyBike');
    final message = _text(data['body'], 'Vous avez une nouvelle notification.');
    final stamp = start == null ? null : _stamp(start, now);
    final body = switch (category) {
      _ when hidden => 'Vous avez une nouvelle notification.',
      _ when due != null => 'Place à confirmer · Échéance ${_stamp(due, now)}',
      'hour' when stamp != null =>
        'Départ $stamp · Retrouvez le groupe au rendez-vous.',
      'day' when stamp != null =>
        'Départ $stamp · Pensez à télécharger le parcours.',
      _ when stamp != null => '$message\nDépart $stamp',
      _ => message,
    };
    final linked = !hidden && data['target'] == 'event_details';
    final actions = <AndroidNotificationAction>[
      if (linked)
        ...switch (category) {
          'weather' => [
            _action(NoticeTarget.weather, 'Prévisions'),
            _action(NoticeTarget.radar, 'Radar'),
          ],
          'recap' => [
            _action(NoticeTarget.group, 'Bilan du groupe'),
            _action(NoticeTarget.photos, 'Souvenirs'),
          ],
          'day' || 'hour' => [
            _action(NoticeTarget.map, 'Carte'),
            _action(NoticeTarget.group, 'Groupe'),
          ],
          'registration' when offer => [
            _action(NoticeTarget.registration, 'Voir la place'),
          ],
          'registration' => [_action(NoticeTarget.group, 'Voir le groupe')],
          _ => [_action(NoticeTarget.info, 'Voir la sortie')],
        },
    ];
    final urgent = offer || category == 'hour' || weather;
    final badge = hidden
        ? 'private'
        : offer
        ? 'offer'
        : category;
    return PushCard._(
      hidden ? PushTap(tap.id, tap.receipt, NoticeTarget.info) : tap,
      title,
      body,
      AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        icon: 'ic_stat_hollybike',
        largeIcon: DrawableResourceAndroidBitmap('hb_notice_$badge'),
        color: !hidden && urgent
            ? const Color(0xffb44610)
            : const Color(0xff006857),
        subText: label,
        category: reminder
            ? AndroidNotificationCategory.reminder
            : AndroidNotificationCategory.event,
        tag: 'ride_${tap.id}',
        importance: channel.importance,
        priority: channel.importance == Importance.high
            ? Priority.high
            : Priority.defaultPriority,
        visibility: NotificationVisibility.private,
        onlyAlertOnce: true,
        styleInformation: BigTextStyleInformation(body),
        actions: actions,
        usesChronometer: countdown != null,
        chronometerCountDown: countdown != null,
        when: countdown?.millisecondsSinceEpoch,
        timeoutAfter: expires?.difference(now).inMilliseconds,
      ),
    );
  }

  static AndroidNotificationAction _action(NoticeTarget target, String label) =>
      AndroidNotificationAction(target.name, label, showsUserInterface: true);

  static String _text(Object? value, String fallback) {
    if (value is! String || value.trim().isEmpty) return fallback;
    return value.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  static DateTime? _date(Object? value) {
    final ms = int.tryParse('$value');
    if (ms == null || ms <= 0 || ms > 8640000000000000) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  // Local time, even before the Flutter UI has loaded the French locale.
  static String _stamp(DateTime value, DateTime now) {
    String pad(int v) => v.toString().padLeft(2, '0');
    final time = '${pad(value.hour)} h ${pad(value.minute)}';
    final day = DateTime(value.year, value.month, value.day);
    if (day == DateTime(now.year, now.month, now.day)) {
      return 'à $time';
    }
    return 'le ${pad(day.day)}/${pad(day.month)} à $time';
  }
}
