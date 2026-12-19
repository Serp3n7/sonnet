import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme.dart';
import 'liquid_lens.dart';

/// Turns the liquid glass effect on or off for everything below it. Off draws solid surfaces
/// with no blur, for Android 12 and older (on by default only from Android 13) or by choice.
class GlassScope extends InheritedNotifier<ValueNotifier<bool>> {
  const GlassScope({
    super.key,
    required ValueNotifier<bool> super.notifier,
    required super.child,
  });

  static bool enabled(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<GlassScope>()
          ?.notifier
          ?.value ??
      true;
}

bool _dark(BuildContext c) => CupertinoTheme.brightnessOf(c) == Brightness.dark;

/// Ambient backdrop the glass refracts: soft light fields, like a lit desk
/// seen through frosted glass. Quiet enough to sit behind content.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    if (!GlassScope.enabled(context)) {
      // Solid mode: a plain grouped background, nothing for a blur to sample.
      return ColoredBox(color: Palette.bg(context), child: child);
    }
    final base = dark ? const Color(0xFF05070C) : const Color(0xFFEDF0F6);
    final a = dark ? const Color(0xFF15305A) : const Color(0xFFBFD6FF);
    final b = dark ? const Color(0xFF0E3A40) : const Color(0xFFFFDCC2);
    final c = dark ? const Color(0xFF2A2140) : const Color(0xFFD9F0E6);
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: base)),
        Positioned.fill(
          child: CustomPaint(painter: _FieldsPainter([a, b, c], dark)),
        ),
        // One shared backdrop capture for every Glass blur on the page (Impeller optimisation).
        Positioned.fill(child: BackdropGroup(child: child)),
      ],
    );
  }
}

class _FieldsPainter extends CustomPainter {
  _FieldsPainter(this.colors, this.dark);
  final List<Color> colors;
  final bool dark;

  @override
  void paint(Canvas canvas, Size s) {
    void field(Offset c, double r, Color col, double alpha) {
      final p = Paint()
        ..shader = ui.Gradient.radial(c, r, [
          col.withValues(alpha: alpha),
          col.withValues(alpha: 0),
        ]);
      canvas.drawCircle(c, r, p);
    }

    final w = s.width, h = s.height;
    field(Offset(w * 0.05, h * 0.08), w * 0.95, colors[0], dark ? 0.9 : 0.95);
    field(Offset(w * 1.0, h * 0.45), w * 0.85, colors[1], dark ? 0.7 : 0.9);
    field(Offset(w * 0.2, h * 0.95), w * 0.9, colors[2], dark ? 0.6 : 0.85);

    // Light pools with defined edges. Glass can only show itself by bending what is behind
    // it: over a smooth gradient refraction is invisible, so these edges cross the cards and
    // the tab bar, and slide under them as the page scrolls.
    void pool(Offset c, double r, Color col) {
      final p = Paint()
        ..color = col
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
      canvas.drawCircle(c, r, p);
      // A brighter rim on the pool's edge gives the lens a line to bend.
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Color.lerp(
            col,
            dark ? const Color(0xFFFFFFFF) : const Color(0xFFFFFFFF),
            0.35,
          )!.withValues(alpha: (col.a * 1.4).clamp(0, 1)),
      );
    }

    final blue = dark ? const Color(0x663D7BE6) : const Color(0x5C7FB2FF);
    final amber = dark ? const Color(0x4DF5A524) : const Color(0x66FFC46B);
    final mint = dark ? const Color(0x4D1FA391) : const Color(0x5C8FDDC4);
    pool(Offset(w * 0.94, h * 0.34), w * 0.36, blue);
    pool(Offset(w * 0.06, h * 0.63), w * 0.32, amber);
    pool(Offset(w * 0.74, h * 0.90), w * 0.28, mint);
  }

  @override
  bool shouldRepaint(_FieldsPainter o) => o.dark != dark;
}

