import 'guide_route.dart';

/// Short labels only. The WebView never needs a profile or account identifier.
class GuidePin {
  final Location point;
  final String label, kind;

  const GuidePin({
    required this.point,
    required this.label,
    required this.kind,
  });
}
