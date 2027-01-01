import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/journey/loops/slots.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/weather/services/route_weather.dart';
import 'package:hollybike/weather/types/weather_condition.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../types/weather_focus.dart';
import '../types/weather_passage.dart';
import '../types/weather_trip.dart';
import 'radar_screen.dart';
import 'weather_scenery.dart';

class RouteWeatherScreen extends StatefulWidget {
  final EventDetails? details;
  final WeatherFocus? focus;
  final RouteWeather? service;
  const RouteWeatherScreen({
    super.key,
    required EventDetails this.details,
    this.service,
  }) : focus = null;
  const RouteWeatherScreen.passage({
    super.key,
    required WeatherFocus this.focus,
    this.service,
  }) : details = null;

  @override
  State<RouteWeatherScreen> createState() => _RouteWeatherScreenState();
}

Map<String, String> _warnings(Map hours, int passage) {
  final result = <String, String>{};
  for (int offset = -7200; offset <= 7200; offset += 1800) {
    final time = passage + offset;
    final warning = WeatherPassage(hours, time).risks;
    if (warning.isNotEmpty) result[time.toString()] = warning.join(' · ');
  }
  return result;
}

enum _View { loading, openingMap, map, passages }

class _RouteWeatherScreenState extends State<RouteWeatherScreen> {
  static const _url =
      'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/weather.html';
  static const _links = {
    'https://open-meteo.com/',
    'https://openfreemap.org/',
    'https://www.openstreetmap.org/copyright',
    'https://openmaptiles.org/',
  };
  final _client = http.Client();
  late final _service = widget.service ?? RouteWeather(_client);
  Map<String, dynamic>? _data;
  String? _error;
  Timer? _timer;
  _View _view = _View.loading;
  int _version = 0;
  bool _placesRequested = false;
  bool _mapFailed = false;
  List<({EventDetails details, bool estimated})>? _days;
  InAppWebViewController? _web;

  @override
  void initState() {
    super.initState();
    final details = widget.details;
    if (details != null && dayCount(details.event) > 1) {
      _loadDays(details);
    } else {
      _load();
    }
  }

  Future<void> _loadDays(EventDetails details) async {
    final library = context.read<OfflineLibrary?>();
    TripPlan? plan;
    if (library != null && details.callerParticipation != null) {
      try {
        plan = await library.tripFor(details);
      } catch (_) {
        if (!library.closed) {
          plan = library.copyOf(details.event.id, null)?.trip;
        }
      }
    }
    if (mounted) setState(() => _days = RouteWeather.days(details, plan));
  }

