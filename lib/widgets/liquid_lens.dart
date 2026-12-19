import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';

/// Liquid glass refraction: a fragment shader run as a backdrop image filter, so the content
/// behind a glass surface bends inward along its rounded edges (the "lip" of the glass).
///
/// Only Impeller supports shader image filters; elsewhere [available] is false and [Glass]
/// falls back to frosted blur.
class LiquidLens {
  LiquidLens._();
  static ui.FragmentProgram? _program;

  /// Draw the coordinate space instead of refracting (calibration only).
  static bool debug = false;

  static bool get available =>
      _program != null && ui.ImageFilter.isShaderFilterSupported;

  static Future<void> load() async {
    if (_program != null) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
    } catch (e) {
      debugPrint('Liquid glass shader unavailable: $e');
    }
  }

  static ui.FragmentShader? shader() => _program?.fragmentShader();
}

/// Backdrop filter that blurs, saturates and then refracts what is behind its child's bounds.
class LensBackdrop extends SingleChildRenderObjectWidget {
  const LensBackdrop({
    super.key,
    required this.radius,
    required this.blur,
    required this.saturation,
    this.refraction = 30,
    this.dispersion = 0.6,
    super.child,
  });

  /// Corner radius in logical pixels (half the size for circles).
  final double radius;
  final double blur;
  final double saturation;

  /// Edge band width and maximum displacement, in logical pixels.
  final double refraction;
  final double dispersion;

  @override
  RenderLensBackdrop createRenderObject(BuildContext context) =>
      RenderLensBackdrop(
        radius: radius,
        blur: blur,
        saturation: saturation,
        refraction: refraction,
        dispersion: dispersion,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        scroll: Scrollable.maybeOf(context)?.position,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLensBackdrop renderObject,
  ) {
    renderObject
      ..radius = radius
      ..blur = blur
      ..saturation = saturation
      ..refraction = refraction
      ..dispersion = dispersion
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..scroll = Scrollable.maybeOf(context)?.position;
  }
}

class RenderLensBackdrop extends RenderProxyBox {
  RenderLensBackdrop({
    required this._radius,
    required this._blur,
    required this._saturation,
    required this._refraction,
    required this._dispersion,
    required double devicePixelRatio,
    this._scroll,
  }) : _dpr = devicePixelRatio;

  /// List items scroll as cached layers without repainting; the lens needs its new screen
  /// position, so it repaints (cheaply: only its filter changes) whenever its scroll view moves.
  ScrollPosition? _scroll;
  set scroll(ScrollPosition? p) {
    if (identical(p, _scroll)) return;
    if (attached) _scroll?.removeListener(markNeedsPaint);
    _scroll = p;
    if (attached) _scroll?.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _scroll?.removeListener(markNeedsPaint);
    super.detach();
  }

  double _radius, _blur, _saturation, _refraction, _dispersion, _dpr;
  set radius(double v) {
    if (v != _radius) {
      _radius = v;
      markNeedsPaint();
    }
  }

  set blur(double v) {
    if (v != _blur) {
      _blur = v;
      markNeedsPaint();
    }
  }

  set saturation(double v) {
    if (v != _saturation) {
      _saturation = v;
      markNeedsPaint();
    }
  }

  set refraction(double v) {
    if (v != _refraction) {
      _refraction = v;
      markNeedsPaint();
    }
  }

  set dispersion(double v) {
    if (v != _dispersion) {
      _dispersion = v;
      markNeedsPaint();
    }
  }

  set devicePixelRatio(double v) {
    if (v != _dpr) {
      _dpr = v;
      markNeedsPaint();
    }
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  BackdropFilterLayer? get layer => super.layer as BackdropFilterLayer?;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      layer = null;
      return;
    }
    final shader = LiquidLens.shader();
    if (shader == null) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }

    // Glass rect in physical pixels of the screen-sized backdrop texture.
    final origin = localToGlobal(Offset.zero) * _dpr;
    final w = size.width * _dpr, h = size.height * _dpr;
    var i = 2; // 0 and 1 are u_size, filled in by the engine
    shader
      ..setFloat(i++, origin.dx)
      ..setFloat(i++, origin.dy)
      ..setFloat(i++, w)
      ..setFloat(i++, h)
      ..setFloat(i++, _radius * _dpr)
      ..setFloat(i++, _refraction * _dpr)
      ..setFloat(i++, _refraction * _dpr)
      ..setFloat(i++, _dispersion)
      ..setFloat(i++, LiquidLens.debug ? 1 : 0);

    final pre = ui.ImageFilter.compose(
      outer: ui.ColorFilter.matrix(_saturationMatrix(_saturation)),
      inner: ui.ImageFilter.blur(
        sigmaX: _blur,
        sigmaY: _blur,
        tileMode: TileMode.mirror,
      ),
    );
    final filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: pre,
    );
    final l = layer ?? BackdropFilterLayer();
    l.filter = filter;
    layer = l;
    context.pushLayer(l, super.paint, offset);
  }

  static List<double> _saturationMatrix(double s) {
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
