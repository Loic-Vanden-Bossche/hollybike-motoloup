/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/image/services/photo_upload_options.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/types/minimal_event.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/http/downloader.dart';
import 'package:hollybike/shared/types/paginated_list.dart';
import 'package:http_parser/http_parser.dart';

import '../../../user_journey/type/user_journey.dart';
import '../../types/event.dart';
import '../../types/expense_sharing.dart';
import '../../types/event_summary.dart';
import '../../types/event_details.dart';
import '../../types/event_journey_steps_state.dart';
import '../../types/participation/event_participation.dart';

class EventApi {
  final DioClient client;
  final Downloader downloader;

  EventApi({required this.client, required this.downloader});

  Future<String> _resolveApiPath(String path) async {
    if (client.dio.options.baseUrl.isNotEmpty) {
      return path;
    }

    final session = await client.authPersistence?.currentSession;
    if (session == null) {
      return path;
    }

    return '${session.host}/api$path';
  }

  Future<PaginatedList<MinimalEvent>> getEvents(
    String? requestType,
    int page,
    int eventsPerPage, {
    int? userId,
    int? sectionId,
    String? query,
  }) async {
    var sortDirection = 'asc';

    if (requestType == "archived") {
      sortDirection = 'desc';
    }

    final response = await client.dio.get(
      '/events${requestType == null ? "" : "/$requestType"}',
      queryParameters:
          {
              'page': page,
              'per_page': eventsPerPage,
              'sectionId': ?sectionId,
              'sort': 'start_date_time.$sortDirection',
              if (requestType == 'participating' && userId == null)
                'include_waitlist': 'true',
            }
            ..addAll(userId == null ? {} : {"participant_id": "eq:$userId"})
            ..addAll(query == null ? {} : {"query": query}),
    );

    // Lists are shared across screens. Do not publish a late response to
    // a new subscriber after an account switch.
    final owner = response.requestOptions.extra[AuthInterceptor.sessionKey];
    if (owner != null &&
        (await client.authPersistence?.currentSession)?.key != owner) {
      throw DioException(
        requestOptions: response.requestOptions,
        type: DioExceptionType.cancel,
      );
    }

    return PaginatedList.fromJson(response.data, (json) {
      final event = MinimalEvent.fromJson(json);
      // Older servers omit the new fields. Only the authenticated member's
      // own participation endpoint guarantees membership without them.
      return requestType == 'participating' &&
              userId == null &&
              !json.containsKey('caller_registration')
          ? event.copyWith(registration: EventRegistration.joined)
          : event;
    });
  }

