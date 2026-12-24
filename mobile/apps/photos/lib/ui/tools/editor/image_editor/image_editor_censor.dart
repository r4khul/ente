import "dart:math";
import "dart:ui";

import "package:flutter/widgets.dart";
import "package:pro_image_editor/pro_image_editor.dart";

const _featherLayers = 6;
const _brushFeatherShare = 0.4;
const _faceFeatherShare = 0.1;
final _backdrop = BackdropKey();

class ImageEditorCensor extends StatelessWidget {
  ImageEditorCensor.brush({
    super.key,
    required this.size,
    required this.censorConfigs,
    required this.points,
    required this.radius,
  }) : isFace = false;

  ImageEditorCensor.face({
    super.key,
    required this.size,
    required this.censorConfigs,
  }) : isFace = true,
       points = const [],
       radius = 0;

  final Size size;
  final CensorConfigs censorConfigs;
  final List<Offset> points;
  final double radius;
  final bool isFace;

  late final List<Path> _layers = [
    for (var layer = 0; layer < _featherLayers; layer++)
      _buildShape(_feather * layer / (_featherLayers - 1)),
  ];

  double get _feather => isFace
      ? size.shortestSide * _faceFeatherShare
      : radius * _brushFeatherShare;

  ImageEditorCensor copyWith({required CensorConfigs censorConfigs}) => isFace
      ? ImageEditorCensor.face(size: size, censorConfigs: censorConfigs)
      : ImageEditorCensor.brush(
          size: size,
          censorConfigs: censorConfigs,
          points: points,
          radius: radius,
        );

  Path _buildShape(double inset) {
    final path = Path();
    if (isFace) {
      return path..addOval((Offset.zero & size).deflate(inset));
    }
    final radius = this.radius - inset;
    final spacing = max(1.0, radius * 0.25);
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      if (i > 0) {
        final previous = points[i - 1];
        final steps = ((point - previous).distance / spacing).floor();
        for (var step = 1; step < steps; step++) {
          path.addOval(
            Rect.fromCircle(
              center: Offset.lerp(previous, point, step / steps)!,
              radius: radius,
            ),
          );
        }
      }
      path.addOval(Rect.fromCircle(center: point, radius: radius));
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final blur = ImageFilter.blur(
      sigmaX: censorConfigs.blurSigmaX,
      sigmaY: censorConfigs.blurSigmaY,
    );
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: [
          for (var layer = 0; layer < _featherLayers; layer++)
            ClipPath(
              clipper: _ShapeClipper(_layers[layer]),
              child: BackdropFilter(
                filter: layer == _featherLayers - 1
                    ? blur
                    : ImageFilter.compose(
                        outer: _fade(1 / (_featherLayers - layer)),
                        inner: blur,
                      ),
                backdropGroupKey: _backdrop,
                child: SizedBox.fromSize(size: size),
              ),
            ),
        ],
      ),
    );
  }

  ColorFilter _fade(double opacity) =>
      ColorFilter.mode(Color.fromRGBO(0, 0, 0, opacity), BlendMode.dstIn);
}

class _ShapeClipper extends CustomClipper<Path> {
  const _ShapeClipper(this.shape);

  final Path shape;

  @override
  Path getClip(Size size) => shape;

  @override
  bool shouldReclip(_ShapeClipper oldClipper) => oldClipper.shape != shape;
}
