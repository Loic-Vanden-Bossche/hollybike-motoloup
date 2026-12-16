/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:hollybike/image/utils/image_picker/img.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import 'image_picker_button_container.dart';

class ImagePickerCameraButton extends StatelessWidget {
  final ImagePicker imagePicker = ImagePicker();
  final void Function(Img) onImageSelected;

  ImagePickerCameraButton({super.key, required this.onImageSelected});

  @override
  Widget build(BuildContext context) {
    return ImagePickerButtonContainer(
      onTap: () => _onCameraTap(context),
      icon: const Icon(Icons.camera_alt),
      label: "Prendre une photo",
    );
  }

  Future<void> _onCameraTap(BuildContext context) async {
    // Android delegates capture to the user's camera app.
    final XFile? image;
    try {
      image = await imagePicker.pickImage(source: ImageSource.camera);
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Appareil photo indisponible.")),
        );
      }
      return;
    }

    if (image != null) {
      final img = Img.fromFile(File(image.path));

      onImageSelected(img);
    }
  }
}