  Widget _chooseDay(List<({EventDetails details, bool estimated})> days) {
    return Scaffold(
      appBar: AppBar(title: const Text('Météo par journée')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final day in days)
              ListTile(
                leading: Icon(
                  day.estimated
                      ? Icons.schedule
                      : Icons.calendar_today_outlined,
                ),
                title: Text(
                  day.estimated
                      ? 'Étapes sans horaire · estimation'
                      : day.details.event.name,
                ),
                subtitle: Text(
                  [
                    if (day.estimated) 'Programme indisponible ou incomplet. Estimation depuis le départ de la sortie.',
                    DateFormat(
                      'EEEE d MMMM · HH:mm',
                      'fr_FR',
                    ).format(day.details.event.startDate.toLocal()),
                    if (!RouteWeather.available(day.details)) 'Tracé incomplet',
                  ].join('\n'),
                ),
                trailing: const Icon(Icons.chevron_right),
                enabled: RouteWeather.available(day.details),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RouteWeatherScreen(
                      details: day.details,
                      service: widget.service,
                    ),
                  ),
                ),
              ),
            if (days.any((day) => day.estimated))
              TextButton.icon(
                onPressed: () {
                  setState(() => _days = null);
                  _loadDays(widget.details!);
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Vérifier le programme'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final result =
          await (widget.focus?.forecast(_service) ??
              _service.load(widget.details!));
      if (!mounted) return;
      // Resolve the same hourly hazards for the native list and all the
      // departure simulations, without a second weather or traffic request.
      for (final stop in result['stops'] as List) {
        final hours = stop['hours'];
        if (hours is Map) {
          stop['warnings'] = _warnings(
            hours,
            result['start'] + stop['seconds'],
          );
        }
      }
      _data = result;
      if (RideMap.supported) {
        _tryMap();
      } else {
        _passages(_version);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : 'Vérifiez votre connexion pour obtenir les prévisions du parcours.';
      });
    }
  }

  // Retrying the renderer needs neither a new GPX download nor new forecasts.
  void _tryMap() {
    final version = ++_version;
    setState(() => _view = _View.openingMap);
    _timer = Timer(const Duration(seconds: 15), () => _passages(version));
  }

  void _passages(int version, {bool requested = false}) {
    if (!mounted || version != _version) return;
    _timer?.cancel();
    _version++;
    _mapFailed = !requested;
    _web = null;
    setState(() => _view = _View.passages);
    unawaited(_places());
  }

  Future<void> _open(
    InAppWebViewController web,
    WebUri? url,
    int version,
  ) async {
    if (!mounted ||
        version != _version ||
        url.toString() != _url ||
        _view != _View.openingMap) {
      return;
    }
    final options = {
      'day': Theme.of(context).brightness == Brightness.light,
      'palette': ?mapPalette(Theme.of(context).colorScheme)?.web,
      'focused': widget.focus != null,
      'reduced': MediaQuery.disableAnimationsOf(context),
    };
    try {
      final ok = await web.evaluateJavascript(
        source: 'openWeather(${jsonEncode(_data)},${jsonEncode(options)})',
      );
      if (!mounted || version != _version) return;
      if (ok == true) {
        _timer?.cancel();
        _web = web;
        setState(() => _view = _View.map);
        unawaited(_places());
        return;
      }
    } catch (_) {
      // The local page can fail to start on older WebViews.
    }
    _passages(version);
  }

  Future<void> _places() async {
    if (_placesRequested || widget.focus != null) return;
    _placesRequested = true;
    try {
      await for (final (i, name) in _service.places(_data!)) {
        if (!mounted) return;
        _data!['stops'][i]['name'] = name;
        if (_view == _View.passages) setState(() {});
        await _web?.evaluateJavascript(
          source: 'setWeatherPlace($i,${jsonEncode(name)})',
        );
      }
    } catch (_) {
      // Place names are optional, the readings remain tied to their distances.
    }
  }

  Future<void> _showList(
    Map<String, dynamic> plan,
    int offset,
    int version,
  ) async {
    final index = await showRideSheet<int>(
      context: context,
      builder: (sheet) => Column(
        children: [
          RideSheetHeader(
            title: offset == 0 ? 'Passages prévus' : 'Passages simulés',
          ),
          Expanded(
            child: _Passages(
              plan: plan,
              retry: null,
              onSelect: (index) => Navigator.of(sheet).pop(index),
            ),
          ),
        ],
      ),
    );
    if (!mounted ||
        index == null ||
        version != _version ||
        _view != _View.map) {
      return;
    }
    try {
      await _web?.evaluateJavascript(source: 'jump($index)');
    } catch (_) {
      _passages(version);
    }
  }

  Future<void> _radar([int? index]) {
    final focus = widget.focus;
    if (focus != null) return openPassageRadar(context, focus);
    return openEventRadar(
      context,
      WeatherTrip(widget.details!),
      plan: _data,
      stopIndex: index,
    );
  }

  @override
  void dispose() {
    _client.close();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_days case final days?) return _chooseDay(days);
    final version = _version;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_view == _View.openingMap || _view == _View.map)
              InAppWebView(
                key: ValueKey(version),
                initialUrlRequest: URLRequest(url: WebUri(_url)),
                initialSettings: InAppWebViewSettings(
                  webViewAssetLoader: WebViewAssetLoader(
                    pathHandlers: [AssetsPathHandler(path: '/assets/')],
                  ),
                  javaScriptBridgeEnabled: false,
                  allowFileAccess: false,
                  allowContentAccess: false,
                  useShouldOverrideUrlLoading: true,
                  supportZoom: false,
                  disableContextMenu: true,
                ),
                onLoadStop: (web, url) => _open(web, url, version),
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame == true) _passages(version);
                },
                onRenderProcessGone: (_, _) => _passages(version),
                shouldOverrideUrlLoading: (_, action) async {
                  final url = action.request.url.toString();
                  if (url == _url) return NavigationActionPolicy.ALLOW;
                  if (action.hasGesture == true && _links.contains(url)) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onConsoleMessage: (_, message) {
                  if (!mounted || version != _version) return;
                  if (message.message == 'weather:leave') {
                    Navigator.of(context).maybePop();
                  } else if (message.message.startsWith('weather:radar:') &&
                      _view == _View.map &&
                      ModalRoute.isCurrentOf(context) == true) {
                    final index = int.tryParse(message.message.split(':').last);
                    if (index != null &&
                        index >= 0 &&
                        index < (_data!['stops'] as List).length) {
                      _radar(index);
                    }
                  } else if (message.message.startsWith('weather:passages:') &&
                      _view == _View.map) {
                    final offset = int.tryParse(
                      message.message.split(':').last,
                    );
                    if (offset == null ||
                        offset.abs() > 7200 ||
                        offset % 1800 != 0 ||
                        ModalRoute.isCurrentOf(context) != true) {
                      return;
                    }
                    final plan = {..._data!, 'start': _data!['start'] + offset};
                    _showList(plan, offset, version);
                  }
                },
              ),
            if (_view != _View.map)
              ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Column(
                  children: [
                    SizedBox(
                      height: kToolbarHeight,
                      child: AppBar(
                        primary: false,
                        leading: const BackButton(),
                        title: const Text('Météo du parcours'),
                        actions: [
                          if (_view == _View.passages || _error != null)
                            IconButton(
                              icon: const Icon(Icons.radar_rounded),
                              tooltip: 'Radar des précipitations',
                              onPressed: () => _radar(),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ContentReveal(
                        revision: (_view, _error),
                        child: _view == _View.passages
                            ? _Passages(
                                plan: _data!,
                                retry: RideMap.supported ? _tryMap : null,
                                mapFailed: _mapFailed,
                                focus: widget.focus,
                              )
                            : _status(context, version),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _status(BuildContext context, int version) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final loadingMap = _view == _View.openingMap;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          spacing: 16,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: c.secondaryContainer,
              foregroundColor: c.secondary,
              child: Icon(
                _error != null
                    ? Icons.cloud_off_rounded
                    : loadingMap
                    ? Icons.map_outlined
                    : Icons.route_rounded,
                size: 32,
              ),
            ),
            Text(
              _error != null
                  ? 'Prévisions indisponibles'
                  : loadingMap
                  ? 'Ouverture de la carte…'
                  : 'Météo à chaque passage…',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (_error != null) ...[
              Text(_error!, textAlign: TextAlign.center),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ] else ...[
              if (widget.details?.event.name.isNotEmpty == true)
                Text(
                  widget.details!.event.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.onPrimaryContainer),
                ),
              if (!MediaQuery.disableAnimationsOf(context))
                const SizedBox(width: 142, child: LinearProgressIndicator()),
              if (loadingMap)
                OutlinedButton.icon(
                  onPressed: () => _passages(version, requested: true),
                  icon: const Icon(Icons.view_timeline_outlined),
                  label: const Text('Voir les passages'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Passages extends StatelessWidget {
  const _Passages({
    required this.plan,
    required this.retry,
    this.mapFailed = false,
    this.focus,
    this.onSelect,
  });
  final bool mapFailed;
  final WeatherFocus? focus;
  final ValueChanged<int>? onSelect;
  final Map<String, dynamic> plan;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final stops = plan['stops'] as List;
    final distance = _Passage.number.format(plan['distance'] / 1000);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: stops.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(plan['title'], style: theme.textTheme.titleMedium),
                Text(
                  focus == null
                      ? '$distance km · ${plan['timing']}'
                      : 'Passage au km $distance',
                  style: TextStyle(
                    color: c.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Open-Meteo · Heures locales du téléphone',
                  style: TextStyle(fontSize: 13, color: c.onPrimaryContainer),
                ),
                if (focus == null) WeatherSlotButton(plan: plan),
                if (retry != null)
                  OutlinedButton.icon(
                    onPressed: retry,
                    icon: const Icon(Icons.map_outlined),
                    label: Text(
                      mapFailed ? 'Réessayer la carte' : 'Revenir à la carte',
                    ),
                  ),
              ],
            ),
          );
        }
        final index = i - 1;
        return _Passage(
          stop: stops[index],
          index: index,
          start: plan['start'],
          action: onSelect == null
              ? null
              : TextButton.icon(
                  onPressed: () => onSelect!(index),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    'Voir au km ${_Passage.number.format(stops[index]['meters'] / 1000)}',
                  ),
                ),
        );
      },
    );
  }
}

class _Passage extends StatelessWidget {
  const _Passage({
    required this.stop,
    required this.index,
    required this.start,
    required this.action,
  });
  final Map<String, dynamic> stop;
  final int index, start;
  final Widget? action;
  static final number = NumberFormat('0.#', 'fr_FR');
  static final _date = DateFormat("HH 'h' mm · d MMM", 'fr_FR');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final time = start + (stop['seconds'] as int);
    final date = DateTime.fromMillisecondsSinceEpoch(time * 1000);
    final hours = stop['hours'] as Map? ?? {};
    final weather = WeatherPassage(hours, time);
    final warning = stop['warnings']?[time.toString()];
    final code = weather.code;
    final condition = code == null ? null : getWeatherCondition(code);
    final day = weather.day;
    final temperature = weather.temperature?.round();
    final risk = weather.probability;
    final rain = weather.rain;
    final wind = weather.wind?.round();
    final gust = weather.gust;
    final water = [
      if (risk != null && risk >= 0 && risk <= 100) '${risk.round()} %',
      if (rain != null && rain >= 0) '${number.format(rain)} mm',
    ];
    final facts = [
      if (water.isNotEmpty)
        (Icons.water_drop_outlined, 'Pluie ${water.join(' · ')}'),
      if (wind != null && wind >= 0) (Icons.air_rounded, 'Vent $wind km/h'),
      if (gust != null && gust >= 0)
        (Icons.flag_outlined, 'Rafales ${gust.round()} km/h'),
    ];
    final large =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(296);
    final place = Text(
      stop['name'] ?? 'Point ${index + 1}',
      style: theme.textTheme.titleMedium,
    );
    final subtitle = condition == null
        ? null
        : Text(
            code == 0 && !day
                ? 'Nuit claire'
                : getWeatherConditionLabel(condition),
            style: TextStyle(color: c.onPrimaryContainer),
          );
    final readings = [
      if (condition != null)
        WeatherGlyph(condition: condition, isDay: day, size: 34),
      if (temperature != null)
        Text('$temperature °C', style: theme.textTheme.titleMedium),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: c.primaryContainer,
        border: Border.all(color: c.outlineVariant.withValues(alpha: .38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 9,
        children: [
          Text(
            [
              'Prévu à ${_date.format(date)}',
              '${number.format(stop['meters'] / 1000)} km',
              if ((stop['pause'] ?? 0) > 0) 'Pause ${stop['pause']} min',
            ].join(' · '),
            style: theme.textTheme.titleSmall?.copyWith(color: c.secondary),
          ),
          if (large) ...[
            place,
            ?subtitle,
            if (readings.isNotEmpty)
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: readings,
              ),
          ] else
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [place, ?subtitle],
                  ),
                ),
                ...readings,
              ],
            ),
          if (warning != null)
            Text(
              warning,
              style: theme.textTheme.titleSmall?.copyWith(color: c.tertiary),
            ),
          if (facts.isEmpty && condition == null && temperature == null)
            Text(
              'Prévision indisponible',
              style: TextStyle(color: c.onPrimaryContainer),
            ),
          if (facts.isNotEmpty)
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final (icon, label) in facts)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      Icon(icon, size: 16, color: c.secondary),
                      Flexible(
                        child: Text(
                          label,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ?action,
        ],
      ),
    );
  }
}
