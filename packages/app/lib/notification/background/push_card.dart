import 'dart:convert';
import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../user_journey/debrief/ride_summary.dart'
    show rideDistance, rideNumber, rideTime;
import 'notice_badge.dart';
import 'notice_ledger.dart';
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
  'day': 'Préparer la sortie',
  'hour': 'Départ imminent',
  'weather': 'Alerte météo',
  'recap': 'Après la sortie',
};

const _descriptions = {
  'registration':
      'Places libérées, confirmations et changements de participation',
  'changes': 'Changements de programme, annulations et départs',
  'club': 'Sorties proposées par votre club',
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

sealed class NoticeTap {
  const NoticeTap();
  String get payload;

  static NoticeTap? local(NotificationResponse response) {
    if (response.notificationResponseType ==
        NotificationResponseType.notificationDismissed) {
      return null;
    }
    final payload = response.payload;
    if (payload != null && RegExp(r'^saved:[a-f0-9]{64}$').hasMatch(payload)) {
      return SavedTap(payload.substring(6));
    }
    if (payload != null && RegExp(r'^paused:[a-f0-9]{64}$').hasMatch(payload)) {
      return SavedTap(payload.substring(7), paused: true);
    }
    return PushTap.local(response);
  }
}

class SavedTap extends NoticeTap {
  final String key;
  final bool paused;
  const SavedTap(this.key, {this.paused = false});
  @override
  String get payload => paused ? 'paused:$key' : 'saved:$key';
}

/// Only the server can resolve the notification ID and receipt to an event.
class PushTap extends NoticeTap {
  const PushTap(this.id, this.receipt, this.target);
  final int id;
  final String receipt;
  final NoticeTarget target;

  @override
  String get payload => jsonEncode({
    'notification_id': id,
    'receipt': receipt,
    if (target == NoticeTarget.weather ||
        target == NoticeTarget.registration ||
        target == NoticeTarget.welcome ||
        target == NoticeTarget.saddles)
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
            {'screen': 'welcome'} => NoticeTarget.welcome,
            {'screen': 'saddles'} => NoticeTarget.saddles,
            {'screen': 'registration'} ||
            {
              'category': 'registration',
              'type': 'WaitlistNotification' || 'ClubNotification',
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

/// One private card per successful save or club event, whichever arrives
/// first. A server recap adds its own verified actions to the same identity.
class SummaryCard {
  final String title, body;
  final NoticeTap tap;
  final AndroidNotificationDetails android;

  SummaryCard._(this.title, this.body, this.tap, this.android);

  static String metrics({num? meters, num? seconds, num? ascent}) {
    bool valid(num? n) => n != null && n.isFinite && n >= 0;
    return [
      if (valid(meters)) rideDistance(meters!),
      if (valid(seconds)) rideTime(seconds!),
      if (valid(ascent)) 'D+ ${rideNumber(ascent!, decimals: 0)} m',
    ].join(' · ');
  }

  /// Update the delivery journal in the same transaction as the platform
  /// call. A failed post throws before the journal is committed.
  static SummaryCard? prepare(
    SummarySlot slot, {
    required Iterable<ActiveNotification> active,
    required bool discreet,
    String? metrics,
    PushCard? remote,
    NoticeBadge? artwork,
  }) {
    if (remote != null && slot.notice == remote.tap.id) return null;
    final previous = active
        .where((n) => n.tag == slot.tag && n.id == slot.id)
        .firstOrNull;
    // Once read or dismissed, even the other source must not revive the card.
    if (slot.published && previous == null) return null;
    final previousBody = previous?.bigText ?? previous?.body;
    if (remote != null) {
      slot.notice = remote.tap.id;
      slot.receipt = remote.tap.receipt;
      if (remote.android.subText == null) slot.discreet = true;
    }
    final hidden = slot.discreet = slot.discreet || discreet;
    final art = !hidden && artwork?.kind == 'recap' ? artwork : null;
    final linked = slot.notice != null && slot.receipt != null;
    final saved = metrics != null || slot.saved;
    final title = hidden
        ? 'HollyBike'
        : saved
        ? (slot.event == null ? 'Balade sauvegardée' : 'Trajet sauvegardé')
        : remote?.title ?? 'Bilan de la sortie';
    final body = hidden
        ? 'Vous avez une nouvelle notification.'
        : metrics?.isNotEmpty == true
        ? metrics!
        : slot.saved && previousBody != null
        ? previousBody
        : !saved && remote != null
        ? remote.body
        : 'Votre bilan est disponible.';
    if (metrics != null && slot.saved && previousBody == body) return null;
    slot.saved = saved;
    final channel = pushChannel('recap');
    final actions = <AndroidNotificationAction>[
      if (!hidden && linked) ...[
        PushCard._action(NoticeTarget.group, 'Bilan du groupe'),
        PushCard._action(NoticeTarget.photos, 'Souvenirs'),
      ] else if (!hidden)
        PushCard._action(
          NoticeTarget.info,
          slot.event == null ? 'Voir la balade' : 'Voir la sortie',
        ),
    ];
    return SummaryCard._(
      title,
      body,
      linked
          ? PushTap(slot.notice!, slot.receipt!, NoticeTarget.info)
          : SavedTap(slot.key),
      AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        icon: 'ic_stat_hollybike',
        largeIcon:
            art?.icon ??
            DrawableResourceAndroidBitmap(
              hidden ? 'hb_notice_private' : 'hb_notice_recap',
            ),
        color: art?.color ?? const Color(0xff006857),
        category: AndroidNotificationCategory.event,
        tag: slot.tag,
        importance: channel.importance,
        visibility: NotificationVisibility.private,
        onlyAlertOnce: true,
        styleInformation: BigTextStyleInformation(body),
        actions: actions,
      ),
    );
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

  static String badgeFor(Map<String, dynamic> data, bool discreet) {
    if (discreet ||
        data['discreet'] == 'true' ||
        data['discreet'] == true ||
        (data['title'] == 'HollyBike' &&
            data['body'] == 'Vous avez une nouvelle notification.')) {
      return 'private';
    }
    if (data['category'] == 'registration' &&
        data['type'] == 'WaitlistNotification') {
      return 'offer';
    }
    final category = data['category'];
    return category is String && alertCategories.containsKey(category)
        ? category
        : 'private';
  }

  static PushCard? from(
    Map<String, dynamic> data, {
    required DateTime now,
    bool discreet = false,
    NoticeBadge? artwork,
  }) {
    final tap = PushTap.parse(data);
    final category = data['category'];
    if (tap == null ||
        category is! String ||
        !alertCategories.containsKey(category)) {
      return null;
    }
    final channel = pushChannel(category);
    final badge = badgeFor(data, discreet);
    final hidden = badge == 'private';
    final offer = badge == 'offer';
    final art = !hidden && artwork?.kind == badge ? artwork : null;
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
          'registration' when data['screen'] == 'welcome' => [
            _action(NoticeTarget.welcome, 'Mon échange'),
          ],
          'registration' when data['screen'] == 'saddles' => [
            _action(NoticeTarget.saddles, 'Mon échange'),
          ],
          'registration' when data['type'] == 'ClubNotification' => [
            _action(NoticeTarget.registration, 'Mon inscription'),
          ],
          'registration' => [_action(NoticeTarget.group, 'Voir le groupe')],
          _ => [_action(NoticeTarget.info, 'Voir la sortie')],
        },
    ];
    final urgent = offer || category == 'hour' || weather;
    return PushCard._(
      hidden ? PushTap(tap.id, tap.receipt, NoticeTarget.info) : tap,
      title,
      body,
      AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        icon: 'ic_stat_hollybike',
        largeIcon:
            art?.icon ?? DrawableResourceAndroidBitmap('hb_notice_$badge'),
        color:
            art?.color ??
            (!hidden && urgent
                ? const Color(0xffb44610)
                : const Color(0xff006857)),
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
