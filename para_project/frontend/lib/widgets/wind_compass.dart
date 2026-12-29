import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/utils.dart';

/// The orange tip marks the direction the wind comes from, measured from north.
class WindCompass extends StatelessWidget {
  const WindCompass({super.key, required this.direction, this.size = 104});
  final double? direction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final angle = direction;
    return Semantics(
      label: angle == null ? '풍향 정보 없음' : '바람이 불어오는 방향 ${formatHeading(angle)}',
      child: SizedBox.square(
          dimension: size, child: CustomPaint(painter: _Dial(angle))),
    );
  }
}

class _Dial extends CustomPainter {
  const _Dial(this.direction);
  final double? direction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 112);
    final paint = Paint()..strokeCap = StrokeCap.round;
    void circle(double r, Color c) =>
        canvas.drawCircle(Offset.zero, r, paint..color = c);
    circle(56, const Color(0xffedf6f4));
    circle(34, Colors.white);
    canvas.save();
    for (var i = 0; i < 36; i++) {
      final major = i % 9 == 0;
      canvas.drawLine(
          Offset(0, major ? -30 : -35),
          const Offset(0, -39),
          paint
            ..color = major ? const Color(0xff627d7d) : const Color(0xffa1bdbb)
            ..strokeWidth = major ? 1.6 : 1);
      canvas.rotate(math.pi / 18);
    }
    canvas.restore();
    for (final entry in const {
      '북': Offset(0, -47),
      '동': Offset(47, 0),
      '남': Offset(0, 47),
      '서': Offset(-47, 0)
    }.entries) {
      final text = TextPainter(
          text: TextSpan(
              text: entry.key,
              style: TextStyle(
                  color: entry.key == '북'
                      ? const Color(0xff006d65)
                      : const Color(0xff50696f),
                  fontSize: 10,
                  fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      text.paint(canvas, entry.value - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
    if (direction != null) {
      canvas.rotate(direction! * math.pi / 180);
      final tip = Path()
        ..moveTo(0, -34)
        ..lineTo(6, 0)
        ..lineTo(-6, 0)
        ..close();
      canvas.drawPath(tip, paint..color = const Color(0xfff97043));
      canvas.rotate(math.pi);
      canvas.drawPath(tip, paint..color = const Color(0xff85a6a6));
      circle(6.5, const Color(0xff0f2d34));
      circle(3, Colors.white);
    } else {
      canvas.drawLine(
          const Offset(-7, 0),
          const Offset(7, 0),
          paint
            ..color = Colors.blueGrey
            ..strokeWidth = 2);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Dial oldDelegate) => direction != oldDelegate.direction;
}
