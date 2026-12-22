import 'package:flutter/material.dart';
import 'house_style.dart';

/// A small, locally drawn chef; no guest photo, network asset or motion loop.
class FriendsHostAvatar extends StatelessWidget {
  const FriendsHostAvatar({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _Chef()),
  );
}

class _Chef extends CustomPainter {
  const _Chef();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    Paint fill(Color color) => Paint()..color = color;
    final ink = fill(houseIvory);
    canvas.drawCircle(const Offset(32, 32), 32, fill(houseSelection));
    canvas.drawOval(const Rect.fromLTWH(12, 43, 40, 21), fill(houseBrick));
    canvas.drawOval(
      const Rect.fromLTWH(16, 18, 32, 35),
      fill(const Color(0xffedb381)),
    );
    final hat = fill(houseWhite);
    for (final point in [
      const Offset(21, 18),
      const Offset(32, 13),
      const Offset(43, 18),
    ]) {
      canvas.drawCircle(point, 8, hat);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(18, 18, 28, 10),
        const Radius.circular(3),
      ),
      hat,
    );
    for (final x in [25.0, 39.0]) {
      canvas.drawCircle(Offset(x, 34), 1.9, ink);
    }
    canvas.drawPath(
      Path()
        ..moveTo(26, 41)
        ..quadraticBezierTo(32, 47, 38, 41),
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Chef oldDelegate) => false;
}
