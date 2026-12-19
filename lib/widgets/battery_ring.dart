import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../profiles/device_profile.dart';
import '../theme.dart';
import 'glyphs.dart';

/// One ring of the iOS Batteries widget: track, charge arc, and in the middle the device's
/// own product image from its profile, or a drawn glyph when the profile has none.
class BatteryRing extends StatelessWidget {
  const BatteryRing({
    super.key,
    required this.level,
    required this.glyph,
    this.image,
    this.size = 64,
  });

  /// 0–100, or null when unknown.
  final int? level;
  final Glyph glyph;
  final ImageProvider? image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final low = level != null && level! < 20;
    final fallback = glyph == Glyph.headphones
        ? Icon(
            MdIcons.headphones,
            size: size * 0.46,
            color: level == null
                ? Palette.text3(context)
                : Palette.text(context),
          )
        : GlyphIcon(
            glyph,
            size: size * 0.54,
            color: level == null
                ? Palette.text3(context)
                : Palette.text(context),
          );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: (level ?? 0) / 100),
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.22, 1, 0.36, 1),
            builder: (context, v, _) => CustomPaint(
              size: Size.square(size),
              painter: _RingPainter(
                value: v,
                track: Palette.fill(context),
                arc: low ? Palette.red(context) : Palette.green(context),
              ),
            ),
          ),
          if (image != null)
            Opacity(
              opacity: level == null ? 0.45 : 1,
              child: SizedBox.square(
                dimension: size * 0.64,
                child: Image(
                  image: image!,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => fallback,
                ),
              ),
            )
          else
            fallback,
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.track, required this.arc});
  final double value;
  final Color track, arc;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final r = size.width / 2 - stroke / 2;
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawCircle(c, r, p);
    if (value > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * value.clamp(0, 1),
        false,
        p
          ..color = arc
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.value != value || o.track != track || o.arc != arc;
}

/// Ring with its percentage and label underneath.
class BatteryItem extends StatelessWidget {
  const BatteryItem({
    super.key,
    required this.label,
    required this.glyph,
    required this.level,
    this.image,
    this.ringSize = 64,
  });
  final String label;
  final Glyph glyph;
  final int? level;
  final ImageProvider? image;
  final double ringSize;

  @override
  Widget build(BuildContext context) {
    final low = level != null && level! < 20;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BatteryRing(level: level, glyph: glyph, image: image, size: ringSize),
        const SizedBox(height: 12),
        Text(
          level == null ? '—' : '$level%',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            fontFeatures: tabular,
            color: low ? Palette.red(context) : Palette.text(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 13, color: Palette.text2(context)),
        ),
      ],
    );
  }
}

/// The battery row used by the app and the popup: left, right and case for earbuds, or one
/// ring for headphones, each showing the model's product image when its profile has one.
class BatteryRow extends StatelessWidget {
  const BatteryRow({
    super.key,
    required this.profile,
    required this.left,
    required this.right,
    required this.box,
    required this.single,
    this.ringSize = 64,
  });

  final DeviceProfile? profile;
  final int? left, right, box, single;
  final double ringSize;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final singleOnly = p != null
        ? p.isSingle
        : (single != null && left == null && right == null);
    if (singleOnly) {
      return Center(
        child: BatteryItem(
          label: 'Headphones',
          glyph: Glyph.headphones,
          level: single,
          image: p?.imageFor('single'),
          ringSize: ringSize + 8,
        ),
      );
    }
    Widget item(String label, Glyph g, int? level, String slot) => Expanded(
      child: BatteryItem(
        label: label,
        glyph: g,
        level: level,
        image: p?.imageFor(slot),
        ringSize: ringSize,
      ),
    );
    return Row(
      children: [
        item('Left', Glyph.budLeft, left, 'left'),
        item('Right', Glyph.budRight, right, 'right'),
        item('Case', Glyph.budCase, box, 'case'),
      ],
    );
  }
}
