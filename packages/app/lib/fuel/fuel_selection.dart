/// The pump and the driving geometry come from the station catalogue and
/// routing response. Only the two offsets and display name come from the UI.
class FuelSelection {
  final String name;
  final List point;
  final double entry, exit;
  final Map<String, dynamic> route;

  const FuelSelection({
    required this.name,
    required this.point,
    required this.entry,
    required this.exit,
    required this.route,
  });

  String get returnLabel =>
      'km ${(exit / 1000).toStringAsFixed(1).replaceFirst('.', ',')}';
}
