import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:intl/intl.dart';

typedef WaitData = Map<String, dynamic>;
typedef WaitRequest = Future<WaitStatus> Function([WaitData? change]);
typedef JoinSeat = Future<bool> Function({int? pilot, int? offer});

class WaitTicket {
  final int id, position;
  final String name;
  final String? pilot;
  final int? deadline;
  final bool priority;
  WaitTicket(WaitData data)
    : id = data['id'],
      name = data['name'],
      pilot = data['pilot'],
      position = data['position'],
      deadline = data['deadline'],
      priority = data['priority'];
  String get label => pilot == null ? 'Pilote' : 'Avec $pilot';
  String get until => DateFormat(
    'dd MMM · HH:mm',
    'fr_FR',
  ).format(DateTime.fromMillisecondsSinceEpoch(deadline!));
}

class WaitStatus {
  final int? people, bikes;
  final int registered,
      motorcycles,
      held,
      heldBikes,
      minutes,
      version,
      waiting,
      now,
      start;
  final bool manager, joined, canOfferSeat, seatOpen;
  final Map<int, String> pilots;
  final WaitTicket? mine;
  final List<WaitTicket> queue;
  WaitStatus(WaitData data)
    : people = data['people'],
      bikes = data['bikes'],
      registered = data['registered'],
      motorcycles = data['motorcycles'],
      held = data['held'],
      heldBikes = data['heldBikes'],
      minutes = data['minutes'],
      version = data['version'],
      waiting = data['waiting'],
      now = data['now'],
      start = data['start'],
      manager = data['manager'],
      joined = data['joined'],
      canOfferSeat = data['canOfferSeat'],
      seatOpen = data['seatOpen'],
      pilots = (data['pilots'] as Map).map(
        (id, name) => MapEntry(int.parse(id), name as String),
      ),
      mine = data['mine'] == null ? null : WaitTicket(data['mine']),
      queue = (data['queue'] as List)
          .cast<WaitData>()
          .map(WaitTicket.new)
          .toList();

  String get responseTime =>
      minutes % 60 == 0 ? '${minutes ~/ 60} h' : '$minutes min';
  bool get enabled =>
      people != null || bikes != null || mine != null || held > 0;
  bool get closed => now >= start;
  bool get peopleFull => people != null && registered + held >= people!;
  bool get bikesFull => bikes != null && motorcycles + heldBikes >= bikes!;
  bool full(int? pilot) => peopleFull || pilot == null && bikesFull;
}

class WaitlistApi {
  final DioClient client;
  final SessionKey session;
  final int event;
  WaitlistApi(this.client, this.session, this.event);

  Future<WaitStatus> call([WaitData? change]) async {
    if ((await client.authPersistence?.currentSession)?.key != session) {
      throw StateError('Session expirée');
    }
    final response = await client.dio.request<WaitData>(
      '/events/$event/waitlist',
      data: change,
      options: Options(
        method: change == null ? 'GET' : 'POST',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    if ((await client.authPersistence?.currentSession)?.key != session) {
      throw StateError('Session expirée');
    }
    return WaitStatus(response.data!);
  }
}
