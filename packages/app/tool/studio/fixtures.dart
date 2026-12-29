import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/event/services/event/event_api.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/event/types/participation/event_caller_participation.dart';
import 'package:hollybike/event/types/participation/event_role.dart';
import 'package:hollybike/shared/types/paginated_list.dart';

final account = AuthSession(
  token: '',
  refreshToken: '',
  deviceId: 'studio',
  email: 'rider@example.invalid',
  host: 'https://demo.invalid',
);

// Read-only double. An unexpected call fails instead of contacting a server.
abstract class ReadOnly {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}

class Club extends ReadOnly implements EventApi {
  final DateTime now;
  Club(this.now);
  late final events = [
    for (final (i, name) in [
      'La route du Galibier',
      'La Meije par La Grave',
      'Les alpages de Valloire',
    ].indexed)
      MinimalEvent.empty().copyWith(
        id: i + 1,
        name: name,
        participantsCount: [6, 8, 12][i],
        distance: [65100, 89200, 112400][i],
        owner: MinimalEvent.empty().owner.copyWith(id: 2, username: 'Camille'),
        image: 'http://127.0.0.1:8431/cover/$i?trip=galibier',
        registration: EventRegistration.joined,
        startDate: DateTime(
          now.year + (now.month >= 7 ? 1 : 0),
          7,
          17 + i * 7,
          9,
          30,
        ),
        endDate: DateTime(
          now.year + (now.month >= 7 ? 1 : 0),
          7,
          17 + i * 7,
          16,
        ),
      ),
  ];
  @override
  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    final rows = requestType == 'archived' ? <MinimalEvent>[] : events;
    return PaginatedList(
      page: page,
      perPage: eventsPerPage,
      totalPages: 1,
      totalItems: rows.length,
      items: rows,
    );
  }

  @override
  Future<EventDetails> getEventDetails(int eventId) async {
    final row = events.firstWhere((e) => e.id == eventId);
    final empty = EventDetails.empty();
    return empty.copyWith(
      event: empty.event.copyWith(
        id: row.id,
        name: row.name,
        owner: row.owner,
        image: row.image,
        startDate: row.startDate,
        endDate: row.endDate,
        distance: row.distance,
        participantsCount: row.participantsCount,
      ),
      callerParticipation: EventCallerParticipation(
        userId: 1,
        isImagesPublic: false,
        role: EventRole.member,
        joinedDateTime: now,
        journey: null,
        hasRecordedPositions: false,
      ),
    );
  }
}
