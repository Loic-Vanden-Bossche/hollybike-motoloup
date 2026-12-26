/// Public web URLs. Never pass an external URI straight to AutoRoute or Dio.
enum LinkTarget {
  invitation,
  events,
  event,
  profile,
  polls,
  poll,
  notifications,
  garage,
  places,
  fuel,
  weather,
  conditions,
  roadbook,
  replay,
  journey,
  recording,
}

class HollyLink {
  static const site = 'hollybike.chbrx.com';
  static const api = 'https://api.hollybike.chbrx.com';

  final LinkTarget target;
  final int? id;
  final int? event;
  final int? journey;
  final int? step;
  final String? tab;
  final Map<String, String>? invitation;

  const HollyLink._(
    this.target, {
    this.id,
    this.event,
    this.journey,
    this.step,
    this.tab,
    this.invitation,
  });

  static bool hosted(String? host) => host == api || host == '$api/';

  static Uri eventUrl(int id, {String? tab, int? step}) => Uri.https(
    site,
    '/events/$id',
    tab == null || tab == 'info'
        ? null
        : {'tab': tab, if (step != null && tab == 'map') 'step': '$step'},
  );

  String signupPath({required bool connected}) => Uri(
    path: '/invite',
    queryParameters: {
      ...invitation!,
      'popContext': connected ? 'connected' : 'guard',
    },
  ).toString();

  static int _id(String? text) {
    if (text == null || !RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(text)) {
      throw const FormatException();
    }
    final id = int.parse(text);
    if (id > 2147483647) throw const FormatException();
    return id;
  }

  static HollyLink? parse(String? raw) {
    if (raw == null ||
        raw.length > 4096 ||
        !RegExp(r'^https?://hollybike\.chbrx\.com/[a-z0-9/-]+(?:\?|$)')
            .hasMatch(raw) ||
        raw.contains(RegExp(r'[\s\\]'))) {
      return null;
    }
    try {
      final uri = Uri.parse(raw);
      if (uri.authority != site ||
          uri.hasFragment ||
          uri.queryParametersAll.values.any((v) => v.length != 1)) {
        return null;
      }
      final query = uri.queryParameters;
      final parts = uri.pathSegments;
      switch (parts) {
        case ['invite']:
          if (uri.scheme != 'https') return null;
          return _invite(query);
        case ['events']:
          return const HollyLink._(LinkTarget.events);
        case ['events', final id]:
          return HollyLink._(
            LinkTarget.event,
            event: _id(id),
            tab: query['tab'],
            step: query.containsKey('step') ? _id(query['step']) : null,
          );
        case ['users', final id]:
          return HollyLink._(LinkTarget.profile, id: _id(id));
        case ['polls']:
          return const HollyLink._(LinkTarget.polls);
        case ['polls', final id]:
          return HollyLink._(LinkTarget.poll, id: _id(id));
        case ['journeys', 'view', final id]:
          return HollyLink._(LinkTarget.journey, journey: _id(id));
        case ['user-journey', final id]:
          return HollyLink._(LinkTarget.recording, id: _id(id));
        case ['notifications']:
          return const HollyLink._(LinkTarget.notifications);
        case ['garage']:
          return const HollyLink._(LinkTarget.garage);
        case ['places']:
          return const HollyLink._(LinkTarget.places);
        case [final tool]:
          final target = switch (tool) {
            'fuel' => LinkTarget.fuel,
            'weather' => LinkTarget.weather,
            'conditions' => LinkTarget.conditions,
            'roadbook' => LinkTarget.roadbook,
            'replay' => LinkTarget.replay,
            _ => null,
          };
          if (target == null) return null;
          final event = query.containsKey('event') ? _id(query['event']) : null;
          final journey = query.containsKey('journey')
              ? _id(query['journey'])
              : null;
          if (event != null && journey != null) return null;
          return HollyLink._(
            target,
            event: event,
            journey: journey,
            step: query.containsKey('step') ? _id(query['step']) : null,
          );
        default:
          return null;
      }
    } on FormatException {
      return null;
    }
  }

  // The API checks the signature and invitation expiry when joining. Keep
  // signed values intact, but never let a link set credentials or navigation.
  static HollyLink? _invite(Map<String, String> query) {
    final host = query['host'] ?? '';
    final server = Uri.tryParse(host);
    final role = query['role'];
    final signature = query['verify'] ?? '';
    if (server == null ||
        !RegExp(r'^https://[a-zA-Z0-9.-]+(:[0-9]{1,5})?/?$').hasMatch(host) ||
        server.host.isEmpty ||
        server.port < 1 ||
        server.port > 65535 ||
        !const {'User', 'Admin', 'Root'}.contains(role) ||
        !RegExp(r'^[a-zA-Z0-9_-]{43}=?$').hasMatch(signature)) {
      return null;
    }
    return HollyLink._(
      LinkTarget.invitation,
      invitation: {
        'host': host,
        'role': role!,
        'association': _id(query['association']).toString(),
        'invitation': _id(query['invitation']).toString(),
        'verify': signature,
      },
    );
  }
}
