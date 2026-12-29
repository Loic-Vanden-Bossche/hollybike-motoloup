import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

class QrPainter extends CustomPainter {
  final String code;
  QrPainter(this.code);

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = QrImage(
      QrCode.fromData(data: code, errorCorrectLevel: QrErrorCorrectLevel.M),
    );
    // Keep four quiet modules and crisp integer edges on every screen.
    final width = (size.shortestSide / (matrix.moduleCount + 8))
        .floorToDouble();
    final offset = ((size.shortestSide - width * matrix.moduleCount) / 2)
        .floorToDouble();
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (var r = 0; r < matrix.moduleCount; r++) {
      for (var c = 0; c < matrix.moduleCount; c++) {
        if (matrix.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(offset + c * width, offset + r * width, width, width),
            black,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(QrPainter oldDelegate) => oldDelegate.code != code;
}
