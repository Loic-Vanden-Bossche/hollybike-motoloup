enum JourneyOrder {
  newest('created_at.desc'),
  oldest('created_at.asc'),
  distance('total_distance.desc'),
  duration('total_time.desc'),
  climb('total_elevation_gain.desc');

  final String sort;
  const JourneyOrder(this.sort);

  bool get chronological => this == newest || this == oldest;
}
