/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';

import 'package:hollybike/auth/services/auth_api.dart';
import 'package:hollybike/auth/services/auth_persistence.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/types/invitation_preview.dart';
import 'package:hollybike/auth/types/login_dto.dart';
import 'package:hollybike/auth/types/signup_dto.dart';

class AuthRepository {
  final AuthApi _authApi;
  final AuthPersistence _authPersistence;

  AuthRepository({required this._authApi, required this._authPersistence});

  Stream<AuthSession> get expired =>
      _authPersistence.currentSessionExpiredStream;

  Future<AuthSession?> restore({bool reconnect = false}) =>
      _authPersistence.restore(reconnect: reconnect);

  Future<AuthSession> select(AuthSession session) =>
      _authPersistence.select(session);

  Future<void> signIn(AuthSession session) => _authPersistence.signIn(session);

  Future<AuthSession?> get currentSession => _authPersistence.currentSession;

  Future<AuthSession> login(String host, LoginDto dto) {
    return _authApi.login(host, dto);
  }

  Future<InvitationPreview?> previewInvitation(Map<dynamic, dynamic> link) =>
      InvitationPreview.load(link);

  Future<AuthSession> signup(String host, SignupDto dto) {
    return _authApi.signup(host, dto);
  }

  Future<AuthSession?> removeSession(
    AuthSession session, {
    SessionKey? successor,
    bool quitAll = false,
  }) => _authPersistence.removeSession(
    session,
    successor: successor,
    quitAll: quitAll,
  );
}
