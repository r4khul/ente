import "dart:async";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/material.dart";
import "package:flutter/rendering.dart";
import "package:hugeicons/hugeicons.dart";
import "package:logging/logging.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_draw_controller.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_draw_geometry.dart";
import "package:pro_image_editor/features/paint_editor/models/path_builder/path_builder_base.dart";
import "package:pro_image_editor/shared/widgets/extended/repaint/extended_render_repaint_boundary.dart";

const _loupeSize = 96.0;
const _loupeRing = 6.0;
const _loupeLift = 96.0;
const _loupeSourceSize = 16.0;

class ImageEditorSmoothPathBuilder extends PathBuilderBase {
  ImageEditorSmoothPathBuilder({
    required super.item,
    required super.scale,
    required super.paintEditorConfigs,
  }) {
    painter
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
  }

  @override
  Path build() {
    path.reset();
    final run = <Offset>[];
    void flush() {
      if (run.length == 1) {
        path.addOval(
          Rect.fromCircle(center: run.first, radius: painter.strokeWidth / 2),
        );
      } else if (run.length > 1) {
        path.moveTo(run.first.dx, run.first.dy);
        for (var i = 1; i < run.length - 1; i++) {
          final mid = (run[i] + run[i + 1]) / 2;
          path.quadraticBezierTo(run[i].dx, run[i].dy, mid.dx, mid.dy);
        }
        path.lineTo(run.last.dx, run.last.dy);
      }
      run.clear();
    }

    for (final offset in offsets) {
      if (offset == null) {
        flush();
      } else {
        run.add(offset * scale);
      }
    }
    flush();
    return path;
  }
}

class ImageEditorTrianglePathBuilder extends PathBuilderBase {
  ImageEditorTrianglePathBuilder({
    required super.item,
    required super.scale,
    required super.paintEditorConfigs,
  }) {
    painter.strokeJoin = StrokeJoin.round;
  }

  @override
  Path build() {
    final bounds = Rect.fromPoints(start, end);
    final inset = painter.strokeWidth / 2;
    final inner = Rect.fromLTRB(
      min(bounds.left + inset, bounds.center.dx),
      min(bounds.top + inset, bounds.center.dy),
      max(bounds.right - inset, bounds.center.dx),
      max(bounds.bottom - inset, bounds.center.dy),
    );
    return path
      ..reset()
      ..addPolygon(trianglePoints(inner), true);
  }

  @override
  Path? buildSecond() => item.fill ? path : null;

  @override
  bool hitTest(Offset position) => hitTestFillableObject(position);
}

class ImageEditorDrawCanvas extends StatefulWidget {
  const ImageEditorDrawCanvas({super.key, required this.controller});

  final ImageEditorDrawController controller;

  @override
  State<ImageEditorDrawCanvas> createState() => _ImageEditorDrawCanvasState();
}

class _ImageEditorDrawCanvasState extends State<ImageEditorDrawCanvas> {
  static final _logger = Logger("ImageEditorDrawCanvas");
  final _loupe = OverlayPortalController();
  ui.Image? _snapshot;
  ByteData? _pixels;
  Matrix4? _toSnapshot;
  var _snapshotRatio = 1.0;
  var _capturing = false;

