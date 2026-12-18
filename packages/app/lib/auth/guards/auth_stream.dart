import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';

class AuthStream extends ChangeNotifier {
  late final StreamSubscription<AuthState> _subscription;

  AuthStream(AuthBloc auth) {
    var connected = auth.state.authSession != null;
    _subscription = auth.stream.listen((state) {
      if (state is AuthDisconnected && connected) notifyListeners();
      connected = state.authSession != null;
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
