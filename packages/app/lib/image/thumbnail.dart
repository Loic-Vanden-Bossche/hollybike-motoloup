import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Decode only what BoxFit.cover needs in physical pixels. Giving the codec
/// just the width preserves the photo's aspect ratio, including after rotation.
int? thumbnailWidth({
  required int width,
  required int height,
  required Size box,
  required double pixelRatio,
}) {
  if (!box.isFinite || box.isEmpty) return null;
  final aspect = width > 0 && height > 0 ? width / height : 1.0;
  final pixels = math.max(box.width, box.height * aspect) * pixelRatio;
  // Share cache keys between nearby layouts and limit extreme panoramas.
  final target = ((pixels / 128).ceil() * 128).clamp(384, 2048);
  final bounded = math.min(target, math.max(1, (2048 * aspect).floor()));
  return width > 0 && bounded >= width ? null : bounded;
}
