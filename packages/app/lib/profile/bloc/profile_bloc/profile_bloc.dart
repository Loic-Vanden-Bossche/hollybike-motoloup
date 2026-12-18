/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:bloc/bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/auth/services/auth_session_repository.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/types/profile.dart';
import 'package:hollybike/profile/types/profile_identifier.dart';
import 'package:hollybike/user/types/minimal_user.dart';

import '../../services/profile_repository.dart';

part './events/profile_event.dart';
part './events/profile_load_event.dart';
part './events/user_load_event.dart';
part 'profile_state.dart';

class ExpiredProfileException implements Exception {}

class ExpiredUserException implements Exception {}

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  final ProfileRepository profileRepository;
  final AuthSessionRepository authSessionRepository;

  ProfileLoadEvent? get currentProfile {
    final session = state.currentSession;
    return session == null ? null : getProfile(session);
  }

  ProfileLoadEvent? getProfile(AuthSession session) {
    try {
      final profile = state.profilesLoad.firstWhere(
        (loadEvent) => loadEvent.session.key == session.key,
      );

      if (profile is ProfileLoadSuccessEvent) {
        if (profile.expiredAt.isBefore(DateTime.now())) {
          throw ExpiredProfileException();
        }
      }

      return state.profilesLoad.firstWhere(
        (loadEvent) => loadEvent.session.key == session.key,
      );
    } catch (e) {
      final futureOrProfile = profileRepository.getProfile(
        session,
        isForce: e is ExpiredProfileException,
      );

      if (futureOrProfile is Future<Profile>) {
        futureOrProfile.then(
          (profile) {
            if (isClosed) return;
            add(ProfileLoadSuccessEvent(session: session, profile: profile));
          },
          onError: (error) {
            if (isClosed) return;
            add(ProfileLoadErrorEvent(session: session, error: error));
          },
        );
        add(ProfileLoadingEvent(session: session));
      } else {
        add(
          ProfileLoadSuccessEvent(session: session, profile: futureOrProfile),
        );
      }
      return null;
    }
  }

  UserLoadEvent? getUserById(int id) {
    final currentSession = state.currentSession;
    if (currentSession == null) return null;

    try {
      final profile = state.usersLoad.firstWhere(
        (loadEvent) =>
            loadEvent.id == id &&
            loadEvent.observerSession.key == currentSession.key,
      );

      if (profile is UserLoadSuccessEvent) {
        if (profile.expiredAt.isBefore(DateTime.now())) {
          throw ExpiredUserException();
        }
      }

      return profile;
    } catch (e) {
      final futureOrUser = profileRepository.getUserById(
        id,
        currentSession,
        isForce: e is ExpiredUserException,
      );

      if (futureOrUser is Future<MinimalUser>) {
        futureOrUser.then(
          (user) {
            if (isClosed) return;
            add(
              UserLoadSuccessEvent(
                observerSession: currentSession,
                id: id,
                user: user,
              ),
            );
          },
          onError: (error) {
            if (isClosed) return;
            add(
              UserLoadErrorEvent(
                observerSession: currentSession,
                id: id,
                error: error,
              ),
            );
          },
        );
        add(UserLoadingEvent(observerSession: currentSession, id: id));
      } else {
        add(
          UserLoadSuccessEvent(
            observerSession: currentSession,
            id: id,
            user: futureOrUser,
          ),
        );
      }
      return null;
    }
  }

  ProfileBloc({
    required this.profileRepository,
    required this.authSessionRepository,
  }) : super(InitialProfileState()) {
    on<SubscribeToCurrentSessionChange>(_onSubscribeToCurrentSessionChange);
    on<SubscribeToInvalidatedProfiles>(_onSubscribeToInvalidatedProfiles);
    on<RetryProfileLoads>((event, emit) {
      final key = state.currentSession?.key;
      emit(
        ProfileState(
          currentSession: state.currentSession,
          profilesLoad: state.profilesLoad
              .where(
                (item) =>
                    item is! ProfileLoadErrorEvent || item.session.key != key,
              )
              .toList(),
          usersLoad: state.usersLoad
              .where(
                (item) =>
                    item is! UserLoadErrorEvent ||
                    item.observerSession.key != key,
              )
              .toList(),
        ),
      );
    });
    on<ProfileLoadEvent>(_onProfileLoadEvent);
    on<UserLoadEvent>(_onUserLoadEvent);
  }

  void _onSubscribeToInvalidatedProfiles(
    SubscribeToInvalidatedProfiles event,
    Emitter<ProfileState> emit,
  ) async {
    await emit.forEach<ProfileIdentifier>(
      profileRepository.profileInvalidationStream,
      onData: (invalidProfile) {
        return InvalidateProfileState(
          oldState: state,
          profileIdentifier: invalidProfile,
        );
      },
    );
  }

  void _onSubscribeToCurrentSessionChange(
    SubscribeToCurrentSessionChange event,
    Emitter<ProfileState> emit,
  ) async {
    await emit.forEach<AuthSession?>(
      authSessionRepository.authSessionStream,
      onData: (session) {
        return ChangedSessionProfileState(
          oldState: state,
          currentSession: session,
        );
      },
    );
  }

  void _onProfileLoadEvent(ProfileLoadEvent event, Emitter<ProfileState> emit) {
    emit(UpdateLoadEventProfileState(oldState: state, profileLoadEvent: event));
  }

  void _onUserLoadEvent(UserLoadEvent event, Emitter<ProfileState> emit) {
    emit(UpdateLoadEventProfileState(oldState: state, userLoadEvent: event));
  }
}
