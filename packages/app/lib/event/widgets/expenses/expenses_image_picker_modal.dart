/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_bloc.dart';
import 'package:hollybike/event/bloc/event_expenses_bloc/event_expenses_event.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:material_ui/material_ui.dart';

class ExpensesImagePickerModal extends StatelessWidget {
  final int expenseId;
  final bool isEditingExpense;

  const ExpensesImagePickerModal({
    super.key,
    required this.expenseId,
    required this.isEditingExpense,
  });

  @override
  Widget build(BuildContext context) => ImagePickerModal(
    purpose: PhotoPurpose.receipt,
    onSubmit: (images) async {
      final bloc = context.read<EventExpensesBloc>();
      final upload = UploadExpenseProof(
        image: images.single,
        expenseId: expenseId,
        successMessage: isEditingExpense
            ? 'Justificatif modifié.'
            : 'Justificatif ajouté.',
      );
      bloc.add(upload);
      await upload.waitForUpload(bloc.stream);
    },
  );
}
