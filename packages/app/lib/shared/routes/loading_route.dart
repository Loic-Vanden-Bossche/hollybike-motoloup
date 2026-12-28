/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/annotations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/association/club_scope.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';

@RoutePage()
class LoadingRoute extends StatelessWidget {
  const LoadingRoute({super.key});

  @override
  Widget build(BuildContext context) {
    final club = ClubScope.customOf(context);
    if (club != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  if (club.logo(
                        Theme.of(context).brightness == Brightness.dark,
                      ) !=
                      null)
                    ClubLogo(club, size: 160),
                  Text(
                    club.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  SizedBox(
                    width: 128,
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Chargement de ${club.name}',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return const Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          RideBackdrop(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HollyBrand(),
                    SizedBox(height: 12),
                    SizedBox(width: 256, height: 90, child: RideTrail()),
                    SizedBox(height: 20),
                    SizedBox(
                      width: 128,
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Chargement de HollyBike',
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
