/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/image/utils/image_picker/img.dart';

import 'image_picker_selected_image.dart';

class ImagePickerSelectedImagesList extends StatelessWidget {
  final List<Img> selectedImages;

  const ImagePickerSelectedImagesList({
    super.key,
    required this.selectedImages,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 100,
          child: ListView.separated(
            separatorBuilder: (BuildContext context, int index) {
              return const SizedBox(width: 8);
            },
            padding: const EdgeInsets.symmetric(horizontal: 8),
            scrollDirection: Axis.horizontal,
            itemCount: selectedImages.length,
            itemBuilder: (BuildContext context, int index) {
              return AspectRatio(
                aspectRatio: 1,
                child: ImagePickerSelectedImage(
                  child: selectedImages[index].image,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
