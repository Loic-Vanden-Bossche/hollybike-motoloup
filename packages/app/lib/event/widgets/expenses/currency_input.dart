/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/shared/widgets/text_field/common_text_field.dart';
import 'package:intl/intl.dart';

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
      textInputType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        CurrencyInputFormatter(),
      ],
      validator: validator,
    );
  }
}

class CurrencyInputFormatter extends TextInputFormatter {
  static int? cents(String? text) {
    final value = int.tryParse((text ?? '').replaceAll(RegExp(r'[^0-9]'), ''));
    return value == null || value > 2147483647 ? null : value;
  }

  static String defaultFormat(String text) {
    return _format(text);
  }

  static String _format(String text) {
    String numericText = text.replaceAll(RegExp(r'[^0-9]'), '');

    if (numericText.isEmpty) return '';
    double value = double.parse(numericText);

    final formatter = NumberFormat.simpleCurrency(locale: "fr_FR");
    String newText = formatter.format(value / 100);
    return newText;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return TextEditingValue.empty;
    if (cents(newValue.text) == null) return oldValue;
    final newText = _format(newValue.text);

    return newValue.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length - 2),
    );
  }
}
