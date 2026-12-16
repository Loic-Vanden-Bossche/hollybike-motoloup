/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

List<Widget> renderNullableWidgetToList(Widget? widget) =>
    widget == null ? <Widget>[] : [widget];
