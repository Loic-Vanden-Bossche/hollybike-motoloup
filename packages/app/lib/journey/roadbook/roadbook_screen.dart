import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_bloc.dart';
import 'package:hollybike/event/bloc/event_journey_bloc/event_journey_event.dart';
import 'package:hollybike/event/trip/trip.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/event/types/event.dart';
import 'package:hollybike/event/types/event_details.dart';
import 'package:hollybike/journey/utils/replay_track.dart';
import 'package:hollybike/journey/navigation/directions.dart';
import 'package:hollybike/event/widgets/journey/upload_journey_modal.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'club_places_service.dart';
import 'roadbook_service.dart';

class RoadbookScreen extends StatefulWidget {
  final Event? event;
  final EventJourneyBloc? bloc;
  final RoadbookService? service;
  final Map<String, dynamic>? file;
  final bool generate;
  final FuelPreferences? fuel;
  final ClubPlacesService? places;
  bool get placesOnly => event == null && places != null;
  const RoadbookScreen._({
    this.event,
    this.bloc,
    this.service,
    this.file,
    this.generate = false,
    this.fuel,
    this.places,
  });

  static Future<void> clubMap(BuildContext context) async {
    final account = context.read<AuthBloc>().state.authSession;
    if (account == null) return;
    final places = ClubPlacesService(context.read<DioClient>(), account.key);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RoadbookScreen._(places: places)),
    );
  }

  static Future<bool?> edit(
    BuildContext context,
    Event event, {
    bool generate = false,
  }) async {
    final account = context.read<AuthBloc>().state.authSession;
    if (account == null) return false;
    final profile = context.read<ProfileBloc>().currentProfile;
    final service = RoadbookService(
      context.read<DioClient>(),
      account.key,
      event.id,
      profile is ProfileLoadSuccessEvent && profile.session.key == account.key
          ? profile.profile.id
          : null,
    );
    final fuel =
        profile is ProfileLoadSuccessEvent && profile.session.key == account.key
        ? FuelPreferences.current(context)
        : null;
    final bloc = context.read<EventJourneyBloc>();
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RoadbookScreen._(
          event: event,
          bloc: bloc,
          service: service,
          generate: generate,
          fuel: fuel,
          places: ClubPlacesService(service.client, service.account),
        ),
      ),
    );
  }

  @override
  State<RoadbookScreen> createState() => _RoadbookScreenState();
}

