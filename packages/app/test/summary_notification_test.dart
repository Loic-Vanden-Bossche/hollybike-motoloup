import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/notification/background/notice_ledger.dart';
import 'package:hollybike/notification/background/notification_nav_intent.dart';
import 'package:hollybike/notification/background/push_card.dart';
import 'package:hollybike/notification/background/push_profile.dart';

void main() {
  final now = DateTime.utc(2027, 1, 23);
  const owner = (
    host: 'https://club.invalid',
    email: 'a@club.invalid',
    deviceId: 'bike',
  );

  test(
    'une pause ne peut pas être confondue avec un bilan ou une invitation',
    () {
      final slot = NoticeLedger('device', now).slot(solo: 7, owner: 9);
      final paused = SavedTap(slot.key, paused: true);
      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: 'draft',
        payload: paused.payload,
      );
      final tap = NoticeTap.local(response) as SavedTap;
      expect(tap.paused, isTrue);
      expect(tap.key, slot.key);
      expect(tap.payload, isNot(SavedTap(slot.key).payload));
      expect(PushTap.local(response), isNull);
    },
  );

  test('une sauvegarde hors FCM et le rappel lié retrouvent la même carte', () {
    final offline = NoticeLedger(PushProfile.localScope(owner), now);
    final slot = offline.slot(event: 12);
    final first = SummaryCard.prepare(
      slot,
      active: [],
      discreet: true,
      metrics: '12 km',
    )!;
    expect(first.tap, isA<SavedTap>());
    expect(first.body, isNot(contains('12 km')));
    final current = PushProfile.create(owner);
    final linked = NoticeLedger(current.scope, now, offline.encode());
    expect(linked.slot(event: 12).key, slot.key);
    expect(PushProfile.create(owner).scope, current.scope);
    expect(
      PushProfile.localScope((
        host: 'https://b.invalid',
        email: owner.email,
        deviceId: 'bike',
      )),
      isNot(current.scope),
    );
    linked.clear();
    expect(linked.summaries, isEmpty);
    expect(offline.encode(), isNot(contains(owner.email)));
  });

  test('les horaires du compte incluent le début et excluent la fin', () {
    final normal = PushProfile.create(owner);
    final night = normal.withSettings({'quiet': true});
    expect(normal.quietAt(0), isFalse);
    expect(night.quietAt(1320), isTrue);
    expect(night.quietAt(479), isTrue);
    expect(night.quietAt(480), isFalse);
    final day = normal.withSettings({
      'quiet': true,
      'from': 600,
      'until': 720,
      'zone': 'UTC',
    });
    expect(day.zone, 'UTC');
    expect(day.sameSettings(night), isFalse);
    expect(day.quietAt(599), isFalse);
    expect(day.quietAt(600), isTrue);
    expect(day.quietAt(720), isFalse);
  });
  const metrics = '42 km · 1 h 05 · D+ 330 m';
  PushCard recap({bool discreet = false}) => PushCard.from({
    'notification_id': '41',
    'receipt': 'verified-receipt',
    'category': 'recap',
    'title': 'Sortie du club',
    'body': 'Votre bilan est disponible.',
    'target': 'event_details',
    'discreet': discreet,
  }, now: now)!;

  ActiveNotification active(SummarySlot slot, SummaryCard card) =>
      ActiveNotification(id: slot.id, tag: card.android.tag, body: card.body);

  test('le bilan privé utilise les mesures réellement disponibles', () {
    expect(
      SummaryCard.metrics(meters: 42000, seconds: 3900, ascent: 330),
      metrics,
    );
    expect(SummaryCard.metrics(meters: -1, seconds: double.nan), isEmpty);
    expect(SummaryCard.metrics(seconds: 0), '0 s');
    final ledger = NoticeLedger('a', now);
    final slot = ledger.slot(solo: 123, owner: 42);
    final card = SummaryCard.prepare(
      slot,
      active: [],
      discreet: false,
      metrics: metrics,
    )!;
    expect(card.android.channelId, 'rides_recap');
    expect(card.android.onlyAlertOnce, isTrue);
    expect(card.android.visibility, NotificationVisibility.private);
    expect(card.android.actions!.single.id, 'info');
    expect(card.tap.payload, matches(r'^saved:[a-f0-9]{64}$'));
    final tap = NoticeTap.local(
      NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
        payload: card.tap.payload,
      ),
    ) as SavedTap;
    expect(ledger.summaries[tap.key]!.solo, 123);
    expect(ledger.encode(), isNot(contains(metrics)));
    expect(NoticeLedger('b', now, ledger.encode()).summaries, isEmpty);
    expect(ledger.slot(event: 123).id, isNot(slot.id));
    expect(ledger.slot(solo: 123, owner: 7).tag, isNot(slot.tag));
    expect(
      NoticeTap.local(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.notificationDismissed,
          payload: card.tap.payload,
        ),
      ),
      isNull,
    );
  });

  for (final remoteFirst in [false, true]) {
    for (final hidden in [false, true]) {
      test(
        'un bilan unique, rappel en premier $remoteFirst, discret $hidden',
        () {
          final ledger = NoticeLedger('a', now);
          final first = ledger.slot(event: 123);
          final original = SummaryCard.prepare(
            first,
            active: [],
            discreet: false,
            remote: remoteFirst ? recap(discreet: hidden) : null,
            metrics: remoteFirst ? null : metrics,
          )!;
          final restored = NoticeLedger('a', now, ledger.encode());
          final slot = restored.slot(event: 123);
          expect(slot.id, first.id);
          expect(slot.id, isNegative);
          final merged = SummaryCard.prepare(
            slot,
            active: [active(first, original)],
            discreet: false,
            remote: remoteFirst ? null : recap(discreet: hidden),
            metrics: remoteFirst ? metrics : null,
          )!;
          expect(slot.saved, isTrue);
          expect(merged.android.tag, original.android.tag);
          expect(merged.tap, isA<PushTap>());
          expect(merged.tap.payload, isNot(contains('event_id')));
          if (hidden) {
            expect(merged.android.actions, isEmpty);
            expect(merged.title, 'HollyBike');
            expect(merged.body, 'Vous avez une nouvelle notification.');
            expect(merged.android.largeIcon!.data, 'hb_notice_private');
          } else {
            expect(merged.body, metrics);
            expect(merged.android.actions!.map((a) => a.id), [
              'group',
              'photos',
            ]);
            final tap = NoticeTap.local(
              NotificationResponse(
                notificationResponseType:
                    NotificationResponseType.selectedNotificationAction,
                payload: merged.tap.payload,
                actionId: 'photos',
              ),
            ) as PushTap;
            expect(tap.id, 41);
            expect(tap.receipt, 'verified-receipt');
            expect(tap.target, NoticeTarget.photos);
          }
          expect(
            SummaryCard.prepare(
              slot,
              active: [active(slot, merged)],
              discreet: hidden,
              remote: recap(),
            ),
            isNull,
          );
          expect(
            SummaryCard.prepare(
              slot,
              active: [active(slot, merged)],
              discreet: hidden,
              metrics: metrics,
            ),
            isNull,
          );
          expect(restored.read(only: 41), {slot.tag});
        },
      );
    }
  }

  test('un balayage ou une lecture empêche toute réapparition', () {
    final ledger = NoticeLedger('a', now);
    final slot = ledger.slot(event: 42);
    final local = SummaryCard.prepare(
      slot,
      active: [],
      discreet: false,
      metrics: metrics,
    )!;
    expect(
      SummaryCard.prepare(slot, active: [], discreet: false, remote: recap()),
      isNull,
    );
    expect(
      SummaryCard.prepare(
        slot,
        active: [ActiveNotification(id: slot.id, tag: 'another')],
        discreet: false,
        metrics: '45 km',
      ),
      isNull,
    );
    expect(ledger.read(through: 41), isEmpty);
    expect(local.tap, isA<SavedTap>());
    expect(ledger.delivered(41), isTrue);
    expect(ledger.delivered(42), isFalse);
    ledger.defer(41, 'stale');
    expect(ledger.pending, isEmpty);
  });

  test(
    'les récapitulatifs opaques attendent une résolution vérifiée et expirent',
    () {
      final ledger = NoticeLedger('a', now);
      ledger.defer(3, 'receipt');
      ledger.defer(3, 'duplicate');
      final persisted = ledger.encode();
      expect(NoticeLedger('a', now, persisted).pending, {3: 'receipt'});
      expect(NoticeLedger('b', now, persisted).pending, isEmpty);
      expect(
        NoticeLedger(
          'a',
          now.add(const Duration(hours: 25)),
          persisted,
        ).pending,
        isEmpty,
      );
      ledger.remember(3);
      expect(ledger.pending, isEmpty);
      expect(NoticeLedger('a', now, ledger.encode()).delivered(3), isTrue);
      expect(
        NoticeLedger(
          'a',
          now.add(const Duration(days: 8)),
          ledger.encode(),
        ).delivered(3),
        isFalse,
      );
      for (var i = 1; i <= 700; i++) {
        ledger.remember(i);
        ledger.defer(i + 1000, 'pending');
        ledger.slot(event: i);
      }
      expect(ledger.pending.length, 32);
      expect(ledger.summaries.length, 128);
      expect(ledger.delivered(1), isFalse);
      expect(ledger.delivered(700), isTrue);
    },
  );

  test('UI et moteur Firebase sérialisent la même livraison et peuvent réessayer un échec', () async {
    final dir = await Directory.systemTemp.createTemp('hollybike-notices-');
    addTearDown(() => dir.delete(recursive: true));
    var posts = 0;
    Future<void> deliver({bool fail = false}) =>
        NoticeLedger.access('a', (ledger) async {
          if (ledger.delivered(3)) return;
          ledger.remember(3);
          if (fail) throw StateError('Notification indisponible');
          await Future<void>.delayed(const Duration(milliseconds: 5));
          posts++;
        }, directory: dir);
    await expectLater(deliver(fail: true), throwsStateError);
    await Future.wait([deliver(), deliver()]);
    expect(posts, 1);
  });
}
