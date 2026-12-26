import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

class ProfileCrop extends StatefulWidget {
  const ProfileCrop({super.key, required this.image});

  final ImageProvider image;

  @override
  State<ProfileCrop> createState() => ProfileCropState();
}

class ProfileCropState extends State<ProfileCrop> {
  // Keep the viewport and the export in the same coordinates on every screen.
  static const _side = 256.0;
  final _transform = TransformationController();
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _frame;
  Size _size = Size.zero;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(ProfileCrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.image != oldWidget.image) _resolve();
  }

  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    _unsubscribe();
    _stream = stream;
    _frame?.dispose();
    _frame = null;
    _failed = false;
    final listener = ImageStreamListener(
      (frame, _) {
        if (!mounted || stream != _stream) {
          frame.dispose();
          return;
        }
        // Use the first frame for both preview and export, even for animations.
        _unsubscribe();
        setState(() {
          _frame = frame;
          final image = frame.image;
          final scale = _side / math.min(image.width, image.height);
          _size = Size(image.width * scale, image.height * scale);
          _center();
        });
      },
      onError: (Object error, StackTrace? stack) {
        if (!mounted || stream != _stream) return;
        _unsubscribe();
        setState(() => _failed = true);
      },
    );
    _listener = listener;
    stream.addListener(listener);
  }

  void _unsubscribe() {
    if (_listener case final listener?) {
      _stream!.removeListener(listener);
      _listener = null;
    }
  }

  @override
  void dispose() {
    _unsubscribe();
    _frame?.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _center() {
    _transform.value = Matrix4.translationValues(
      (_side - _size.width) / 2,
      (_side - _size.height) / 2,
      0,
    );
  }

  Future<Uint8List> png() async {
    final image = _frame?.image;
    if (image == null) throw const FormatException('Photo indisponible.');
    try {
      final recorder = ui.PictureRecorder();
      final viewport = Offset.zero & const Size.square(_side);
      ui.Canvas(recorder)
        ..clipPath(ui.Path()..addOval(viewport))
        ..transform(_transform.value.storage)
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Offset.zero & _size,
          ui.Paint()..filterQuality = ui.FilterQuality.medium,
        );
      final picture = recorder.endRecording();
      final ui.Image result;
      try {
        result = await picture.toImage(_side.toInt(), _side.toInt());
      } finally {
        picture.dispose();
      }
      try {
        final bytes = await result.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw const FormatException();
        return Uint8List.sublistView(bytes);
      } finally {
        result.dispose();
      }
    } catch (_) {
      throw const FormatException('Impossible de recadrer la photo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _frame?.image;
    if (_failed) {
      return const Icon(
        Icons.broken_image_outlined,
        semanticLabel: 'Photo illisible',
      );
    }
    if (image == null) return const Center(child: CircularProgressIndicator());
    return ClipOval(
      child: FittedBox(
        child: SizedBox.square(
          dimension: _side,
          child: GestureDetector(
            onDoubleTap: _center,
            child: InteractiveViewer(
              key: ObjectKey(image),
              transformationController: _transform,
              constrained: false,
              minScale: 1,
              maxScale: 4,
              child: RawImage(
                image: image,
                width: _size.width,
                height: _size.height,
                fit: BoxFit.fill,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