class _RoadbookScreenState extends State<RoadbookScreen> {
  static const _origin = 'https://appassets.androidplatform.net';
  static const _url =
      '$_origin/assets/flutter_assets/assets/ride_map/roadbook.html';
  static const _sources = {
    'https://cartes.gouv.fr/',
    'https://openfreemap.org/',
    'https://openmaptiles.org/',
    'https://www.openstreetmap.org/copyright',
  };
  InAppWebViewController? _web;
  Timer? _timer;
  bool _ready = false, _failed = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 16), _fail);
  }

  void _fail() {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _failed = true);
  }

  Future<void> _open(InAppWebViewController web, WebUri? url) async {
    if (_ready || _failed || !mounted || url.toString() != _url) return;
    final draft = await widget.service?.read();
    num? consumption;
    try {
      final value = (await widget.fuel?.read())?['consumption'];
      if (value is num && value >= 1 && value <= 30) consumption = value;
    } catch (_) {
      // The generator can still use its editable default without the garage.
    }
    if (!mounted || _failed) return;
    final options = {
      'activity': widget.event?.activity ?? 'moto',
      'name': widget.event?.name,
      'start': widget.event?.startDate.millisecondsSinceEpoch,
      'day': Theme.of(context).brightness == Brightness.light,
      'palette': ?mapPalette(Theme.of(context).colorScheme)?.web,
      'reduced': MediaQuery.disableAnimationsOf(context),
      'generate': widget.generate,
      'placesOnly': widget.placesOnly,
      'club': widget.places != null,
      'consumption': ?consumption,
      'draft': draft,
      'file': widget.file,
    };
    try {
      final ok = await web.evaluateJavascript(
        source: 'openRoadbook(${jsonEncode(options)})',
      );
      if (!mounted || _failed) return;
      if (ok != true) return _fail();
      _timer?.cancel();
      setState(() => _ready = true);
    } catch (_) {
      _fail();
    }
  }

  // The ordinary import flow creates the library entry, uploads the file and
  // attaches one event step. A failure keeps the editor open for retry.
  Future<bool> _attach(Map data) async {
    final source = jsonEncode(data);
    final feature = publishedRoadbook(source);
    if (feature == null || !await widget.service!.active() || !mounted) {
      return false;
    }
    final title = feature['properties']['name'];
    if (title is! String || title.trim().isEmpty || title.length > 80) {
      return false;
    }
    final folder = await Directory.systemTemp.createTemp('hollybike-roadbook-');
    try {
      final file = await File('${folder.path}/roadbook.geojson')
          .writeAsString(source);
      if (!mounted || widget.bloc!.isClosed) return false;
      final added = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => BlocProvider.value(
          value: widget.bloc!,
          child: UploadJourneyModal(
            request: UploadJourneyFileToEvent(
              eventId: widget.event!.id,
              name: title,
              stepName: title,
              activity: feature['properties']['activity'] as String?,
              file: file,
            ),
          ),
        ),
      );
      if (added == true && mounted) Navigator.of(context).pop(true);
      return added == true;
    } finally {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // The system can purge temporary files independently.
      }
    }
  }

  Future<dynamic> _handle(JavaScriptHandlerFunctionData call) async {
    if (!mounted ||
        _failed ||
        !call.isMainFrame ||
        call.requestUrl.toString() != _url ||
        call.args.isEmpty) {
      return null;
    }
    final data = call.args.length > 1 ? call.args[1] : null;
    try {
      switch (call.args.first) {
        case 'places':
          if (data is! Map || widget.places == null) return null;
          if (data['op'] != 'pick' && data['op'] != 'directions') {
            return await widget.places!.perform(data);
          }
          if (_busy) return null;
          _busy = true;
          try {
            return await widget.places!.perform(
              data,
              directions: () async {
                final target = RideDestination.club(data);
                if (target == null ||
                    !mounted ||
                    ModalRoute.isCurrentOf(context) != true ||
                    context.read<AuthBloc>().state.authSession?.key !=
                        widget.places!.session) {
                  return false;
                }
                await target.open(
                  context,
                  activity:
                      data['activity'] as String? ??
                      widget.event?.activity ??
                      'moto',
                );
                return true;
              },
              pickImage: () async {
                if (!mounted || ModalRoute.isCurrentOf(context) != true) {
                  return null;
                }
                return pickPhoto(
                  context,
                  purpose: PhotoPurpose.place,
                  maxDimension: 1400,
                );
              },
            );
          } finally {
            _busy = false;
          }
        case 'station':
          if (_busy ||
              widget.service == null ||
              data is! List ||
              data.isEmpty ||
              data.length > 90000) {
            return null;
          }
          if (!data.every(
            (p) =>
                p is List &&
                p.length == 3 &&
                p.every((v) => v is num && v.isFinite),
          )) {
            return null;
          }
          _busy = true;
          try {
            return await FuelButton.choose(context, data);
          } finally {
            _busy = false;
          }
        case 'route':
          if (data is Map) return await widget.service?.route(data);
        case 'draft':
          if (data is Map) return await widget.service?.save(data);
        case 'back':
          if (!_busy) Navigator.of(context).pop();
        case 'save':
          if (_busy || widget.service == null || data is! Map) return false;
          _busy = true;
          try {
            return await _attach(data);
          } finally {
            _busy = false;
          }
        case 'export':
          if (_busy ||
              data is! String ||
              data.length > 8000000 ||
              !data.startsWith('<?xml')) {
            return false;
          }
          _busy = true;
          try {
            final saved = await FilePicker.saveFile(
              fileName: 'hollybike-roadbook.gpx',
              bytes: utf8.encode(data),
            );
            return saved != null;
          } finally {
            _busy = false;
          }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _back() async {
    if (_busy) return;
    try {
      if (_ready &&
          !_failed &&
          await _web?.evaluateJavascript(source: 'backInRoadbook()') == true) {
        return;
      }
    } catch (_) {
      /* A broken map must not trap the user. */
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.places?.close();
    widget.service?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (_, state) => state.authSession?.key != widget.places?.session,
    listener: (context, _) {
      final route = ModalRoute.of(context);
      if (route?.isActive != true) return;
      final nav = Navigator.of(context);
      nav.popUntil((r) => r == route);
      if (route!.isCurrent) nav.pop();
    },
    child: _map(),
  );

  Widget _map() => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (popped, result) {
      if (!popped) _back();
    },
    child: Scaffold(
      body: SafeArea(
        child: _failed
            ? Center(
                child: FilledButton.icon(
                  onPressed: _back,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(
                    widget.placesOnly
                        ? 'Carte indisponible · Retour'
                        : 'Roadbook indisponible · Retour',
                  ),
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(_url)),
                    initialSettings: InAppWebViewSettings(
                      webViewAssetLoader: WebViewAssetLoader(
                        pathHandlers: [AssetsPathHandler(path: '/assets/')],
                      ),
                      javaScriptBridgeOriginAllowList: {_origin},
                      javaScriptBridgeForMainFrameOnly: true,
                      javaScriptHandlersForMainFrameOnly: true,
                      javaScriptHandlersOriginAllowList: {
                        r'^https://appassets\.androidplatform\.net/?$',
                      },
                      domStorageEnabled: true,
                      allowFileAccess: false,
                      allowContentAccess: false,
                      useShouldOverrideUrlLoading: true,
                      supportZoom: false,
                      disableContextMenu: true,
                    ),
                    onWebViewCreated: (web) {
                      _web = web;
                      web.addJavaScriptHandler(
                        handlerName: 'roadbook',
                        callback: _handle,
                      );
                    },
                    shouldOverrideUrlLoading: (_, action) async {
                      final url = action.request.url.toString();
                      if (url == _url) return NavigationActionPolicy.ALLOW;
                      if (_sources.contains(url) && action.hasGesture == true) {
                        await launchUrl(
                          Uri.parse(url),
                          mode: LaunchMode.externalApplication,
                        );
                      }
                      return NavigationActionPolicy.CANCEL;
                    },
                    onLoadStop: _open,
                    onReceivedError: (_, request, error) {
                      if (request.isForMainFrame == true) _fail();
                    },
                  ),
                  if (!_ready)
                    ColoredBox(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
      ),
    ),
  );
}

/// Older GPX imports have no itinerary metadata. Only present the action for
/// an actual HollyBike roadbook when a participant opens the details sheet.
class PublishedRoadbook extends StatefulWidget {
  final EventDetails? details;
  final int? stepId;
  const PublishedRoadbook({
    super.key,
    required this.url,
    this.details,
    this.stepId,
  });
  final String url;
  @override
  State<PublishedRoadbook> createState() => _PublishedRoadbookState();
}

class _PublishedRoadbookState extends State<PublishedRoadbook> {
  final _client = http.Client();
  late final _file = _load();
  Future<Map<String, dynamic>?> _load() async {
    try {
      final response = await _client
          .get(Uri.parse(widget.url))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final file = publishedRoadbook(utf8.decode(response.bodyBytes));
        var details = widget.details;
        if (file == null || details == null) return file;
        // A second day's first stop is not a continuation of yesterday's clock.
        if (mounted &&
            details.isParticipating &&
            multiDay(details.event) &&
            widget.stepId != null) {
          final library = context.read<OfflineLibrary?>();
          if (library != null) {
            TripPlan? plan;
            try {
              plan = await library
                  .tripFor(details)
                  .timeout(const Duration(seconds: 6));
            } catch (_) {
              if (library.closed) return null;
              plan = library.packs[details.event.id]?.trip;
            }
            final day = plan?.forStep(widget.stepId!);
            if (day != null && day.within(details.event)) {
              details = day.forDay(details);
            }
          }
        }
        final steps = [...details.journeySteps]
          ..sort((a, b) => a.position.compareTo(b.position));
        var departure = details.event.startDate;
        for (final step in steps) {
          if (step.id == widget.stepId) {
            final doc = file['properties']['roadbook']['doc'];
            doc['start'] = departure.millisecondsSinceEpoch;
            final stops = doc['stops'] as List;
            if (step.pauses?.length == stops.length) {
              for (var i = 0; i < stops.length; i++) {
                stops[i]['pause'] = step.pauses![i];
              }
            }
            return file;
          }
          final url = step.journey.file;
          if (url == null) return null;
          final previous = await _client
              .get(Uri.parse(url))
              .timeout(const Duration(seconds: 10));
          if (previous.statusCode != 200) return null;
          final track = jsonDecode(
            await compute(prepareReplay, utf8.decode(previous.bodyBytes)),
          );
          track['activity'] = step.activity;
          track['schedule'] = stageSchedule(track['schedule'], step.pauses);
          departure = departure.add(Duration(seconds: stageSeconds(track)));
        }
        return file;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _file,
    builder: (context, state) {
      return ContentReveal(
        ready: state.hasData,
        resize: true,
        child: state.hasData
            ? Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.route_outlined),
                    label: const Text('Roadbook et horaires'),
                    onPressed: () => Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => RoadbookScreen._(file: state.data),
                      ),
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
    },
  );
}
