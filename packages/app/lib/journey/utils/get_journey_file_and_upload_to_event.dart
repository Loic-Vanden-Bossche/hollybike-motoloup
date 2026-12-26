import 'dart:io';

import 'package:file_picker/file_picker.dart';

Future<File?> getJourneyFile() async {
  final result = await FilePicker.pickFile(type: FileType.any);
  if (result == null) return null;
  final path = result.path;
  if (path == null) throw const FileSystemException('Fichier inaccessible');
  return File(path);
}
