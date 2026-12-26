import 'dart:async';

/// The shared event blocs also emit results for other actions. The picker
/// waits for its own upload, even if another operation finishes first.
mixin PhotoUpload {
  final _result = Completer<bool>();

  void completeUpload(bool success) {
    if (!_result.isCompleted) _result.complete(success);
  }

  Future<void> waitForUpload(Stream<Object?> states) async {
    final subscription = states.listen(
      null,
      onDone: () => completeUpload(false),
    );
    try {
      if (!await _result.future) throw StateError('Échec de l’envoi.');
    } finally {
      // Cancellation detaches this listener immediately. The Bloc owns its
      // broadcast stream, so its cleanup must not delay the picker result.
      unawaited(subscription.cancel());
    }
  }
}
