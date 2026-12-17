/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:auto_route/annotations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/theme/widgets/brand.dart';

@RoutePage()
class LoadingRoute extends StatelessWidget {
  const LoadingRoute({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: RideBackdrop()),
          SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HollyBrand(),
                SizedBox(height: 24),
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
        ],
      ),
    );
  }
}
