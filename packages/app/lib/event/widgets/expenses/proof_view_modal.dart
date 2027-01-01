/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:hollybike/theme/holly_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';

class ProofViewModal extends StatelessWidget {
  final int expenseId;
  final String proof;

  const ProofViewModal({
    super.key,
    required this.expenseId,
    required this.proof,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            PhotoView(
              backgroundDecoration: BoxDecoration(color: colors.photoBackdrop),
              initialScale: PhotoViewComputedScale.contained,
              imageProvider: NetworkImage(proof),
              loadingBuilder: (context, event) {
                return Center(
                  child: CircularProgressIndicator(color: colors.photoInk),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  color: colors.photoBackdrop,
                  child: Center(
                    child: Text(
                      'Une erreur est survenue lors du chargement de l\'image',
                      style: TextStyle(color: colors.photoInk),
                    ),
                  ),
                );
              },
              maxScale: PhotoViewComputedScale.covered * 2.0,
              minScale: PhotoViewComputedScale.contained,
            ),
            Positioned(
              top: 16,
              right: 16,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: colors.photoBackdrop.withAlpha(220),
                ),
                icon: Icon(Icons.close, color: colors.photoInk),
                onPressed: () {
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
