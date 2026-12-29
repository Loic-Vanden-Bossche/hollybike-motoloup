import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/offline/library.dart';
import 'package:material_ui/material_ui.dart';

import '../types/event_details.dart';
import '../widgets/expenses/repayments.dart';
import 'travel_documents.dart';

Future<void> openVoyagePayments(
  BuildContext context,
  EventDetails details,
  String? date,
) => openRepayments(context, details.event.id, day: date);

Future<void> openVoyageDocuments(
  BuildContext context,
  EventDetails details,
  String? date,
) async {
  final lib = context.read<OfflineLibrary?>();
  if (lib == null || !lib.ready || lib.closed) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Le stockage hors connexion n’est pas encore prêt.'),
      ),
    );
    return;
  }
  await showTravelFolder(context, lib, details.event.id, date);
}
