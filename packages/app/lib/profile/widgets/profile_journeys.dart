import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/journey/map_palette.dart';
import 'package:hollybike/offline/pack.dart' show accountFolder;
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/widgets/loaders/themed_refresh_indicator.dart';
import 'package:hollybike/user/types/minimal_user.dart';
import 'package:hollybike/user_journey/type/user_journey.dart';
import 'package:hollybike/user_journey/widgets/user_journey_list.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/profile_journeys_bloc/profile_journeys_bloc.dart';
import '../bloc/profile_journeys_bloc/profile_journeys_event.dart';
import '../bloc/profile_journeys_bloc/profile_journeys_state.dart';
import '../rider/rider_service.dart';
import 'journey_outlines.dart';

class ProfileJourneys extends StatefulWidget {
  final MinimalUser user;
  final bool isMe;
  final bool isNested;
  final ValueChanged<UserJourney>? onJourneySelected;

  const ProfileJourneys({
    super.key,
    required this.user,
    required this.isMe,
    this.isNested = true,
    this.onJourneySelected,
  });

  @override
  State<ProfileJourneys> createState() => _ProfileJourneysState();
}

class _ProfileJourneysState extends State<ProfileJourneys> {
  late final _bloc = context.read<ProfileJourneysBloc>();
  JourneyOutlines? _outlines;

  @override
  void initState() {
    super.initState();
    if (widget.isMe) {
      final session = context.read<AuthBloc?>()?.state.authSession?.key;
      if (session != null) {
        _outlines = JourneyOutlines(
          RiderService(context.read<DioClient>(), session, widget.user.id),
          scope: '${accountFolder(session)}:${widget.user.id}',
        );
      }
    }
    if (_bloc.state.status == ProfileJourneysStatus.initial) {
      _bloc.add(RefreshProfileJourneys());
    }
  }

  bool? _day;
  String? _palette;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final day = Theme.of(context).brightness == Brightness.light;
    final palette = mapPalette(Theme.of(context).colorScheme)?.previewKey;
    if (_day == day && _palette == palette) return;
    _palette = palette;
    _day = day;
    _outlines?.update(_bloc.state.userJourneys, day: day, palette: palette);
  }

  @override
  void dispose() {
    _outlines?.dispose();
    super.dispose();
  }

  // The outer NestedScrollView only knows how far the profile banner has
  // collapsed. Only the list's own vertical viewport can ask for more rides.
  bool _onScroll(ScrollUpdateNotification notification) {
    final metrics = notification.metrics;
    final state = _bloc.state;
    if (notification.depth == 0 &&
        metrics.axis == Axis.vertical &&
        (notification.scrollDelta ?? 0) > 0 &&
        metrics.extentAfter < 320 &&
        state.status == ProfileJourneysStatus.success &&
        state.hasMore) {
      _bloc.add(LoadProfileJourneysNextPage());
    }
    return false;
  }

  Future<void> _refresh() async {
    _bloc.add(RefreshProfileJourneys());
    await _bloc.firstWhenNotLoading;
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ProfileJourneysBloc, ProfileJourneysState>(
      listener: (_, state) {
        if (state.status == ProfileJourneysStatus.success ||
            (state.status == ProfileJourneysStatus.error &&
                state.userJourneys.isEmpty)) {
          _outlines?.update(state.userJourneys, day: _day!, palette: _palette);
        }
      },
      builder: (context, state) => ThemedRefreshIndicator(
        onRefresh: _refresh,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: UserJourneyList(
            state: state,
            user: widget.user,
            isMe: widget.isMe,
            isNested: widget.isNested,
            outlines: _outlines,
            onJourneySelected: widget.onJourneySelected,
            onAction: (event) {
              if (mounted && !_bloc.isClosed) _bloc.add(event);
            },
          ),
        ),
      ),
    );
  }
}
