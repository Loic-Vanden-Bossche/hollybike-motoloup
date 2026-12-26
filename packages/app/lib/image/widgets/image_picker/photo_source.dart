import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

enum PhotoPurpose {
  profile(
    'Photo de profil',
    'Choisissez une photo, puis ajustez le cadrage.',
    'Utiliser cette photo',
  ),
  memories(
    'Photos de la sortie',
    'Vous pouvez choisir plusieurs photos et vérifier la sélection avant l’envoi.',
    '',
  ),
  cover(
    'Couverture de la sortie',
    'Une photo horizontale convient mieux à la couverture.',
    'Utiliser en couverture',
  ),
  receipt(
    'Justificatif de dépense',
    'Vérifiez que la date et le montant sont lisibles.',
    'Joindre le justificatif',
  ),
  ride(
    'Photo de la balade',
    'Cette photo reste sur votre téléphone.',
    'Ajouter à la balade',
  ),
  bike(
    'Photo de la moto',
    'Photo privée, sans données de localisation.',
    'Utiliser cette photo',
  ),
  service(
    'Facture d’entretien',
    'Cadrez le document en entier pour le garder lisible.',
    'Joindre la photo',
  ),
  place(
    'Photo du lieu',
    'La photo sera visible par le club une fois la fiche publiée.',
    'Utiliser cette photo',
  ),
  club(
    'Image du club',
    'Choisissez une image à recadrer pour le club.',
    'Recadrer l’image',
  );

  const PhotoPurpose(this.title, this.hint, this.action);
  final String title;
  final String hint;
  final String action;

  bool get multiple => this == memories;
  bool get upload => this == memories || this == cover || this == receipt;
  bool get document => this == receipt || this == service;
}

const _gallery = MethodChannel('com.hollybike/media_picker');

// Android copies a gallery item to a new temporary path on each visit.
// Compare only same-size files, streaming their contents off the UI isolate.
Future<List<File>> additionalPhotos(
  Map<String, File> selected,
  List<File> picked,
) async {
  final candidates = {
    for (final file in picked)
      if (!selected.containsKey(file.path)) file.path: file,
  };
  if (candidates.isEmpty || selected.isEmpty) return candidates.values.toList();
  final paths = candidates.keys.toSet();
  final previous = selected.keys.toList();
  final added = await Isolate.run(() async {
    final sizes = <int, List<String>>{};
    for (final path in [...previous, ...paths]) {
      final file = File(path);
      if (!file.existsSync()) {
        paths.remove(path);
        continue;
      }
      (sizes[file.lengthSync()] ??= []).add(path);
    }
    for (final group in sizes.values) {
      if (group.length < 2 || !group.any(paths.contains)) continue;
      final seen = <Digest>{};
      for (final path in group) {
        final digest = await sha256.bind(File(path).openRead()).single;
        if (!seen.add(digest)) paths.remove(path);
      }
    }
    return paths;
  });
  return [for (final path in added) candidates[path]!];
}

Future<List<File>> choosePhotos(
  ImageSource source,
  PhotoPurpose purpose, {
  double? maxDimension,
}) async {
  // Keep the originals until the user confirms the metadata setting.
  if (source == ImageSource.gallery &&
      Platform.isAndroid &&
      (purpose.upload || purpose == PhotoPurpose.profile)) {
    final results = await _gallery.invokeListMethod<Object?>(
      'pickGalleryImages',
      {'multiple': purpose.multiple},
    );
    return [
      for (final item in results ?? const [])
        if (item case {'path': final String path} when path.isNotEmpty)
          File(path),
    ];
  }
  final picker = ImagePicker();
  if (source == ImageSource.gallery && purpose.multiple) {
    final images = await picker.pickMultiImage();
    return [for (final image in images) File(image.path)];
  }
  final image = await picker.pickImage(
    source: source,
    requestFullMetadata: purpose.multiple,
    maxWidth: maxDimension,
    maxHeight: maxDimension,
  );
  return [if (image != null) File(image.path)];
}
