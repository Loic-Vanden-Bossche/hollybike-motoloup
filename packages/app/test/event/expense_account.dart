import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';

import 'poll_fixture.dart';

class ExpenseAccount extends Fake implements AuthBloc {
  final changes = StreamController<AuthState>.broadcast();
  @override
  AuthState state = AuthConnected(authSession: PollAccount().user!);
  @override
  Stream<AuthState> get stream => changes.stream;
  void signOut() => changes.add(state = const AuthDisconnected());
}