/// Liquid glass surface: backdrop blur and saturation, a translucent fill,
/// a specular top sheen and a light-catching rim.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.blur = 28,
    this.lensBlur = 6,
    this.shape = BoxShape.rectangle,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final double blur;

  /// Blur under the lens: lighter than the frosted fallback, so refraction stays visible.
  final double lensBlur;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    final border = shape == BoxShape.circle
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    if (!GlassScope.enabled(context)) return _solid(context, border, dark);
    // With refraction the glass stays clear (light tint) so the bending shows; the frosted
    // fallback needs a denser tint to read as a surface at all.
    final lens = LiquidLens.available && blur > 0;
    final fill =
        tint ??
        (lens
            ? (dark ? const Color(0x14FFFFFF) : const Color(0x4DFFFFFF))
            : (dark ? const Color(0x1FFFFFFF) : const Color(0x8CFFFFFF)));

    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: border,
        shadows: [
          BoxShadow(
            color: Color(dark ? 0x59000000 : 0x14203050),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: border),
        child: _blurred(
          context,
          CustomPaint(
            foregroundPainter: _RimPainter(border: border, dark: dark),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: border,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(
                      Color(
                        dark ? 0x0FFFFFFF : (lens ? 0x26FFFFFF : 0x40FFFFFF),
                      ),
                      fill,
                    ),
                    fill,
                  ],
                  stops: const [0, 0.45],
                ),
              ),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }

  /// Glass off: an opaque surface with a hairline edge and a soft shadow, no blur pass.
  Widget _solid(BuildContext context, ShapeBorder border, bool dark) {
    final color = tint != null
        ? Color.alphaBlend(tint!, Palette.card(context)).withValues(alpha: 1)
        : (shape == BoxShape.circle
              ? Palette.fill(context)
              : Palette.card(context));
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: border is RoundedRectangleBorder
            ? border.copyWith(
                side: BorderSide(color: _hairline(context), width: 0.5),
              )
            : CircleBorder(
                side: BorderSide(color: _hairline(context), width: 0.5),
              ),
        shadows: [
          BoxShadow(
            color: Color(dark ? 0x40000000 : 0x0F203050),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: border),
        child: Padding(padding: padding, child: child),
      ),
    );
  }

  /// Blur and saturate what is behind. Small glass (blur 0) skips the pass entirely;
  /// inside a [BackdropGroup] all blurs share one capture of the backdrop.
  Widget _blurred(BuildContext context, Widget child) {
    if (blur <= 0) return child;
    if (LiquidLens.available) {
      // Liquid glass: light blur and vibrancy, then the edges refract what is behind them.
      return LensBackdrop(
        radius: shape == BoxShape.circle ? 1e4 : radius,
        blur: lensBlur,
        saturation: 1.5,
        child: child,
      );
    }
    final filter = ui.ImageFilter.compose(
      outer: ui.ColorFilter.matrix(_saturate(1.6)),
      inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    );
    return BackdropGroup.of(context) != null
        ? BackdropFilter.grouped(filter: filter, child: child)
        : BackdropFilter(filter: filter, child: child);
  }

  static List<double> _saturate(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    final i = 1 - s;
    return [
      r * i + s,
      g * i,
      b * i,
      0,
      0,
      r * i,
      g * i + s,
      b * i,
      0,
      0,
      r * i,
      g * i,
      b * i + s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }
}

/// Rim light: bright along the top-left edge, fading around the shape,
/// with a faint inner line at the bottom where light exits the glass.
class _RimPainter extends CustomPainter {
  _RimPainter({required this.border, required this.dark});
  final ShapeBorder border;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = border.getOuterPath(rect.deflate(0.5));
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [Color(0x66FFFFFF), Color(0x0FFFFFFF), Color(0x29FFFFFF)]
            : const [Color(0xF2FFFFFF), Color(0x40FFFFFF), Color(0x99FFFFFF)],
        stops: const [0, 0.55, 1],
      ).createShader(rect);
    canvas.drawPath(path, rim);
  }

  @override
  bool shouldRepaint(_RimPainter o) => o.dark != dark || o.border != border;
}

/// Section: small header above one glass card of rows, iOS grouped style.
class GlassSection extends StatelessWidget {
  const GlassSection({
    super.key,
    this.header,
    this.trailing,
    this.footer,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final String? header;
  final String? trailing;
  final String? footer;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final meta = TextStyle(fontSize: 13, color: Palette.text2(context));
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i < children.length - 1 && children[i] is GlassRow) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(left: 60),
            child: Container(height: 0.5, color: _hairline(context)),
          ),
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(child: Text(header!, style: meta)),
                  if (trailing != null) Text(trailing!, style: meta),
                ],
              ),
            ),
          Glass(
            padding: padding,
            child: Column(children: rows),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(footer!, style: meta.copyWith(height: 1.35)),
            ),
        ],
      ),
    );
  }
}

