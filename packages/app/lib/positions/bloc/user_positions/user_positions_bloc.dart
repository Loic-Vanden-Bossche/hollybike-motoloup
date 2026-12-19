/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:hollybike/event/group/crew_watch.dart';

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
  final CrewWatch? crew;
  Timer? _retry;
  SessionKey? _owner;
  bool _closed = false;
  int _delay = 3;

  void _retryLater(SubscribeToUserPositions event) {
    if (_closed || crew == null) return;
    crew?.connection(false);
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _delay), () {
      if (!_closed) add(event);
    });
    _delay = (_delay * 2).clamp(3, 60);
  }

  @override
  Future<void> close() {
    _closed = true;
    _retry?.cancel();
    crew?.dispose();
    _socket?.close();
    return super.close();
  }

  UserPositionsBloc({
    required this.authPersistence,
    required this.profileRepository,
    required this.canSeeUserPositions,
    this.crew,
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

    if (_closed || emit.isDone) return;
    if (currentSession == null ||
        _owner != null && _owner != currentSession.key) {
      crew?.invalidate();
      emit(UserPositionsError(state, 'Error: No session'));
      return;
    }

    _owner = currentSession.key;
    final Stream<WebsocketMessage> stream;
    try {
      stream = await _listenAndSubscribe(currentSession, event.eventId);
    } catch (_) {
      if (!emit.isDone) {
        _retryLater(event);
        emit(
          UserPositionsError(state, 'Positions temporairement indisponibles'),
        );
      }
      return;
    }

    if (emit.isDone) return;
    var denied = false;
    await emit.forEach(
      stream,
      onError: (Object _, StackTrace _) {
        crew?.connection(false);
        _socket?.close();
        return UserPositionsError(
          state.copyWith(userPositions: const []),
          'Positions temporairement indisponibles',
        );
      },
      onData: (message) {
        switch (message.data.type) {
          case 'subscribed':
            final subscribed = message.data as WebsocketSubscribed;

            if (subscribed.subscribed) {
              _delay = 3;
              crew?.connection(true);
              return UserPositionsInitialized(state);
            }

            denied = true;
            crew?.connection(false);
            _socket?.close();
            return UserPositionsError(
              state.copyWith(userPositions: const []),
              'Error: Not subscribed',
            );
          case 'receive-user-position':
            if (denied) return state;
            final incoming = message.data as WebsocketReceivePosition;
            crew?.receive(incoming);
            final newPositions = _replaceUserPosition(
              state.userPositions,
              incoming,
            );

            _updateUsersProfiles(newPositions);
            return UserPositionsUpdated(state, newPositions);
          case 'stop-receive-user-position':
            final event = message.data as WebsocketStopReceivePosition;
            crew?.withdraw(event.userId);

            final newPositions = state.userPositions
                .where((position) => position.userId != event.userId)
                .toList();

            return UserPositionsUpdated(state, newPositions);
          default:
            return UserPositionsError(state, 'Error: Unknown message type');
        }
      },
    );
    if (!emit.isDone && !_closed && !denied) {
      _retryLater(event);
      emit(
        UserPositionsError(
          state.copyWith(userPositions: const []),
          'Positions temporairement indisponibles',
        ),
      );
    }
  }

  Future<Stream<WebsocketMessage>> _listenAndSubscribe(
    AuthSession session,
    int eventId,
  ) async {
    final ws = await WebsocketClient(
      session: session,
      authPersistence: authPersistence,
    ).connect();

    if (isClosed || _closed) {
      ws.close();
      return const Stream.empty();
    }
    _socket = ws;
    ws.pingInterval(15);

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

    if (!position.time.isAfter(userPositions[index].time)) return userPositions;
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
