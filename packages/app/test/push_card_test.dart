import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/background/app_notifications.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/background/push_card.dart';
import 'package:hollybike/notification/background/push_profile.dart';

void main() {
  final now = DateTime(2026, 12, 19, 23, 45);
  final time = now.add(const Duration(minutes: 30)).millisecondsSinceEpoch;
  const base = {
    'notification_id': '444',
    'receipt': 'test-receipt',
    'event_id': '7',
    'target': 'event_details',
    'title': 'Le col du Chat',
    'body': 'Votre sortie.',
    'type': 'RideReminderNotification',
  };
  Map<String, dynamic> data(String category) => {...base, 'category': category};
  final offer = {
    ...data('registration'),
    'type': 'WaitlistNotification',
    'due': '$time',
  };
  final hour = {...data('hour'), 'departure': '$time'};

  test(
    'une alerte de publication ouvre l’inscription sans simuler une offre',
    () {
      final card = PushCard.from({
        ...data('registration'),
        'type': 'ClubNotification',
        'departure': '$time',
      }, now: now)!;
      expect(card.tap.target, NoticeTarget.registration);
      expect(card.android.actions!.single.id, 'registration');
      expect(card.android.usesChronometer, isFalse);
    },
  );

  test('all channels use a HollyBike badge and keep their original ids', () {
    final icons = <Object>{};
    for (final key in alertCategories.keys) {
      final card = PushCard.from(data(key), now: now)!;
      final android = card.android;
      expect(android.channelId, 'rides_$key');
      expect(android.icon, 'ic_stat_hollybike');
      expect(android.visibility, NotificationVisibility.private);
      expect(android.onlyAlertOnce, isTrue);
      expect(android.tag, 'ride_444');
      expect(android.subText, isNotEmpty);
      expect(android.actions!.every((a) => a.showsUserInterface), isTrue);
      icons.add(android.largeIcon!.data);
      expect(card.title, base['title']);
      expect(card.tap.payload, isNot(contains('event_id')));
      expect(card.tap.payload, isNot(contains('col du Chat')));
    }
    icons.add(PushCard.from(offer, now: now)!.android.largeIcon!.data);
    icons.add(
      PushCard.from(hour, now: now, discreet: true)!.android.largeIcon!.data,
    );
    expect(icons.length, 9);
    for (final icon in icons) {
      expect(
        File('android/app/src/main/res/drawable-nodpi/$icon.png').existsSync(),
        isTrue,
      );
    }
  });

  test(
    'H-1 and waitlist have a native countdown, no late or negative countdown',
    () {
      for (final push in [offer, hour]) {
        final card = PushCard.from(push, now: now)!;
        expect(card.android.when, time);
        expect(card.android.chronometerCountDown, isTrue);
        expect(card.android.usesChronometer, isTrue);
        expect(card.android.timeoutAfter, 1800000);
        expect(card.body, contains('le 20/12 à 00 h 15'));
        expect(
          PushCard.from(push, now: now.add(const Duration(minutes: 30))),
          isNull,
        );
        expect(
          PushCard.from(push, now: now.add(const Duration(days: 1))),
          isNull,
        );
      }
      expect(
        PushCard.from(offer, now: now)!.android.actions!.single.id,
        'registration',
      );
      expect(PushCard.from({...hour, 'category': 'day'}, now: now), isNull);
      final tomorrow = PushCard.from({
        ...hour,
        'category': 'day',
        'departure': now.add(const Duration(days: 1)).millisecondsSinceEpoch,
      }, now: now)!;
      expect(
        tomorrow.android.timeoutAfter,
        const Duration(hours: 23).inMilliseconds,
      );
      expect(tomorrow.android.usesChronometer, isFalse);
      expect(tomorrow.body, contains('télécharger'));
      expect(
        PushCard.from(data('registration'), now: now)!.android.usesChronometer,
        isFalse,
      );
    },
  );

  test('The offer and its action have the same verified destination', () {
    final card = PushCard.from(offer, now: now)!;
    expect(PushTap.parse(offer)!.target, NoticeTarget.registration);
    expect(PushTap.parse(offer, '')!.target, NoticeTarget.registration);
    expect(jsonDecode(card.tap.payload), {
      'notification_id': 444,
      'receipt': 'test-receipt',
      'screen': 'registration',
    });
    for (final action in [null, card.android.actions!.single.id]) {
      final tap = PushTap.local(
        NotificationResponse(
          notificationResponseType: action == null
              ? NotificationResponseType.selectedNotification
              : NotificationResponseType.selectedNotificationAction,
          actionId: action,
          payload: card.tap.payload,
        ),
      );
      expect(tap!.target, NoticeTarget.registration);
    }
    expect(PushTap.parse(data('registration'))!.target, NoticeTarget.info);
  });

  test('privacy overrides contents, action, icon and times, even on legacy messages', () {
    for (final card in [
      PushCard.from(offer, now: now, discreet: true)!,
      PushCard.from({...hour, 'discreet': 'true'}, now: now)!,
      PushCard.from({
        ...offer,
        'title': 'HollyBike',
        'body': 'Vous avez une nouvelle notification.',
      }, now: now)!,
    ]) {
      expect(card.title, 'HollyBike');
      expect(card.body, 'Vous avez une nouvelle notification.');
      expect(card.android.subText, isNull);
      expect(card.tap.target, NoticeTarget.info);
      expect(card.android.actions, isEmpty);
      expect(card.android.largeIcon!.data, 'hb_notice_private');
      expect(card.android.when, isNull);
      expect(card.android.timeoutAfter, isNull);
      expect(card.android.usesChronometer, isFalse);
    }
  });

  test('actions round-trip through the same warm or cold start payload', () {
    for (final (category, targets) in [
      ('day', [NoticeTarget.map, NoticeTarget.group]),
      ('hour', [NoticeTarget.map, NoticeTarget.group]),
      ('recap', [NoticeTarget.group, NoticeTarget.photos]),
      ('registration', [NoticeTarget.group]),
      ('club', [NoticeTarget.info]),
      ('changes', [NoticeTarget.info]),
    ]) {
      final card = PushCard.from(data(category), now: now)!;
      expect(
        card.android.actions!.map((a) => a.id),
        targets.map((t) => t.name),
      );
      for (final action in card.android.actions!) {
        final tap = PushTap.local(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: action.id,
            payload: card.tap.payload,
          ),
        )!;
        expect(tap.target.name, action.id);
        expect(tap.id, 444);
        expect(jsonDecode(tap.payload), {
          'notification_id': 444,
          'receipt': 'test-receipt',
        });
      }
    }
    final deleted = PushCard.from({
      ...data('changes'),
      'target': 'notifications_inbox',
    }, now: now)!;
    expect(deleted.android.actions, isEmpty);
    expect(PushTap.parse(base, 'delete')!.target, NoticeTarget.info);
    expect(
      PushTap.local(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.notificationDismissed,
          payload: deleted.tap.payload,
        ),
      ),
      isNull,
    );
  });

  test(
    'Weather notices expire at departure and open only verified targets',
    () {
      final payload = {
        ...data('weather'),
        'departure': '$time',
        'body': 'Départ · fortes rafales.',
      };
      final card = PushCard.from(payload, now: now)!;
      expect(card.body, contains('fortes rafales'));
      expect(card.android.timeoutAfter, 1800000);
      expect(card.android.actions!.map((a) => a.id), ['weather', 'radar']);
      expect(card.tap.target, NoticeTarget.weather);
      for (final action in [null, 'radar']) {
        final tap = PushTap.local(
          NotificationResponse(
            notificationResponseType: action == null
                ? NotificationResponseType.selectedNotification
                : NotificationResponseType.selectedNotificationAction,
            actionId: action,
            payload: card.tap.payload,
          ),
        )!;
        expect(
          tap.target,
          action == null ? NoticeTarget.weather : NoticeTarget.radar,
        );
        expect(tap.payload, isNot(contains('event_id')));
      }
      expect(
        PushCard.from(payload, now: DateTime.fromMillisecondsSinceEpoch(time)),
        isNull,
      );
      final discreet = PushCard.from(payload, now: now, discreet: true)!;
      expect(discreet.android.actions, isEmpty);
      expect(discreet.tap.payload, isNot(contains('weather')));
      expect(discreet.body, isNot(contains('rafales')));
    },
  );

  test('invalid or unrecognized messages never create a card', () {
    for (final bad in [
      data('unrelated'),
      {...hour, 'notification_id': 'x'},
      {...hour, 'notification_id': '0'},
      {...hour, 'notification_id': '2147483648'},
      {...hour, 'receipt': ' '},
      {...hour, 'receipt': 1},
    ]) {
      expect(PushCard.from(bad, now: now), isNull);
    }
    expect(
      PushTap.local(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: '{not JSON',
        ),
      ),
      isNull,
    );
  });

  test('background delivery belongs to one app account and respects local preferences', () {
    const owner = (
      email: 'a@example.invalid',
      host: 'https://test.invalid',
      deviceId: 'demo',
    );
    final first = PushProfile.create(owner);
    final next = PushProfile.create(owner);
    expect(first.id, matches(r'^[a-f0-9]{32}$'));
    final push = {...hour, 'presentation_id': first.id};
    expect(first.belongsTo(owner), isTrue);
    expect(
      first.belongsTo((
        email: owner.email,
        host: 'other',
        deviceId: owner.deviceId,
      )),
      isFalse,
    );
    expect(
      first.belongsTo((
        email: 'b@example.invalid',
        host: owner.host,
        deviceId: owner.deviceId,
      )),
      isFalse,
    );
    expect(first.accepts(push), isTrue);
    expect(first.accepts(hour), isFalse);
    expect(next.accepts(push), isFalse);
    expect(
      first
          .withSettings({
            'muted': ['hour'],
          })
          .accepts(push),
      isFalse,
    );
    final disabled = first.withSettings({'enabled': false});
    expect(disabled.accepts(push), isFalse);
    expect(disabled.sameSettings(first), isFalse);
    final restored = disabled.withSettings({'enabled': true, 'muted': []});
    expect(restored.sameSettings(first), isTrue);
    expect(restored.accepts(push), isTrue);
    final private = first.withSettings({'discreet': true});
    expect(private.sameSettings(first), isFalse);
    expect(private.accepts(push), isTrue);
    expect(private.discreet, isTrue);
  });

  test('clearing read pushes only matches tagged cards and preserves service id 444', () {
    expect(
      AppNotifications.rideId(
        const ActiveNotification(id: 444, channelId: 'tracking_channel'),
      ),
      isNull,
    );
    expect(
      AppNotifications.rideId(
        const ActiveNotification(id: 444, channelId: 'ride_guidance'),
      ),
      isNull,
    );
    expect(
      AppNotifications.rideId(
        const ActiveNotification(id: 444, tag: 'ride_444'),
      ),
      444,
    );
    expect(
      AppNotifications.rideId(const ActiveNotification(id: 0, tag: 'ride_23')),
      23,
    );
    expect(
      AppNotifications.rideId(
        const ActiveNotification(id: 0, tag: 'ride_unknown'),
      ),
      isNull,
    );
  });
}
