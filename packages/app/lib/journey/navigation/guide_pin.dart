import 'package:material_ui/material_ui.dart';

import 'guide_route.dart';

/// Short labels only. The WebView never needs a profile or account identifier.
class GuidePin {
  final Location point;
  final String label, kind;

  // Only road and weather badges carry a description. Rider labels remain
  // limited to initials, including when a name uses multi-codepoint letters.
  String get mapLabel => label.characters
      .take(kind == 'traffic' || kind == 'weather' ? 26 : 2)
      .toString();

  const GuidePin({
    required this.point,
    required this.label,
    required this.kind,
  });
}
