import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Only the bundled helmet inherits the club palette. Photos picked by a
/// member, including cached downloads, keep their original colors.
class DefaultProfilePicture extends StatelessWidget {
  const DefaultProfilePicture({super.key, required this.size});

  static const asset = AssetImage(
    'assets/images/placeholder_profile_picture.jpg',
  );
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.secondaryContainer,
          image: DecorationImage(
            image: asset,
            fit: BoxFit.cover,
            colorFilter: scheme.illustrationFilter,
          ),
        ),
      ),
    );
  }
}
