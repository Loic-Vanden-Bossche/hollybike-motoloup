import 'package:material_ui/material_ui.dart';

import '../type/journey_order.dart';

extension JourneySort on JourneyOrder {
  String get label => switch (this) {
    JourneyOrder.newest => 'Récents',
    JourneyOrder.oldest => 'Anciens',
    JourneyOrder.distance => 'Distance',
    JourneyOrder.duration => 'Durée',
    JourneyOrder.climb => 'Dénivelé',
  };
  String get description => switch (this) {
    JourneyOrder.newest => 'Plus récents',
    JourneyOrder.oldest => 'Plus anciens',
    JourneyOrder.distance => 'Distance décroissante',
    JourneyOrder.duration => 'Durée décroissante',
    JourneyOrder.climb => 'Dénivelé positif décroissant',
  };
  IconData get icon => switch (this) {
    JourneyOrder.newest => Icons.schedule_rounded,
    JourneyOrder.oldest => Icons.history_rounded,
    JourneyOrder.distance => Icons.route_rounded,
    JourneyOrder.duration => Icons.timer_outlined,
    JourneyOrder.climb => Icons.trending_up_rounded,
  };
}
