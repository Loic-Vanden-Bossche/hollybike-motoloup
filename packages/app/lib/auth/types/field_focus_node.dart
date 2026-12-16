/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

class FieldFocusNode {
  final FocusNode focusNode;
  final FocusNode? controlFocusNode;

  FieldFocusNode({bool? hasControlNode})
    : focusNode = FocusNode(),
      controlFocusNode = hasControlNode == true ? FocusNode() : null;
}
