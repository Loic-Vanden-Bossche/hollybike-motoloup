import 'package:material_ui/material_ui.dart' show Icons, IconData;

import 'guide_route.dart';

IconData guideIcon(Direction direction) => switch (direction) {
  Direction.straight => Icons.straight_rounded,
  Direction.left => Icons.turn_left_rounded,
  Direction.right => Icons.turn_right_rounded,
  Direction.bearLeft => Icons.turn_slight_left_rounded,
  Direction.bearRight => Icons.turn_slight_right_rounded,
  Direction.sharpLeft => Icons.turn_sharp_left_rounded,
  Direction.sharpRight => Icons.turn_sharp_right_rounded,
  Direction.turnBack => Icons.u_turn_left_rounded,
  Direction.circle => Icons.roundabout_right_rounded,
  Direction.finish => Icons.flag_rounded,
  Direction.merge => Icons.merge_rounded,
};
