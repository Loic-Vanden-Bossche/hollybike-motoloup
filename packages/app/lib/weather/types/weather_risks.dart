/// The point forecast, route check and live guidance use the same thresholds.
List<String> weatherRisks({
  int? code,
  double? temp,
  double? gust,
  double? rain,
}) => [
  if (const {56, 57, 66, 67}.contains(code))
    'Pluie verglaçante'
  else if (temp != null && temp <= 2 || code == 48)
    'Risque de gel',
  if (gust != null && gust >= 60) 'Fortes rafales',
  if (const {95, 96, 99}.contains(code))
    'Orage'
  else if (const {71, 73, 75, 77, 85, 86}.contains(code))
    'Neige'
  else if (const {65, 82}.contains(code) || rain != null && rain >= 5)
    'Forte pluie'
  else if (code == 45 || code == 48)
    'Brouillard',
];
