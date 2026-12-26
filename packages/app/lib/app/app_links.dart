import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/auth/widgets/signup_link_dialog.dart';
import 'package:hollybike/event/polls/poll_page.dart';
import 'package:hollybike/event/screens/event_details_screen.dart';
import 'package:hollybike/event/services/event/event_repository.dart';
import 'package:hollybike/fuel/fuel_map.dart';
import 'package:hollybike/journey/conditions/road_check_button.dart';
import 'package:hollybike/journey/film/film_screen.dart';
import 'package:hollybike/journey/roadbook/roadbook_screen.dart';
import 'package:hollybike/notification/inbox_bell.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/profile/rider/rider_screen.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/weather/widgets/radar_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'app_router.gr.dart';
import 'holly_link.dart';

/// The native side keeps the last VIEW intent until Flutter takes it. Keep a
/// protected destination in memory until the login guard has finished.
class AppLinks extends NavigatorObserver {
  final StackRouter router;
  final AuthBloc auth;
  AppLinks(this.router, this.auth);

  static const channel = MethodChannel('com.hollybike/app_links');
  ModalRoute<dynamic>? _top;
  String? _pending;
  bool _scheduled = false;
  bool _disposed = false;
  int _revision = 0;

  void start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'available') await _take();
    });
    unawaited(_take());
  }

  void dispose() {
    _disposed = true;
    _pending = null;
    _top = null;
    channel.setMethodCallHandler(null);
  }

  Future<void> _take() async {
    try {
      final url = await channel.invokeMethod<String>('take');
      if (_disposed || url == null) return;
      _revision++;
      _pending = url;
      _schedule();
    } on MissingPluginException {
      // The Android channel is absent on other platforms.
    } on PlatformException {
      // Never log a signed invitation.
    }
  }

  void sessionChanged(AuthSession? before, AuthSession? after) {
    if (before != null && before.key != after?.key) {
      _pending = null;
      _revision++;
    }
    _schedule();
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _top = topRoute is ModalRoute ? topRoute : null;
    _schedule();
  }

  void _schedule() {
    if (_scheduled || _pending == null || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) unawaited(_deliver());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _deliver() async {
    final raw = _pending;
    final route = _top;
    final context = route?.subtreeContext;
    final state = auth.state;
    if (raw == null ||
        route == null ||
        route is PopupRoute ||
        !route.isCurrent ||
        context == null ||
        !context.mounted ||
        state is AuthInitial ||
        state is AuthStorageUnavailable) {
      return;
    }
    final link = HollyLink.parse(raw);
    final session = state.authSession;
    if (link != null &&
        link.target != LinkTarget.invitation &&
        (session == null ||
            route.settings.name == LoginRoute.name ||
            route.settings.name == SignupRoute.name)) {
      return;
    }
    _pending = null;
    final revision = _revision;
    bool active() =>
        !_disposed &&
        revision == _revision &&
        auth.state.authSession?.key == session?.key &&
        route.isCurrent;
    try {
      if (link == null) {
        _message(context, 'Lien HollyBike invalide ou incomplet.');
      } else if (link.target == LinkTarget.invitation) {
        if (route.settings.name == SignupRoute.name &&
            router.current.queryParams.getString('verify', '') ==
                link.invitation!['verify']) {
          return;
        }
        await openInvitation(context, router, link, connected: session != null);
      } else if (session != null) {
        if (!HollyLink.hosted(session.host)) {
          _message(context, 'Ouvrez ce lien avec votre compte HollyBike.');
          return;
        }
        await _open(context, link, session, active);
      }
    } on FlutterError {
      rethrow;
    } catch (_) {
      // The session or a resource can disappear during a request. None of
      // the underlying errors or their request URLs belong in the message.
      if (context.mounted && active()) {
        _message(
          context,
          'Contenu indisponible. Vérifiez votre accès et votre connexion.',
        );
      }
    }
  }

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(
    BuildContext context,
    HollyLink link,
    AuthSession session,
    bool Function() active,
  ) async {
    final event = link.event;
    if (link.journey != null || link.target == LinkTarget.recording) {
      final recording = link.target == LinkTarget.recording;
      final id = recording ? link.id! : link.journey!;
      final response = await context
          .read<DioClient>()
          .dio
          .get<Map<String, dynamic>>(
            recording ? '/user-journeys/$id' : '/journeys/$id',
            options: Options(extra: {AuthInterceptor.sessionKey: session.key}),
          );
      if (!context.mounted || !active()) return;
      final data = response.data;
      if (data == null || data['id'] != id || data['file'] is! String) {
        throw const FormatException();
      }
      final file = data['file'] as String;
      final title = data['name'] as String? ?? 'Tracé de la balade';
      if (link.target == LinkTarget.fuel) {
        await FuelButton.open(
          context,
          fileUrl: file,
          title: title,
          along: true,
        );
      } else {
        router.push(
          UserJourneyMapRoute(
            fileUrl: file,
            title: title,
            journeyId: recording ? id : null,
          ),
        );
      }
      return;
    }
    switch (link.target) {
      case LinkTarget.invitation || LinkTarget.recording || LinkTarget.journey:
        return;
      case LinkTarget.events:
        _events(context);
      case LinkTarget.profile:
        router.push(ProfileRoute(urlId: '${link.id}'));
      case LinkTarget.polls || LinkTarget.poll:
        await PollEntry.open(context, pollId: link.id, stillRequested: active);
      case LinkTarget.notifications:
        await showInbox(context);
      case LinkTarget.places:
        await RoadbookScreen.clubMap(context);
      case LinkTarget.garage:
        final profile = await context
            .read<ProfileBloc>()
            .profileRepository
            .getProfile(session);
        if (context.mounted && active()) {
          await RiderEntry.open(
            context,
            owner: profile.id,
            tab: RiderTab.garage,
          );
        }
      case LinkTarget.fuel:
        if (event == null) {
          await FuelButton.open(context);
          return;
        }
        final details = await context.read<EventRepository>().fetchEventDetails(
          event,
        );
        if (!context.mounted || !active()) return;
        final step = link.step ?? details.currentStepId;
        final file = step == null
            ? details.currentJourney?.file
            : details.journeySteps
                  .where((s) => s.id == step)
                  .firstOrNull
                  ?.journey
                  .file;
        if (file == null) throw const FormatException();
        await FuelButton.open(
          context,
          fileUrl: file,
          stepId: step,
          title: details.event.name,
          along: true,
        );
      case LinkTarget.weather when event == null:
        await openRadar(context, title: 'Observations récentes');
      case LinkTarget.replay when event != null:
        RideFilmLink.open(context, event);
      case LinkTarget.conditions when event != null:
        final details = await context.read<EventRepository>().fetchEventDetails(
          event,
        );
        if (!context.mounted || !active()) return;
        final ok = await showGlassConfirmationDialog(
          context: context,
          title: 'Vérifier le parcours',
          message:
              'Consulter les conditions pour « ${details.event.name} » ? '
              'Des points du tracé seront envoyés à Open-Meteo.',
          confirmLabel: 'Vérifier',
        );
        if (ok == true && context.mounted && active()) {
          await RoadCheckButton.event(details).open(context);
        }
      default:
        if (event == null) {
          _events(context);
          _message(
            context,
            'Choisissez une sortie pour consulter son parcours.',
          );
          return;
        }
        router.push(eventLinkRoute(link));
    }
  }

  void _events(BuildContext context) {
    // Popping back to an existing page could discard an editor or an active ride.
    if (ModalRoute.settingsOf(context)?.name != EventsRoute.name) {
      router.push(const EventsRoute());
    }
  }
}

EventDetailsRoute eventLinkRoute(HollyLink link) => EventDetailsRoute(
  event: null,
  notificationEventId: link.event!,
  animate: false,
  initialStepId: link.step,
  landing: switch (link.target) {
    LinkTarget.roadbook => EventLanding.map,
    LinkTarget.weather => EventLanding.weather,
    _ => switch (link.tab) {
      'map' => EventLanding.map,
      'group' => EventLanding.group,
      'photos' => EventLanding.photos,
      'weather' => EventLanding.weather,
      'radar' => EventLanding.radar,
      _ => EventLanding.info,
    },
  },
);
