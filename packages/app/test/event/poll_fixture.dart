import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/polls/ride_poll.dart';

PollData question() => {
  'title': 'La traversée des Bauges',
  'note': 'Rendez-vous au bord du lac du Bourget.',
  'slots': [
    for (final day in [5, 12])
      PollDate(DateTime(2032, 6, day, 9), DateTime(2032, 6, day, 17)).data,
  ],
  'rides': [
    const PollOption('Col du Granier', 'easy', 1750).data,
    const PollOption('Gorges du Fier', 'technical', 3200).data,
  ],
};

class PollAccount extends Fake implements AuthPersistence {
  AuthSession? user = AuthSession(
    token: '',
    refreshToken: '',
    deviceId: 'test',
    email: 'rider@example.invalid',
    host: 'https://demo.invalid',
  );
  @override
  Future<AuthSession?> get currentSession async => user;
  @override
  Future<AuthSession?> find(SessionKey key) async => user;
  @override
  Future<AuthSession> fresh(AuthSession session) async => session;
}

class PollClub {
  PollData? answer;
  PollData spec = question();
  final changes = <PollData>[];
  int? selected, opened;
  bool manager = true;
  bool closed = false;
  bool created = false;
  RidePoll get poll => RidePoll(payload);
  PollData get payload {
    final scores = [
      for (var i = 0; i < spec['slots'].length * spec['rides'].length; i++)
        {
          'id': i,
          'members': created ? 0 : [8, 5, 4, 3][i],
          'guests': created ? 0 : [2, 1, 1, 0][i],
        },
    ];
    return {
      'id': 11,
      'question': spec,
      'manager': manager,
      'revision': 7,
      'author': 'Léa Martin',
      'open': !closed,
      'now': DateTime(2032, 4, 1).millisecondsSinceEpoch,
      'selected': selected,
      'recommended': closed || created ? null : 0,
      'event': selected == null ? null : 51,
      'mine': answer,
      'tally': {'responses': created ? 0 : 12, 'scores': scores},
    };
  }

  Future<List<PollData>> load() async => [
    {
      'id': 11,
      'title': spec['title'],
      'author': 'Léa Martin',
      'open': !closed,
      'answered': answer != null,
      'dates': 2,
      'rides': 2,
    },
  ];
  Future<RidePoll> create(PollData data) async {
    created = true;
    spec = data;
    return poll;
  }

  Future<RidePoll> request(int id, [PollData? change]) async {
    if (change != null) {
      changes.add(change);
      switch (change['action']) {
        case 'vote':
          answer = change['answer'];
        case 'withdraw':
          answer = null;
        case 'draft':
          selected = change['selected'];
          closed = true;
        case 'close':
          closed = true;
      }
    }
    return poll;
  }

  Future<void> open(int id) async {
    opened = id;
  }
}