  ImageEditorDrawController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller
      ..canvasContext = context
      ..addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(ImageEditorDrawCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller
        ..removeListener(_onControllerChanged)
        ..canvasContext = null;
      widget.controller
        ..canvasContext = context
        ..addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_controller.canvasContext == context) _controller.canvasContext = null;
    _releaseSnapshot();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_controller.isPicking) {
      if (_snapshot == null && !_capturing) {
        _capturing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
      }
    } else {
      _releaseSnapshot();
    }
    final showLoupe =
        _controller.isPicking &&
        _controller.pickPoint != null &&
        _snapshot != null;
    if (showLoupe != _loupe.isShowing) {
      showLoupe ? _loupe.show() : _loupe.hide();
    }
    setState(() {});
  }

  Future<void> _capture() async {
    try {
      final box = context.findRenderObject() as RenderBox?;
      final recorder = context
          .findAncestorRenderObjectOfType<ExtendedRenderRepaintBoundary>();
      final boundary =
          recorder ??
          context.findAncestorRenderObjectOfType<RenderRepaintBoundary>();
      if (box == null || boundary == null || !_controller.isPicking) return;
      final ratio = min(MediaQuery.devicePixelRatioOf(context), 2.0);
      final transform = box.getTransformTo(boundary);
      final image = recorder != null
          ? await recorder.toImage(pixelRatio: ratio)
          : await (boundary as RenderRepaintBoundary).toImage(
              pixelRatio: ratio,
            );
      final ByteData? pixels;
      try {
        pixels = await image.toByteData();
      } catch (_) {
        image.dispose();
        rethrow;
      }
      if (!mounted || !_controller.isPicking || pixels == null) {
        image.dispose();
        return;
      }
      _snapshot = image;
      _pixels = pixels;
      _toSnapshot = transform;
      _snapshotRatio = ratio;
    } catch (e, s) {
      _logger.warning("Could not capture the photo for the color picker", e, s);
    } finally {
      _capturing = false;
    }
  }

  void _releaseSnapshot() {
    _snapshot?.dispose();
    _snapshot = null;
    _pixels = null;
    _toSnapshot = null;
  }

  Offset? _snapshotPoint(Offset local) {
    final transform = _toSnapshot;
    if (transform == null) return null;
    return MatrixUtils.transformPoint(transform, local) * _snapshotRatio;
  }

  void _sample(Offset local) {
    final snapshot = _snapshot;
    final pixels = _pixels;
    final point = _snapshotPoint(local);
    if (snapshot == null || pixels == null || point == null) return;
    final x = point.dx.floor();
    final y = point.dy.floor();
    if (x < 0 || y < 0 || x >= snapshot.width || y >= snapshot.height) return;
    final index = (y * snapshot.width + x) * 4;
    if (pixels.getUint8(index + 3) < 128) return;
    _controller.updatePick(
      Color.fromARGB(
        255,
        pixels.getUint8(index),
        pixels.getUint8(index + 1),
        pixels.getUint8(index + 2),
      ),
      local,
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    _controller.pointerDown(event);
    if (_controller.isPicking && _controller.gestureActive) {
      _sample(event.localPosition);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    _controller.pointerMove(event);
    if (_controller.isPicking && _controller.gestureActive) {
      _sample(event.localPosition);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final preview = _controller.blurPreview;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _loupe,
      overlayChildBuilder: _buildLoupe,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (preview != null)
            Positioned.fromRect(
              rect: preview.bounds,
              child: IgnorePointer(child: preview.widget),
            ),
          IgnorePointer(
            child: CustomPaint(
              painter: _DrawOverlayPainter(
                controller: _controller,
                outline: colors.specialScrim,
                highlight: colors.specialWhite,
              ),
            ),
          ),
          Listener(
            behavior: _controller.capturesInput
                ? HitTestBehavior.opaque
                : HitTestBehavior.translucent,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _controller.pointerUp,
            onPointerCancel: _controller.pointerCancel,
            child: const SizedBox.expand(),
          ),
        ],
      ),
    );
  }

  Widget _buildLoupe(BuildContext context, OverlayChildLayoutInfo info) {
    final snapshot = _snapshot;
    final point = _controller.pickPoint;
    final color = _controller.pickedColor;
    final source = point == null ? null : _snapshotPoint(point);
    if (snapshot == null || point == null || color == null || source == null) {
      return const SizedBox.shrink();
    }
    final padding = MediaQuery.paddingOf(context);
    final finger = MatrixUtils.transformPoint(info.childPaintTransform, point);
    const half = _loupeSize / 2;
    final center = Offset(
      finger.dx.clamp(half, max(half, info.overlaySize.width - half)),
      (finger.dy - _loupeLift).clamp(
        padding.top + half,
        max(padding.top + half, info.overlaySize.height - half),
      ),
    );
    return Positioned(
      left: center.dx - half,
      top: center.dy - half,
      width: _loupeSize,
      height: _loupeSize,
      child: IgnorePointer(
        child: CustomPaint(
          painter: _LoupePainter(
            image: snapshot,
            source: Rect.fromCenter(
              center: source,
              width: _loupeSourceSize * _snapshotRatio,
              height: _loupeSourceSize * _snapshotRatio,
            ),
            color: color,
            outline: context.componentColors.specialScrim,
            crosshair: context.componentColors.specialWhite,
          ),
        ),
      ),
    );
  }
}

