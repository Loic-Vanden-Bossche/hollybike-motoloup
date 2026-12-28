/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
part of 'auth_bloc.dart';

@immutable
abstract class AuthEvent {}

final class AuthRestore extends AuthEvent {
  final bool reconnect;

  AuthRestore() : reconnect = false;
  AuthRestore.reconnect() : reconnect = true;
}

final class _SessionRevoked extends AuthEvent {
  final AuthSession session;
  _SessionRevoked(this.session);
}

final class AuthSessionExpired extends AuthEvent {
  final AuthSession expiredSession;

  final SessionKey? successor;
  final bool quitAll;

  AuthSessionExpired({
    required this.expiredSession,
    this.successor,
    this.quitAll = false,
  });
}

final class AuthChangeCurrentSession extends AuthEvent {
  final AuthSession newCurrentSession;

  AuthChangeCurrentSession({required this.newCurrentSession});
}

final class AuthLogin extends AuthEvent {
  final String host;
  final LoginDto loginDto;

  AuthLogin({required this.host, required this.loginDto});
}

final class AuthSignup extends AuthEvent {
  final String host;
  final SignupDto signupDto;

  AuthSignup({required this.host, required this.signupDto});
}
