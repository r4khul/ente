import "dart:math";
import "dart:ui";

enum ImageEditorSnapKind { line, rectangle, ellipse }

class ImageEditorSnappedShape {
  const ImageEditorSnappedShape(this.kind, this.start, this.end);

  final ImageEditorSnapKind kind;
  final Offset start;
  final Offset end;

  Rect get bounds => Rect.fromPoints(start, end);
}

const _minSnapSize = 24.0;
const _lineStraightness = 0.9;
const _lineMaxDeviation = 0.08;
const _closedGapRatio = 0.3;
const _closedCoverageBins = 36;
const _closedMinCoverage = 30;
const _closedMaxError = 0.05;

ImageEditorSnappedShape? recognizeShape(List<Offset> points) {
  if (points.length < 8) return null;
  final bounds = boundsOf(points);
  if (max(bounds.width, bounds.height) < _minSnapSize) return null;

  final first = points.first;
  final last = points.last;
  final length = _polylineLength(points);
  final chord = (last - first).distance;
  if (chord >= length * _lineStraightness) {
    final maxDeviation = points.fold<double>(
      0,
      (value, point) => max(value, _distanceToSegment(point, first, last)),
    );
    if (maxDeviation <= chord * _lineMaxDeviation) {
      return ImageEditorSnappedShape(ImageEditorSnapKind.line, first, last);
    }
    return null;
  }

  final minSide = min(bounds.width, bounds.height);
  if (minSide < _minSnapSize / 2) return null;
  if (chord > max(bounds.width, bounds.height) * _closedGapRatio) return null;
  if (_angularCoverage(points, bounds.center) < _closedMinCoverage) {
    return null;
  }

  final ellipseError = _ellipseError(points, bounds) / minSide;
  final rectangleError = _rectangleError(points, bounds) / minSide;
  final kind = ellipseError <= rectangleError
      ? ImageEditorSnapKind.ellipse
      : ImageEditorSnapKind.rectangle;
  if (min(ellipseError, rectangleError) > _closedMaxError) return null;
  return ImageEditorSnappedShape(kind, bounds.topLeft, bounds.bottomRight);
}

Rect boundsOf(Iterable<Offset> points) {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  for (final point in points) {
    left = min(left, point.dx);
    top = min(top, point.dy);
    right = max(right, point.dx);
    bottom = max(bottom, point.dy);
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

double _polylineLength(List<Offset> points) {
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += (points[i] - points[i - 1]).distance;
  }
  return length;
}

double _distanceToSegment(Offset point, Offset a, Offset b) {
  final ab = b - a;
  final lengthSquared = ab.distanceSquared;
  if (lengthSquared == 0) return (point - a).distance;
  final t =
      (((point.dx - a.dx) * ab.dx + (point.dy - a.dy) * ab.dy) / lengthSquared)
          .clamp(0.0, 1.0);
  return (point - (a + ab * t)).distance;
}

List<Offset> trianglePoints(Rect bounds) => [
  bounds.topCenter,
  bounds.bottomRight,
  bounds.bottomLeft,
];

int _angularCoverage(List<Offset> points, Offset center) {
  final bins = <int>{};
  for (final point in points) {
    final angle = atan2(point.dy - center.dy, point.dx - center.dx) + pi;
    bins.add(
      (angle / (2 * pi) * _closedCoverageBins).floor() % _closedCoverageBins,
    );
  }
  return bins.length;
}

double _ellipseError(List<Offset> points, Rect bounds) {
  final a = bounds.width / 2;
  final b = bounds.height / 2;
  final scale = min(a, b);
  var total = 0.0;
  for (final point in points) {
    final dx = (point.dx - bounds.center.dx) / a;
    final dy = (point.dy - bounds.center.dy) / b;
    total += (sqrt(dx * dx + dy * dy) - 1).abs() * scale;
  }
  return total / points.length;
}

double _rectangleError(List<Offset> points, Rect bounds) {
  var total = 0.0;
  for (final point in points) {
    total += [
      (point.dx - bounds.left).abs(),
      (bounds.right - point.dx).abs(),
      (point.dy - bounds.top).abs(),
      (bounds.bottom - point.dy).abs(),
    ].reduce(min);
  }
  return total / points.length;
}