class ImageEditorDrawHint extends StatelessWidget {
  const ImageEditorDrawHint({super.key, required this.controller});

  final ImageEditorDrawController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => IgnorePointer(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(Spacing.md),
            child: AnimatedOpacity(
              opacity: controller.showSnapHint ? 1 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Motion.standard,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.fillLight,
                  borderRadius: BorderRadius.circular(Radii.button),
                  boxShadow: Shadows.soft,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedMagicWand01,
                      size: IconSizes.small,
                      color: colors.iconColor,
                    ),
                    const SizedBox(width: Spacing.sm),
                    Flexible(
                      child: Text(
                        context.strings.imageEditorHoldToSnap,
                        style: TextStyles.mini.copyWith(color: colors.textBase),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawOverlayPainter extends CustomPainter {
  _DrawOverlayPainter({
    required this.controller,
    required this.outline,
    required this.highlight,
  }) : snappedShape = controller.snappedShape,
       showGhost = controller.isAdjustingSize,
       tool = controller.tool,
       size = controller.size,
       color = controller.color;

  final ImageEditorDrawController controller;
  final Color outline;
  final Color highlight;
  final ImageEditorSnappedShape? snappedShape;
  final bool showGhost;
  final ImageEditorDrawTool tool;
  final double size;
  final Color color;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final shape = snappedShape;
    if (shape != null) {
      final paint = _stroke(
        color.withValues(
          alpha: tool == ImageEditorDrawTool.marker
              ? imageEditorMarkerOpacity
              : 1,
        ),
        size,
      );
      switch (shape.kind) {
        case ImageEditorSnapKind.line:
          canvas.drawLine(shape.start, shape.end, paint);
        case ImageEditorSnapKind.rectangle:
          canvas.drawRect(shape.bounds, paint..strokeJoin = StrokeJoin.miter);
        case ImageEditorSnapKind.ellipse:
          canvas.drawOval(shape.bounds, paint);
      }
    }
    if (showGhost) {
      final center = canvasSize.center(Offset.zero);
      final fill = tool == ImageEditorDrawTool.marker
          ? color.withValues(alpha: imageEditorMarkerOpacity)
          : color;
      canvas.drawCircle(center, size / 2, Paint()..color = fill);
      _drawRing(canvas, center, size / 2);
    }
  }

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _drawRing(Canvas canvas, Offset center, double radius) {
    canvas
      ..drawCircle(center, radius, _stroke(outline, 3))
      ..drawCircle(center, radius, _stroke(highlight, 1.5));
  }

  @override
  bool shouldRepaint(_DrawOverlayPainter oldDelegate) => true;
}

class _LoupePainter extends CustomPainter {
  const _LoupePainter({
    required this.image,
    required this.source,
    required this.color,
    required this.outline,
    required this.crosshair,
  });

  final ui.Image image;
  final Rect source;
  final Color color;
  final Color outline;
  final Color crosshair;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final center = bounds.center;
    final radius = size.shortestSide / 2;
    canvas
      ..save()
      ..clipPath(Path()..addOval(bounds))
      ..drawImageRect(
        image,
        source,
        bounds,
        Paint()..filterQuality = FilterQuality.none,
      )
      ..restore();
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _loupeRing
      ..color = color;
    canvas
      ..drawCircle(center, radius - _loupeRing / 2, ring)
      ..drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = outline,
      );
    final cell = size.width / _loupeSourceSize;
    final target = Rect.fromCenter(center: center, width: cell, height: cell);
    canvas
      ..drawRect(
        target.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = outline,
      )
      ..drawRect(
        target,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = crosshair,
      );
  }

  @override
  bool shouldRepaint(_LoupePainter oldDelegate) =>
      image != oldDelegate.image ||
      source != oldDelegate.source ||
      color != oldDelegate.color;
}
