import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

/// Earbud-specific glyphs that cupertino_icons does not include.
/// Drawn in a 24-unit box with round caps, matching the SF Symbols weight.
enum Glyph {
  budLeft,
  budRight,
  budCase,
  ancOff,
  ancAdaptive,
  ancTransparency,
  ancOn,
  headphones, // drawn as a font icon by BatteryRing
}

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 24, required this.color});
  final Glyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: GlyphPainter(glyph, color));
}

class GlyphPainter extends CustomPainter {
  GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    canvas.save();
    canvas.scale(u);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.8;
    switch (glyph) {
      case Glyph.budLeft:
        _bud(canvas, p, 11, false);
      case Glyph.budRight:
        _bud(canvas, p, 13, true);
      case Glyph.budCase:
        canvas.drawRRect(
          RRect.fromLTRBR(3.5, 7, 20.5, 18.5, const Radius.circular(5.5)),
          p,
        );
        canvas.drawLine(
          const Offset(4, 11),
          const Offset(20, 11),
          p..strokeWidth = 1.4,
        );
      case Glyph.ancOff:
        _person(canvas, p);
      case Glyph.ancTransparency:
        _person(canvas, p);
        _waves(canvas, p, 7.5);
        _waves(canvas, p, 10.5);
      case Glyph.ancAdaptive:
        _person(canvas, p);
        _waves(canvas, p, 7.5);
        _dottedWaves(canvas, p, 10.5);
      case Glyph.headphones:
        break; // BatteryRing shows MdIcons.headphones instead
      case Glyph.ancOn:
        _person(canvas, p);
        canvas.drawCircle(const Offset(12, 12), 10.2, p..strokeWidth = 2.4);
    }
    canvas.restore();
  }

  /// One earbud: round head with the stem hanging on the outer side.
  void _bud(Canvas c, Paint p, double cx, bool mirror) {
    c.save();
    c.translate(cx, 12);
    c.scale(mirror ? -1 : 1, 1);
    c.drawCircle(const Offset(0, -4), 4.2, p);
    c.drawLine(
      const Offset(2.6, -1.2),
      const Offset(2.6, 7.2),
      Paint()
        ..color = p.color
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.4,
    );
    c.restore();
  }

  void _person(Canvas c, Paint p) {
    c.drawCircle(const Offset(12, 8.2), 2.7, p);
    c.drawArc(
      const Rect.fromLTRB(7, 12.8, 17, 22.8),
      math.pi,
      math.pi,
      false,
      p,
    );
  }

  void _waves(Canvas c, Paint p, double r) {
    final o = Rect.fromCircle(center: const Offset(12, 12), radius: r);
    const sweep = math.pi / 3;
    c.drawArc(o, math.pi * 5 / 6, sweep, false, p);
    c.drawArc(o, -math.pi / 6, sweep, false, p);
  }

  void _dottedWaves(Canvas c, Paint p, double r) {
    final dot = Paint()..color = p.color;
    for (final base in [math.pi * 5 / 6, -math.pi / 6]) {
      for (var i = 0; i <= 4; i++) {
        final a = base + (math.pi / 3) * i / 4;
        c.drawCircle(
          Offset(12 + r * math.cos(a), 12 + r * math.sin(a)),
          0.9,
          dot,
        );
      }
    }
  }

  @override
  bool shouldRepaint(GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}
