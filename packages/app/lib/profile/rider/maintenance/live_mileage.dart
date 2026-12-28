import 'package:flutter/widgets.dart';
import 'package:hollybike/offline/library.dart';

import '../rider_service.dart';
import 'maintenance.dart';

/// Listen only to private journal changes, never reload the server book for a
/// GPS tick. Edits and any reading being typed stay independent of this view.
mixin LiveMileage<T extends StatefulWidget> on State<T> {
  RiderService? _rider;
  OfflineLibrary? _library;
  (int?, bool, bool)? _snapshot;

  (int?, bool, bool) get _status {
    final sync = _rider?.verifiedLibrary?.privateSync;
    return (sync?.generation, sync?.running == true, sync?.error != null);
  }

  void watchMileage(MaintenanceSource source) {
    _library?.removeListener(_changed);
    _rider = source is RiderService ? source : null;
    _library = _rider?.library;
    _snapshot = _status;
    _library?.addListener(_changed);
  }

  void _changed() {
    final next = _status;
    if (next != _snapshot && mounted) setState(() => _snapshot = next);
  }

  String? get estimateNotice {
    final (_, loading, error) = _status;
    return loading
        ? 'Kilométrage provisoire · synchronisation des balades privées en cours.'
        : error
        ? 'Kilométrage à vérifier · certaines balades privées peuvent manquer.'
        : null;
  }

  MaintenanceBook? updatedMileage(MaintenanceBook? book) =>
      book == null ? null : _rider?.withMileage(book) ?? book;

  @override
  void dispose() {
    _library?.removeListener(_changed);
    super.dispose();
  }
}
