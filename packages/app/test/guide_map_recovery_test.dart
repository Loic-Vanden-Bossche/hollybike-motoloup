import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/journey/navigation/guide_map.dart';
import 'package:hollybike/journey/navigation/guide_pin.dart';
import 'package:hollybike/journey/navigation/guide_route.dart';
import 'package:hollybike/journey/navigation/guide_session.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const trace = ValueKey('local'), web = ValueKey('online');
  late VoidCallback loaded, failed;
  final status = <bool>[];
  Widget surface({bool day = true}) => Directionality(
    textDirection: TextDirection.ltr,
    child: GuideMapHost(
      key: ValueKey(day),
      onMapUnavailable: status.add,
      fallback: const SizedBox(key: trace),
      builder: (ready, fail) {
        loaded = ready;
        failed = fail;
        return const SizedBox(key: web);
      },
    ),
  );
  setUp(status.clear);

  testWidgets('a timed-out or replaced map cannot hide the active trace', (
    t,
  ) async {
    await t.pumpWidget(surface());
    final expired = loaded;
    await t.pump(const Duration(seconds: 12));
    expect(status, [true]);
    expect(find.byKey(web), findsNothing);
    expect(find.byKey(trace), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
    expect(find.byKey(web), findsOneWidget);
    expired();
    await t.pump();
    expect(find.byKey(trace), findsOneWidget);
    loaded();
    await t.pump();
    expect(find.byKey(trace), findsNothing);
    expect(status, [true, false]);

    final oldFailure = failed;
    await t.pumpWidget(surface(day: false));
    oldFailure();
    await t.pump();
    expect(find.byKey(trace), findsOneWidget);
    expect(find.byKey(web), findsOneWidget);
    loaded();
    await t.pump();
    expect(find.byKey(trace), findsNothing);
    expect(status, [true, false, false]);
  });

  testWidgets(
    'bounded backoff survives flapping, stops on disposal and resets on recovery',
    (t) async {
      await t.pumpWidget(surface());
      for (final delay in [10, 30, 120]) {
        failed();
        failed();
        await t.pump(Duration(seconds: delay - 1));
        expect(find.byKey(trace), findsOneWidget);
        expect(find.byKey(web), findsNothing);
        await t.pump(const Duration(seconds: 1));
        expect(find.byKey(web), findsOneWidget);
        loaded();
        await t.pump();
      }
      failed();
      await t.pump(const Duration(minutes: 10));
      expect(find.byKey(web), findsNothing);
      expect(find.byKey(trace), findsOneWidget);

      await t.pumpWidget(surface(day: false));
      failed();
      await t.pump(const Duration(seconds: 10));
      loaded();
      await t.pump(const Duration(minutes: 1));
      failed();
      await t.pump(const Duration(seconds: 10));
      expect(find.byKey(web), findsOneWidget);
      failed();
      await t.pumpWidget(const SizedBox());
      final changes = status.length;
      loaded();
      await t.pump(const Duration(minutes: 10));
      expect(status, hasLength(changes));
    },
  );

  test(
    'only fresh fixes can carry pins and each new document gets its own track',
    () {
      final session = GuideSession(
        GuideRoute.read({
          'points': [
            [6, 45, 0],
            [6, 45.01, 1112],
          ],
        }),
      )..accept(const GuideFix(Location(6, 45), 1000, 3, 5, 0), 1000);
      GuideMap view({bool valid = true, double top = 0}) => GuideMap(
        session: session,
        day: true,
        valid: valid,
        insets: EdgeInsets.only(top: top),
        pins: const [
          GuidePin(point: Location(6, 45.005), label: 'AB', kind: 'rider'),
        ],
        fallback: const SizedBox(),
      );
      final frames = GuideMapFrames();
      final first = frames.script(view(), reduced: false)!;
      expect(first, contains('"route"'));
      expect(first, contains('AB'));
      expect(frames.script(view(), reduced: false), isNull);
      final rotated = frames.script(view(top: 80), reduced: false)!;
      expect(rotated, isNot(contains('"route"')));
      final lost = frames.script(view(valid: false), reduced: false)!;
      expect(lost, isNot(contains('AB')));
      expect(lost, isNot(contains('"turn"')));
      expect(GuideMapFrames().script(view(), reduced: false), first);
    },
  );
}
