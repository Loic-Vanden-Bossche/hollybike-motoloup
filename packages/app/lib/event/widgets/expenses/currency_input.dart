/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/shared/widgets/text_field/common_text_field.dart';

class CurrencyInput extends StatelessWidget {
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String labelText;

  const CurrencyInput({
    super.key,
    required this.controller,
    this.validator,
    required this.labelText,
  });

  @override
  Widget build(BuildContext context) {
    return CommonTextField(
      controller: controller,
      title: labelText,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      textInputType: const TextInputType.numberWithOptions(decimal: true),
      validator: validator,
    );
  }
}
