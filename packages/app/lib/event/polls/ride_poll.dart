import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:intl/intl.dart';

import '../types/event_summary.dart';

typedef PollData = Map<String, dynamic>;
typedef PollRequest = Future<RidePoll> Function(int id, [PollData? change]);
typedef OpenDraft = Future<void> Function(int id);

const levels = {
  'easy': 'Facile',
  'moderate': 'Intermédiaire',
  'technical': 'Technique',
};

String countLabel(int n, String noun) => '$n $noun${n > 1 ? 's' : ''}';

int? pollCents(String input) {
  final text = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final cents =
      int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
  return cents <= 2147483647 ? cents : null;
}

String pollEuros(int? cents) => cents == null
    ? ''
    : '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

class PollDate {
  final DateTime start, finish;
  const PollDate(this.start, this.finish);
  PollDate.read(PollData row)
    : start = DateTime.fromMillisecondsSinceEpoch(row['start']),
      finish = DateTime.fromMillisecondsSinceEpoch(row['finish']);
  PollData get data => {
    'start': start.millisecondsSinceEpoch,
    'finish': finish.millisecondsSinceEpoch,
  };
  String get label {
    final day = DateFormat('EEE d MMM y', 'fr_FR'),
        time = DateFormat('HH:mm', 'fr_FR');
    final end = day.format(start) == day.format(finish)
        ? ''
        : '${day.format(finish)} · ';
    return '${day.format(start)} · ${time.format(start)} – $end${time.format(finish)}';
  }
}

class PollOption {
  final String destination, level;
  final int cost;
  const PollOption(this.destination, this.level, this.cost);
  PollOption.read(PollData row)
    : destination = row['destination'],
      level = row['level'],
      cost = row['cost'];
  PollData get data => {
    'destination': destination,
    'level': level,
    'cost': cost,
  };
  String get caption =>
      '${levels[level]} · ${formatEventMoney(cost)} / personne';
}

class PollResult {
  final int id, members, guests;
  PollResult(PollData score)
    : id = score['id'],
      members = score['members'],
      guests = score['guests'];
  int get people => members + guests;
}

class RidePoll {
  final int id, revision, now, responses;
  final String title, author, note;
  final bool manager, open;
  final int? selected, recommended, event;
  final PollData? mine;
  final List<PollDate> dates;
  final List<PollOption> rides;
  final List<PollResult> scores;

  RidePoll(PollData data)
    : id = data['id'],
      revision = data['revision'],
      now = data['now'],
      responses = data['tally']['responses'],
      title = data['question']['title'],
      author = data['author'],
      note = data['question']['note'] ?? '',
      manager = data['manager'],
      open = data['open'],
      selected = data['selected'],
      recommended = data['recommended'],
      event = data['event'],
      mine = data['mine'],
      dates = [for (final d in data['question']['slots']) PollDate.read(d)],
      rides = [for (final r in data['question']['rides']) PollOption.read(r)],
      scores = [for (final s in data['tally']['scores']) PollResult(s)];

  PollDate date(int choice) => dates[choice % dates.length];
  PollOption ride(int choice) => rides[choice ~/ dates.length];
  bool future(int choice) => date(choice).start.millisecondsSinceEpoch > now;
  PollResult? get highlight =>
      scores.where((s) => s.id == (selected ?? recommended)).firstOrNull;
  Set<int> get choices => {
    for (final id in mine?['picks'] ?? const [])
      if (future(id)) id as int,
  };
}

String pollError(Object e) =>
    switch (e is DioException ? e.response?.statusCode : null) {
      409 => 'Les réponses ou les dates ont changé. Actualisez le sondage avant de continuer.',
      403 => 'Ce sondage n’est plus accessible avec ce compte.',
      400 => 'Vérifiez les dates, les propositions et le budget.',
      _ => 'Impossible de joindre le club. Vérifiez la connexion et réessayez.',
    };

class PollApi {
  final DioClient client;
  final SessionKey session;
  final _cancel = CancelToken();
  PollApi(this.client, this.session);
  void close() => _cancel.cancel();

  Future<T> _send<T>(String path, [PollData? change]) async {
    Future<void> check() async {
      if (_cancel.isCancelled ||
          (await client.authPersistence?.currentSession)?.key != session) {
        throw StateError('Session modifiée');
      }
    }

    await check();
    final response = await client.dio.request<T>(
      '/ride-polls$path',
      data: change,
      cancelToken: _cancel,
      options: Options(
        method: change == null ? 'GET' : 'POST',
        extra: {AuthInterceptor.sessionKey: session},
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    await check();
    return response.data!;
  }

  Future<List<PollData>> list() async =>
      (await _send<List>('')).cast<PollData>();
  Future<RidePoll> create(PollData data) async =>
      RidePoll(await _send<PollData>('', data));
  Future<RidePoll> poll(int id, [PollData? change]) async =>
      RidePoll(await _send<PollData>('/$id', change));
}
