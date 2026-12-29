import 'package:hollybike/cycling/cycle_profile.dart';

import 'group_board.dart';
import 'outing_board.dart';
import 'ride_group.dart';

const branchKinds = {
  'approach': 'Départ',
  'short': 'Boucle courte',
  'long': 'Boucle longue',
  'summit': 'Sommet',
};
const branchStates = {
  'pending': 'Vérification en attente',
  'ready': 'Groupe prêt',
  'blocked': 'Départ en attente',
  'review': 'À revérifier',
  'go': 'Départ donné',
};
const localMarks = {
  'here': 'Je suis arrivé',
  'pause': 'Je fais une pause',
  'left': 'Je rentre de mon côté',
};
const branchMarks = {
  'here': 'Présence reçue',
  'pause': 'En pause',
  'left': 'Rentre de son côté',
};

String activityName(String key) =>
    key == 'moto' ? 'Moto' : cycleLabels[key] ?? 'Vélo';

String arrivalWindow(int? from, int? until) {
  if (from == null || until == null) return 'Arrivée inconnue';
  if (from == until) return groupClock(from);
  return '${groupClock(from)} – ${groupClock(until)}';
}

class Departure {
  final int id, step, depart, at, lead;
  final int? sweep, updated, from, until, meters, climb;
  final String name, kind, meeting, activity, pace, ready;
  final String? closed, reason, source, effort;
  final List<int> members;
  Departure.fromJson(BoardData d)
    : id = d['id'],
      name = d['name'],
      kind = d['kind'],
      step = d['step'],
      activity = d['activity'],
      pace = d['pace'],
      depart = d['depart'],
      meeting = d['meeting'],
      at = d['at'],
      lead = d['lead'],
      sweep = d['sweep'],
      members = List<int>.from(d['members'] ?? []),
      closed = d['closed'],
      ready = d['ready'] ?? 'pending',
      reason = d['reason'],
      updated = d['updated'],
      from = d['from'],
      until = d['until'],
      source = d['source'],
      meters = d['meters'],
      climb = d['climb'],
      effort = d['effort'];

  bool get loop => kind == 'short' || kind == 'long';
  bool get cycling => activity != 'moto';
  bool get open => closed == null;
  bool manages(RideMember who) =>
      who.organizer || lead == who.id || sweep == who.id;
  String get vehicles => cycling ? 'vélos' : 'motos';
  String get kindTitle => branchKinds[kind] ?? 'Départ';
  String get window => arrivalWindow(from, until);
  String get state => [
    branchStates[ready] ?? 'En attente',
    if (reason?.isNotEmpty == true) reason!,
    if (updated != null) groupClock(updated!),
  ].join(' · ');
}

class BranchRequest {
  final int id, branch;
  final int? to, until;
  final String kind;
  final String? text, meeting;
  final List<int> members, pending;

  BranchRequest.fromJson(BoardData d)
    : id = d['id'],
      kind = d['kind'],
      branch = d['branch'],
      to = d['to'],
      members = List<int>.from(d['members'] ?? []),
      pending = List<int>.from(d['pending'] ?? []),
      text = d['text'],
      until = d['until'],
      meeting = d['meeting'];

  bool get detached => kind == 'detach' && pending.isEmpty;
}

class MealCount {
  final int people, vehicles, late;
  final String activity;
  final int? from, until;

  MealCount.fromJson(BoardData d)
    : people = d['people'],
      vehicles = d['vehicles'],
      late = d['late'],
      activity = d['activity'],
      from = d['from'],
      until = d['until'];
}

typedef BranchMark = ({String state, int at});
typedef BranchCount = ({
  int here,
  int people,
  int presentVehicles,
  int vehicles,
  int missing,
});

class Coordination {
  final int version, updated;
  final int? at, commonStep, volunteer;
  final String? meeting;
  final String briefing;
  final bool mealOnly;
  final List<MealCount> meal;
  final List<Departure> branches;
  final List<BranchRequest> requests;
  final Map<(int, int), BranchMark> marks;

  Coordination.fromJson(BoardData d)
    : version = d['version'],
      updated = d['updated'] ?? 0,
      at = d['at'],
      commonStep = d['commonStep'],
      volunteer = d['volunteer'],
      meeting = d['meeting'],
      briefing = d['briefing'] ?? '',
      mealOnly = d['mealOnly'] == true,
      meal = [for (final m in d['meal'] ?? []) MealCount.fromJson(m)],
      branches = [for (final b in d['branches'] ?? []) Departure.fromJson(b)],
      requests = [
        for (final r in d['requests'] ?? []) BranchRequest.fromJson(r),
      ],
      marks = {
        for (final m in d['marks'] ?? [])
          (m['branch'] as int, m['member'] as int): (
            state: m['state'] as String,
            at: m['at'] as int,
          ),
      };

  Departure? branch(int? id) => branches.where((b) => b.id == id).firstOrNull;
  Departure? forMember(int id) =>
      branches.where((b) => b.members.contains(id)).firstOrNull;
  String letter(Departure b) {
    final index = branches.indexWhere((candidate) => candidate.id == b.id);
    return '${index >= 26 ? 'A' : ''}${String.fromCharCode(65 + index % 26)}';
  }

  String title(Departure b) => '${letter(b)} · ${b.name}';

  bool canJoin(Departure b, RideGroup group) {
    final current = forMember(group.self);
    return b.open &&
        current != b &&
        group.me.pilot == null &&
        (!b.cycling || group.passenger(group.self) == null) &&
        (current == null ||
            current.loop &&
                b.loop &&
                current.cycling == b.cycling &&
                group.passenger(group.self) == null &&
                current.lead != group.self &&
                current.sweep != group.self);
  }

  /// A pending local response never changes a count received from the club.
  /// Someone away with a helper stays on the roster until explicitly checked back in.
  String? status(Departure b, int member) {
    if (requests.any(
      (r) => r.branch == b.id && r.detached && r.members.contains(member),
    )) {
      return 'detached';
    }
    return marks[(b.id, member)]?.state;
  }

  BranchCount count(Departure b, RideGroup group) {
    final expected = b.members.where((id) => status(b, id) != 'left');
    final present = expected.where((id) => status(b, id) == 'here');
    int vehicles(Iterable<int> people) =>
        people.where((id) => group.byId(id)?.pilot == null).length;
    return (
      here: present.length,
      people: expected.length,
      presentVehicles: vehicles(present),
      vehicles: vehicles(expected),
      missing: expected.where((id) => status(b, id) == null).length,
    );
  }
}

class GroupDay {
  final Coordination coordination;
  final OutingBoard? board;
  const GroupDay(this.coordination, this.board);
}

typedef DayRequest = Future<GroupDay> Function([BoardData? change]);

enum DayTab {
  next('Mon groupe'),
  departures('Départs'),
  requests('Équipages'),
  meeting('Rendez-vous');

  const DayTab(this.label);
  final String label;
}

typedef DaySubmit = Future<void> Function(String title, BoardData change);