  Future<EventDetails> getEventDetails(int eventId) async {
    final response = await client.dio.get(
      '/events/$eventId/details',
      options: Options(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    final details = EventDetails.fromJson(response.data);
    if (details.event.id != eventId) throw StateError('Sortie différente');
    return details;
  }

  Future<Event> createEvent(EventFormData event) async {
    final response = await client.dio.post('/events', data: event.toJson());

    return Event.fromJson(response.data);
  }

  Future<Event> editEvent(int eventId, EventFormData event) async {
    final response = await client.dio.put(
      '/events/$eventId',
      data: event.toJson(),
    );

    return Event.fromJson(response.data);
  }

  Future<EventSummary> getSummary(int eventId) async {
    final response = await client.dio.get<Map<String, dynamic>>(
      '/events/$eventId/summary',
    );
    return EventSummary.fromJson(response.data!);
  }

  Future<void> publishEvent(int eventId) async {
    await client.dio.patch('/events/$eventId/schedule');
  }

  Future<EventParticipation> joinEvent(
    int eventId, {
    int? pilot,
    int? offer,
  }) async {
    final response = await client.dio.post(
      '/events/$eventId/participations',
      queryParameters: {'pilot': ?pilot, 'offer': ?offer},
    );

    return EventParticipation.fromJson(response.data);
  }

  Future<void> deleteEvent(int eventId) async {
    await client.dio.delete('/events/$eventId');
  }

  Future<void> leaveEvent(int eventId) async {
    const limit = Duration(seconds: 12);
    await client.dio.delete(
      '/events/$eventId/participations',
      options: Options(
        connectTimeout: limit,
        sendTimeout: limit,
        receiveTimeout: limit,
      ),
    );
  }

  Future<void> cancelEvent(int eventId) async {
    await client.dio.patch('/events/$eventId/cancel');
  }

  Future<void> finishEvent(int eventId) async {
    await client.dio.patch('/events/$eventId/finish');
  }

  Future<EventJourneyStepsState> getJourneySteps(int eventId) async {
    final response = await client.dio.get(
      await _resolveApiPath('/events/$eventId/journey-steps'),
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<EventJourneyStepsState> addJourneyStepToEvent(
    int eventId,
    int journeyId, {
    String? name,
    int? position,
    String? activity,
  }) async {
    final response = await client.dio.post(
      await _resolveApiPath('/events/$eventId/journey-steps'),
      data: {
        'journey_id': journeyId,
        'name': name,
        'position': position,
        'activity': ?activity,
      },
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<EventJourneyStepsState> removeJourneyStepFromEvent(
    int eventId,
    int stepId,
  ) async {
    final response = await client.dio.delete(
      await _resolveApiPath('/events/$eventId/journey-steps/$stepId'),
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<EventJourneyStepsState> setPractice(
    int eventId,
    int stepId,
    String activity,
    Map<String, dynamic> difficulty,
  ) async {
    final response = await client.dio.patch(
      await _resolveApiPath('/events/$eventId/journey-steps/$stepId'),
      data: {'activity': activity, 'difficulty': difficulty},
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<EventJourneyStepsState> renameJourneyStepInEvent(
    int eventId,
    int stepId,
    String name,
  ) async {
    final response = await client.dio.patch(
      await _resolveApiPath('/events/$eventId/journey-steps/$stepId'),
      data: {'name': name},
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<EventJourneyStepsState> setCurrentJourneyStep(
    int eventId,
    int stepId,
  ) async {
    final response = await client.dio.patch(
      await _resolveApiPath('/events/$eventId/journey-steps/$stepId/current'),
    );
    return EventJourneyStepsState.fromJson(response.data);
  }

  Future<UserJourney> terminateUserJourney(int eventId, {int? stepId}) async {
    final path = stepId == null
        ? '/events/$eventId/participations/me/journey/terminate'
        : '/events/$eventId/journey-steps/$stepId/participations/me/journey/terminate';
    final response = await client.dio.post(await _resolveApiPath(path));

    return UserJourney.fromJson(response.data);
  }

  Future<void> resetUserJourney(int eventId, {int? stepId}) async {
    final path = stepId == null
        ? '/events/$eventId/participations/me/journey/reset'
        : '/events/$eventId/journey-steps/$stepId/participations/me/journey/reset';
    await client.dio.patch(await _resolveApiPath(path));
  }

  Future<void> deleteExpense(int expenseId) async {
    await client.dio.delete('/expenses/$expenseId');
  }

  Future<ExpenseStatement> expenseStatement(
    int eventId, {
    required SessionKey session,
  }) async {
    final response = await client.dio.get(
      '/events/$eventId/expenses/balance',
      options: Options(
        extra: {AuthInterceptor.sessionKey: session},
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    return ExpenseStatement.fromJson(response.data);
  }

  Future<EventExpense> saveExpense(
    int eventId,
    ExpenseDraft draft, {
    int? id,
  }) async {
    final data = {
      'name': draft.name,
      'amount': draft.amount,
      'description': draft.description,
      'split': draft.split.toJson(),
      if (id == null) ...{
        'event': eventId,
        'date': DateTime.now().toUtc().toIso8601String(),
      },
    };
    final response = id == null
        ? await client.dio.post('/expenses', data: data)
        : await client.dio.patch('/expenses/$id', data: data);
    return EventExpense.fromJson(response.data);
  }

  Future<EventExpense> uploadExpenseProof(int expenseId, File image) async {
    final compressedImage = await uploadJpeg(image);

    final formData = FormData.fromMap({
      'proof': MultipartFile.fromBytes(
        compressedImage,
        filename: image.path.split('/').last,
        contentType: MediaType.parse('image/jpeg'),
      ),
    });

    final response = await client.dio.put(
      '/expenses/$expenseId/proof',
      data: formData,
      options: photoUploadOptions(),
    );

    return EventExpense.fromJson(response.data);
  }

  Future<void> downloadExpensesReport(String fileName, int eventId) async {
    await downloader.downloadFile(
      "/events/$eventId/expenses/report",
      fileName,
      authenticate: true,
    );
  }

  Future<Event> uploadEventImage(int eventId, File imageFile) async {
    final compressedImage = await uploadJpeg(imageFile);

    final formData = FormData.fromMap({
      'image': MultipartFile.fromBytes(
        compressedImage,
        filename: imageFile.path.split('/').last,
        contentType: MediaType.parse('image/jpeg'),
      ),
    });

    final response = await client.dio.patch(
      '/events/$eventId/image',
      data: formData,
      options: photoUploadOptions(),
    );

    return Event.fromJson(response.data);
  }
}
