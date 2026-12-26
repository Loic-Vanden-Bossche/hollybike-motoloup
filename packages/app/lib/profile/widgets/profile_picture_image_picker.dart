import 'dart:io';

import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/image/widgets/image_picker/profile_crop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

class ProfilePictureImagePickerModal extends StatefulWidget {
  const ProfilePictureImagePickerModal({
    super.key,
    required this.onImageSelected,
  });
  final ValueChanged<File> onImageSelected;

  @override
  State<ProfilePictureImagePickerModal> createState() =>
      _ProfilePictureImagePickerModalState();
}

class _ProfilePictureImagePickerModalState
    extends State<ProfilePictureImagePickerModal> {
  final _crop = GlobalKey<ProfileCropState>();

  @override
  Widget build(BuildContext context) => ImagePickerModal(
    purpose: PhotoPurpose.profile,
    cropKey: _crop,
    onSubmit: (_) async {
      final png = await _crop.currentState!.png();
      final file = File(
        path.join(
          Directory.systemTemp.path,
          'hollybike_temp_profile_picture_${DateTime.now().microsecondsSinceEpoch}.png',
        ),
      );
      await file.writeAsBytes(png);
      if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
      widget.onImageSelected(file);
      Navigator.pop(context);
    },
  );
}
