import 'package:flutter/material.dart';

/// A little line drawing of each camera, so the row of cameras reads at a
/// glance. Drawn here, in the ink of whatever cell it sits in.
class CameraGlyph extends StatelessWidget {
  const new(this.lookId, {this.width = 34, super.key});

  final String lookId;
  final double width;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? const Color(0xFF111111);
    return CustomPaint(
      size: Size(width, width * 24 / 34),
      painter: _GlyphPainter(lookId, color),
    );
  }
}

/// Everything is drawn on a 34 x 24 grid.
class _GlyphPainter extends CustomPainter {
  const new(this.id, this.color);

  final String id;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 34, size.height / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = color;

    void box(double l, double t, double r, double b, [double radius = 1.5]) {
      canvas.drawRRect(
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius)),
        line,
      );
    }

    void block(double l, double t, double r, double b, [double radius = 0.6]) {
      canvas.drawRRect(
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius)),
        solid,
      );
    }

    void ring(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, line);
    void dot(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, solid);
    void stroke(double a, double b, double c, double d) =>
        canvas.drawLine(Offset(a, b), Offset(c, d), line);

    switch (id) {
      case 'disposable':
        // Cardboard sleeve, thumb wheel, a band round the middle.
        box(3, 5, 31, 21, 1);
        block(25, 2.6, 30, 5);
        ring(17, 13, 4.2);
        dot(17, 13, 1.4);
        block(24.5, 8, 28.5, 11.5);
        stroke(3, 17.5, 10.5, 17.5);
        stroke(23.5, 17.5, 31, 17.5);
      case 'instant':
        // Wide-hipped body with a print on its way out.
        final body = Path()
          ..moveTo(8, 2.5)
          ..lineTo(26, 2.5)
          ..lineTo(30, 14.5)
          ..lineTo(4, 14.5)
          ..close();
        canvas.drawPath(body, line);
        ring(17, 8.4, 3.6);
        dot(24, 5.8, 1.1);
        canvas.drawPath(
          Path()
            ..moveTo(9, 14.5)
            ..lineTo(9, 22)
            ..lineTo(25, 22)
            ..lineTo(25, 14.5),
          line,
        );
        block(11.5, 14.5, 22.5, 19);
      case 'point_and_shoot_35':
        // Soft-cornered compact, lens barrel in the middle.
        box(2.5, 5, 31.5, 20.5, 5);
        ring(17, 13, 5.4);
        ring(17, 13, 2.2);
        block(24.5, 7.5, 28.8, 10, 1.2);
        box(6, 7.5, 9.6, 10, 1);
      case 'cine_800' || 'mono_400':
        // Prism hump and a big lens.
        canvas.drawPath(
          Path()
            ..moveTo(3, 7)
            ..lineTo(11.5, 7)
            ..lineTo(13.5, 2.5)
            ..lineTo(20.5, 2.5)
            ..lineTo(22.5, 7)
            ..lineTo(31, 7)
            ..lineTo(31, 21)
            ..lineTo(3, 21)
            ..close(),
          line,
        );
        ring(17, 13.8, 5.2);
        dot(17, 13.8, 2);
        dot(26.8, 10.6, 1);
      case 'video_vhs':
        // The one that sat on a shoulder.
        box(10, 7, 31, 17.5, 1);
        box(3, 9.5, 10, 15, 1);
        stroke(13, 4, 25, 4);
        stroke(13, 4, 13, 7);
        stroke(25, 4, 25, 7);
        block(20, 10, 28, 14.5);
        stroke(24, 17.5, 26, 21.5);
        stroke(26, 21.5, 31, 21.5);
      case 'video_hi8' || 'video_minidv':
        // Palm-size, screen folded out.
        box(9, 5, 24, 17, 2.5);
        box(4, 7.5, 9, 14, 1);
        box(24, 8, 32, 18.5, 1);
        block(26, 10, 30, 16.4);
        dot(14, 11, id == 'video_hi8' ? 2 : 1.2);
        stroke(11, 21, 21, 21);
      case 'video_super8':
        // Pistol grip.
        box(9, 3, 28, 13.5);
        box(3.5, 5.5, 9, 11, 1);
        ring(22, 8.2, 2.6);
        dot(14, 8.2, 1.2);
        canvas.drawPath(
          Path()
            ..moveTo(18, 13.5)
            ..lineTo(16.5, 22)
            ..lineTo(22, 22)
            ..lineTo(23.5, 13.5),
          line,
        );
      case 'video_flip':
        // A slab with one red button.
        box(11, 1.5, 23, 22.5);
        block(13.5, 4.5, 20.5, 11);
        ring(17, 16.4, 2.6);
      case 'video_webcam':
        ring(17, 9.5, 7);
        ring(17, 9.5, 2.8);
        stroke(17, 16.5, 17, 20);
        stroke(10.5, 21.8, 23.5, 21.8);
      default:
        // The pocket digicam: lens to one side, slab flash.
        box(3, 4.5, 31, 20.5, 2.5);
        ring(20, 12.8, 5);
        dot(20, 12.8, 2);
        block(7, 7.5, 12.5, 10);
        block(24.5, 2.6, 28, 4.6);
        dot(28, 8, 0.9);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.id != id || old.color != color;
}
