/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hollybike/event/bloc/photo_upload.dart';

@immutable
abstract class EventExpensesEvent {}

class DeleteExpense extends EventExpensesEvent {
  final int expenseId;

  DeleteExpense({required this.expenseId});
}

class EditBudget extends EventExpensesEvent {
  final String successMessage;
  final int? budget;

  EditBudget({required this.successMessage, required this.budget});
}

class DownloadReport extends EventExpensesEvent {}

class UploadExpenseProof extends EventExpensesEvent with PhotoUpload {
  final String successMessage;
  final int expenseId;
  final File image;

  UploadExpenseProof({
    required this.successMessage,
    required this.expenseId,
    required this.image,
  });
}
