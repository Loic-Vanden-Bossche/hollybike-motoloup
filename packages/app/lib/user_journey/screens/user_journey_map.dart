/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/auto_route.dart';
import 'package:hollybike/journey/widgets/ride_map.dart';
import 'package:hollybike/shared/widgets/bar/top_bar_action_icon.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/map_surface.dart';
import 'package:material_ui/material_ui.dart';

class PhotoReplaySettings extends RouteSettings {
  final int imageId;
  const PhotoReplaySettings(this.imageId);
}

@RoutePage()
class UserJourneyMapScreen extends StatefulWidget {
  final String fileUrl;
  final String title;
  final int? eventId;
  final int? stepId;
  final int? journeyId;

  const UserJourneyMapScreen({
    super.key,
    required this.fileUrl,
    required this.title,
    this.eventId,
    this.stepId,
    this.journeyId,
  });

  @override
  State<UserJourneyMapScreen> createState() => _UserJourneyMapScreenState();
}

class _UserJourneyMapScreenState extends State<UserJourneyMapScreen> {
  final _ride = GlobalKey<RideMapState>();
  bool _viewerOpen = false;
  bool _mapLoading = true;
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_viewerOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _viewerOpen) _ride.currentState?.closeViewer();
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MapSurface(
                transition: ModalRoute.of(context)?.animation,
                loading: _mapLoading,
                loadingLabel: 'Chargement du tracé…',
                child: RideMap(
                  key: _ride,
                  onViewerChanged: (open) => setState(() => _viewerOpen = open),
                  fileUrl: widget.fileUrl,
                  title: widget.title,
                  eventId: widget.eventId,
                  stepId: widget.stepId,
                  journeyId: widget.journeyId,
                  onReady: () {
                    setState(() => _mapLoading = false);
                    final settings = ModalRoute.settingsOf(context);
                    if (settings is PhotoReplaySettings) {
                      _ride.currentState?.replayPhoto(settings.imageId);
                    }
                  },
                  onFallback: () => setState(() {
                    _viewerOpen = false;
                    _mapLoading = false;
                  }),
                ),
              ),
              if (!_viewerOpen)
                Positioned(
                  left: RideSpacing.inset,
                  top: RideSpacing.inset,
                  width: 48,
                  height: 48,
                  child: Semantics(
                    label: 'Retour',
                    button: true,
                    child: TopBarActionIcon(
                      icon: Icons.arrow_back,
                      onPressed: () => context.router.maybePop(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
