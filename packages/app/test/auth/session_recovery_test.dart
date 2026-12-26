import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/widgets/session_recovery.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

class _Auth extends Fake implements AuthBloc {
  final requests = <AuthRestore>[];

  @override
  Stream<AuthState> get stream => const Stream.empty();

  @override
  void add(AuthEvent event) => requests.add(event as AuthRestore);
}

void main() {
  testWidgets('a locked phone only offers a non-destructive retry', (
    tester,
  ) async {
    final auth = _Auth();
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          theme: HollyTheme.dark,
          home: const Scaffold(body: SessionRecovery(canReconnect: false)),
        ),
      ),
    );
    expect(find.text('Se reconnecter'), findsNothing);
    await tester.tap(find.text('Réessayer'));
    expect(auth.requests.single.reconnect, isFalse);
  });

  testWidgets('reconnect requires explicit confirmation', (tester) async {
    final auth = _Auth();
    await tester.binding.setSurfaceSize(const Size(340, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(
          theme: HollyTheme.light,
          home: const Scaffold(body: SessionRecovery(canReconnect: true)),
        ),
      ),
    );
    await tester.tap(find.text('Se reconnecter'));
    await tester.pumpAndSettle();
    expect(find.textContaining('balades et photos'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(auth.requests, isEmpty);
    await tester.tap(find.text('Se reconnecter'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Se reconnecter'),
      ),
    );
    await tester.pumpAndSettle();
    expect(auth.requests.single.reconnect, isTrue);
  });
}
