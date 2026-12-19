/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:developer';

import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/positions/bloc/user_positions/user_positions_state.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_receive_position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_stop_receive_position.dart';
import 'package:hollybike/shared/websocket/recieve/websocket_subscribed.dart';
import 'package:hollybike/shared/websocket/websocket_client.dart';
import 'package:hollybike/shared/websocket/websocket_message.dart';
import 'package:http/http.dart';

import '../../../auth/types/auth_session.dart';
import '../../../profile/services/profile_repository.dart';
import '../../../user/types/minimal_user.dart';

part 'events/user_load_event.dart';
part 'events/user_picture_load_event.dart';
part 'events/user_positions_event.dart';

class UserPositionsBloc extends Bloc<UserPositionsEvent, UserPositionsState> {
  final AuthPersistence authPersistence;
  final ProfileRepository profileRepository;

  final bool canSeeUserPositions;
  WebsocketClient? _socket;

  @override
  Future<void> close() {
    _socket?.close();
    return super.close();
  }

  UserPositionsBloc({
    required this.authPersistence,
    required this.profileRepository,
    required this.canSeeUserPositions,
    AuthSession? currentSession,
  }) : super(UserPositionsInitial()) {
    on<SubscribeToUserPositions>(_onSubscribeToUserPositions);
    on<UserLoadEvent>(_onUserLoadEvent);
    on<UserLoadSuccessEvent>(_onUserSuccessLoadEvent);
    on<UserPictureLoadEvent>(_onUserPictureLoadEvent);
  }

  UserLoadEvent? getPositionUser(WebsocketReceivePosition position) {
    try {
      return state.usersLoadEvent.firstWhere(
        (user) => user.id == position.userId,
      );
    } catch (_) {
      return null;
    }
  }

  UserPictureLoadEvent? getUserPicture(UserLoadSuccessEvent user) {
    final profilePicture = user.user.profilePicture;
    if (profilePicture == null) return null;

    try {
      return state.usersPicturesLoadEvent.firstWhere(
        (picture) => picture.picturePath == profilePicture,
      );
    } catch (_) {
      return null;
    }
  }

  void _onSubscribeToUserPositions(
    SubscribeToUserPositions event,
    Emitter<UserPositionsState> emit,
  ) async {
    if (!canSeeUserPositions) return;

    emit(UserPositionsLoading(state));

    final currentSession = await authPersistence.currentSession;

    if (currentSession == null) {
      emit(UserPositionsError(state, 'Error: No session'));
      return;
    }

    final Stream<WebsocketMessage> stream;
    try {
      stream = await _listenAndSubscribe(currentSession, event.eventId);
    } catch (_) {
      if (!emit.isDone) {
        emit(
          UserPositionsError(state, 'Positions temporairement indisponibles'),
        );
      }
      return;
    }

    if (emit.isDone) return;
    await emit.forEach(
      stream,
      onData: (message) {
        switch (message.data.type) {
          case 'subscribed':
            final subscribed = message.data as WebsocketSubscribed;

            if (subscribed.subscribed) {
              return UserPositionsInitialized(state);
            }

            return UserPositionsError(state, 'Error: Not subscribed');
          case 'receive-user-position':
            final newPositions = _replaceUserPosition(
              state.userPositions,
              message.data as WebsocketReceivePosition,
            );

            _updateUsersProfiles(newPositions);
            return UserPositionsUpdated(state, newPositions);
          case 'stop-receive-user-position':
            final event = message.data as WebsocketStopReceivePosition;

            final newPositions = state.userPositions
                .where((position) => position.userId != event.userId)
                .toList();

            return UserPositionsUpdated(state, newPositions);
          default:
            return UserPositionsError(state, 'Error: Unknown message type');
        }
      },
    );
  }

  Future<Stream<WebsocketMessage>> _listenAndSubscribe(
    AuthSession session,
    int eventId,
  ) async {
    final ws = await WebsocketClient(
      session: session,
      authPersistence: authPersistence,
    ).connect();

    if (isClosed) {
      ws.close();
      return const Stream.empty();
    }
    _socket = ws;
    ws.onDisconnect(() {
      log('Websocket Disconnected');
    });

    await ws.subscribe('event/$eventId');

    return ws.stream;
  }

  List<WebsocketReceivePosition> _replaceUserPosition(
    List<WebsocketReceivePosition> userPositions,
    WebsocketReceivePosition position,
  ) {
    final index = userPositions.indexWhere(
      (element) => element.userId == position.userId,
    );

    if (index == -1) {
      return [...userPositions, position];
    }

    final updatedPositions = List<WebsocketReceivePosition>.from(userPositions);
    updatedPositions[index] = position;

    return updatedPositions;
  }

  void _updateUsersProfiles(
    List<WebsocketReceivePosition> userPositions,
  ) async {
    final currentSession = await authPersistence.currentSession;
    if (currentSession == null) return;

    if (isClosed) return;
    final missingProfiles = userPositions.where(
      (userPosition) => !state.usersLoadEvent.any(
        (loadEvent) =>
            loadEvent.id == userPosition.userId &&
            loadEvent.observerSession == currentSession,
      ),
    );

    for (var position in missingProfiles) {
      final futureOrUser = profileRepository.getUserById(
        position.userId,
        currentSession,
        isForce: true,
      );

      if (futureOrUser is Future<MinimalUser>) {
        futureOrUser.then(
          (user) {
            if (isClosed) return;
            add(
              UserLoadSuccessEvent(
                observerSession: currentSession,
                id: position.userId,
                user: user,
              ),
            );
          },
          onError: (error) {
            if (isClosed) return;
            add(
              UserLoadErrorEvent(
                observerSession: currentSession,
                id: position.userId,
                error: error,
              ),
            );
          },
        );
        add(
          UserLoadingEvent(
            observerSession: currentSession,
            id: position.userId,
          ),
        );
      } else {
        add(
          UserLoadSuccessEvent(
            observerSession: currentSession,
            id: position.userId,
            user: futureOrUser,
          ),
        );
      }
    }
  }

  void _onUserLoadEvent(UserLoadEvent event, Emitter<UserPositionsState> emit) {
    emit(UserProfilesUpdated(state, event));
  }

  void _onUserSuccessLoadEvent(
    UserLoadSuccessEvent event,
    Emitter<UserPositionsState> emit,
  ) {
    final picturePath = event.user.profilePicture;
    if (picturePath == null ||
        state.usersPicturesLoadEvent.any(
          (picture) => picture.picturePath == picturePath,
        )) {
      return;
    }

    get(Uri.parse(picturePath)).then(
      (response) {
        if (isClosed) return;
        add(
          UserPictureLoadSuccessEvent(
            picturePath: picturePath,
            image: response.bodyBytes,
          ),
        );
      },
      onError: (error) {
        if (isClosed) return;
        add(UserPictureLoadErrorEvent(picturePath: picturePath, error: error));
      },
    );
    add(UserPictureLoadingEvent(picturePath: picturePath));
  }

  void _onUserPictureLoadEvent(
    UserPictureLoadEvent event,
    Emitter<UserPositionsState> emit,
  ) {
    emit(UserPicturesUpdated(state, event));
  }
}
