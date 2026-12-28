/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/auth/services/auth_repository.dart';
import 'package:hollybike/auth/services/session_store.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/login_dto.dart';
import 'package:hollybike/auth/types/signup_dto.dart';

import '../../profile/services/profile_repository.dart';
import '../services/auth_session_repository.dart';

part 'auth_event.dart';

part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository authRepository;
  final AuthSessionRepository authSessionRepository;
  final ProfileRepository profileRepository;

  late final StreamSubscription<AuthSession> _expired;
  bool _restoring = false;

  AuthBloc({
    required this.authRepository,
    required this.authSessionRepository,
    required this.profileRepository,
  }) : super(const AuthInitial()) {
    on<AuthRestore>(_restore);
    on<AuthChangeCurrentSession>(_onCurrentSessionChange);
    on<AuthLogin>(_onLogin);
    on<AuthSignup>(_onSignup);
    on<AuthSessionExpired>(_onSessionExpired);
    on<_SessionRevoked>((event, emit) {
      if (state.authSession?.key == event.session.key) {
        emit(const AuthDisconnected());
      }
    });
    _expired = authRepository.expired.listen(
      (session) => add(_SessionRevoked(session)),
    );
    add(AuthRestore());
  }

  @override
  Future<void> close() async {
    await _expired.cancel();
    return super.close();
  }

  Future<void> _restore(AuthRestore event, Emitter<AuthState> emit) async {
    final previous = state;
    if (_restoring ||
        (previous is! AuthInitial && previous is! AuthStorageUnavailable)) {
      return;
    }
    if (event.reconnect &&
        !(previous is AuthStorageUnavailable && previous.canReconnect)) {
      return;
    }
    _restoring = true;
    emit(const AuthInitial());
    try {
      final session = await authRepository.restore(reconnect: event.reconnect);
      if (state is AuthInitial) {
        emit(
          session == null
              ? const AuthDisconnected()
              : AuthConnected(authSession: session),
        );
      }
    } on UnreadableSession {
      if (state is AuthInitial) {
        emit(const AuthStorageUnavailable(canReconnect: true));
      }
    } catch (_) {
      if (state is AuthInitial) emit(const AuthStorageUnavailable());
    } finally {
      _restoring = false;
    }
  }

  @override
  void onChange(Change<AuthState> change) {
    super.onChange(change);

    if (change.nextState is! AuthConnected &&
        change.nextState is! AuthDisconnected) {
      return;
    }

    authSessionRepository.authSessionState = change.nextState.authSession;
  }

  Future<void> _onCurrentSessionChange(
    AuthChangeCurrentSession event,
    Emitter<AuthState> emit,
  ) async {
    try {
      final selected = await authRepository.select(event.newCurrentSession);
      emit(AuthConnected(authSession: selected));
    } catch (_) {
      emit(
        AuthFailure(
          message: 'Ce compte est indisponible.',
          authSession: state.authSession,
        ),
      );
    }
  }

  String _message(DioException exception, String fallback) {
    final body = exception.response?.data;
    return body is String &&
            body.isNotEmpty &&
            body.length < 200 &&
            !body.trimLeft().startsWith('<')
        ? body
        : fallback;
  }

  void _onLogin(AuthLogin event, Emitter<AuthState> emit) async {
    const defaultError =
        "Oups! Il semble y avoir une erreur. Veuillez vérifier l'adresse du serveur et réessayer.";

    try {
      final session = await authRepository.login(event.host, event.loginDto);

      await authRepository.signIn(session);
      emit(AuthConnected(authSession: session));
    } on DioException catch (exception) {
      emit(
        AuthFailure(
          message: _message(exception, defaultError),
          authSession: state.authSession,
        ),
      );
    } catch (_) {
      emit(AuthFailure(message: defaultError, authSession: state.authSession));
    }
  }

  void _onSignup(AuthSignup event, Emitter<AuthState> emit) async {
    final AuthSession session;
    try {
      session = await authRepository.signup(event.host, event.signupDto);
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      emit(
        SignupFailure(
          message: switch (code) {
            null => 'Connexion interrompue. Vérifiez le réseau et réessayez. Si votre compte a déjà été créé, connectez-vous.',
            401 || 403 || 404 || 410 => 'Cette invitation est invalide ou a expiré. Demandez un nouveau lien au club.',
            409 => 'Un compte existe déjà pour cette adresse. Connectez-vous.',
            400 => _message(error, 'Vérifiez les informations saisies.'),
            _ => 'Le serveur du club est indisponible. Réessayez plus tard.',
          },
          suggestLogin: code == 409 || code == null,
          authSession: state.authSession,
        ),
      );
      return;
    } catch (_) {
      emit(
        SignupFailure(
          message: 'Inscription non confirmée. Réessayez ou connectez-vous si le compte existe déjà.',
          suggestLogin: true,
          authSession: state.authSession,
        ),
      );
      return;
    }

    try {
      await authRepository.signIn(session);
      emit(AuthConnected(authSession: session));
    } catch (_) {
      emit(
        SignupFailure(
          message: 'Votre compte est créé. Impossible d’ouvrir la session sur cet appareil. Connectez-vous pour continuer.',
          suggestLogin: true,
          authSession: state.authSession,
        ),
      );
    }
  }

  void _onSessionExpired(
    AuthSessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    final AuthSession? currentSession;
    try {
      currentSession = await authRepository.removeSession(
        event.expiredSession,
        successor: event.successor,
        quitAll: event.quitAll,
      );
    } catch (_) {
      emit(
        AuthFailure(
          message: 'Déconnexion impossible. Réessayez.',
          authSession: state.authSession,
        ),
      );
      return;
    }

    if (currentSession == null) {
      emit(const AuthDisconnected());
      return;
    }

    emit(AuthConnected(authSession: currentSession));
  }
}