Color _hairline(BuildContext c) =>
    _dark(c) ? const Color(0x24FFFFFF) : const Color(0x1F3C3C43);

/// Row inside a glass section: icon tile, title, optional subtitle and trailing widget.
class GlassRow extends StatelessWidget {
  const GlassRow({
    super.key,
    this.icon,
    this.tile,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.chevron = false,
  });

  final IconData? icon;
  final Color? tile;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    Widget? lead = leading;
    if (lead == null && icon != null) {
      lead = Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: tile ?? Palette.blue(context),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: CupertinoColors.white),
      );
    }
    return _Pressable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              if (lead != null) SizedBox(width: 30, child: Center(child: lead)),
              if (lead != null) const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        color: titleColor ?? Palette.text(context),
                        fontWeight: subtitle != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 13,
                          color: Palette.text2(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
              if (chevron)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    MdIcons.next,
                    size: 16,
                    color: Palette.text3(context),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Press feedback: a brief tint, no bounce.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => down = true),
      onTapCancel: () => setState(() => down = false),
      onTapUp: (_) => setState(() => down = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: down ? const Color(0x14808080) : const Color(0x00000000),
        child: widget.child,
      ),
    );
  }
}

/// Floating glass tab bar with a liquid selection lens that slides between tabs.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<(IconData, String)> items;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    return Glass(
      radius: 32,
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: 56,
        width: 92.0 * items.length,
        child: Stack(
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 380),
              curve: const Cubic(0.22, 1, 0.36, 1),
              alignment: Alignment(
                items.length == 1 ? 0 : -1 + 2 * index / (items.length - 1),
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / items.length,
                heightFactor: 1,
                child: Glass(
                  radius: 28,
                  blur: 8,
                  tint: !GlassScope.enabled(context)
                      ? Palette.fill(context)
                      : (dark
                            ? const Color(0x24FFFFFF)
                            : const Color(0x66FFFFFF)),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: items[i].$2,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              items[i].$1,
                              size: 22,
                              color: i == index
                                  ? Palette.blue(context)
                                  : Palette.text(context),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].$2,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: i == index
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: i == index
                                    ? Palette.blue(context)
                                    : Palette.text(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Large-title page on the glass backdrop. Content scrolls under a frosted collapsed bar.
class GlassPage extends StatefulWidget {
  const GlassPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.leading,
  });
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> children;

  @override
  State<GlassPage> createState() => _GlassPageState();
}

/// Large-title page. The title bar is fully clear at rest (no tint, no blur pass, so no band
/// or edge behind the large title) and turns into frosted glass only once content has
/// scrolled under it, like iOS.
class _GlassPageState extends State<GlassPage> {
  bool scrolledUnder = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    // The large title collapses over roughly its own height before content reaches the bar.
    final under = n.metrics.pixels > 52;
    if (under != scrolledUnder) setState(() => scrolledUnder = under);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final glass = GlassScope.enabled(context);
    final dark = _dark(context);
    final Color barColor;
    if (!scrolledUnder) {
      barColor = const Color(0x00000000);
    } else if (glass) {
      barColor = dark ? const Color(0x8C0B0D14) : const Color(0x99F2F3F8);
    } else {
      barColor = Palette.bg(context);
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: Text(widget.title),
            leading: widget.leading,
            backgroundColor: barColor,
            border: scrolledUnder
                ? Border(
                    bottom: BorderSide(color: _hairline(context), width: 0.5),
                  )
                : null,
            automaticBackgroundVisibility: false,
            enableBackgroundFilterBlur: glass && scrolledUnder,
          ),
          SliverList.list(
            children: [
              if (widget.subtitle == null) const SizedBox(height: 8),
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: Text(
                    widget.subtitle!,
                    style: TextStyle(
                      fontSize: 15,
                      color: Palette.text2(context),
                    ),
                  ),
                ),
              ...widget.children,
              const SizedBox(height: 120),
            ],
          ),
        ],
      ),
    );
  }
}
