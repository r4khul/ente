import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_draw_geometry.dart';

void main() {
  List<Offset> wobblyEllipse(Rect bounds, {double wobble = 0.03}) => [
    for (var i = 0; i <= 72; i++)
      Offset(
        bounds.center.dx +
            cos(2 * pi * i / 72) *
                bounds.width /
                2 *
                (1 + wobble * sin(i * 1.7)),
        bounds.center.dy +
            sin(2 * pi * i / 72) *
                bounds.height /
                2 *
                (1 + wobble * cos(i * 2.3)),
      ),
  ];

  test('a hand-drawn loop snaps to an ellipse', () {
    final shape = recognizeShape(
      wobblyEllipse(const Rect.fromLTWH(20, 40, 180, 120)),
    );
    expect(shape?.kind, ImageEditorSnapKind.ellipse);
    expect(shape!.bounds.center.dx, closeTo(110, 4));
    expect(shape.bounds.center.dy, closeTo(100, 4));
  });

  test('a closed box snaps to a rectangle', () {
    const bounds = Rect.fromLTWH(10, 10, 160, 100);
    final shape = recognizeShape([
      for (final (from, to) in [
        (bounds.topLeft, bounds.topRight),
        (bounds.topRight, bounds.bottomRight),
        (bounds.bottomRight, bounds.bottomLeft),
        (bounds.bottomLeft, bounds.topLeft),
      ])
        for (var i = 0; i < 12; i++) Offset.lerp(from, to, i / 12)!,
      bounds.topLeft + const Offset(3, 2),
    ]);
    expect(shape?.kind, ImageEditorSnapKind.rectangle);
  });

  test('a nearly straight stroke snaps to a line between its ends', () {
    final points = [
      for (var i = 0; i <= 20; i++) Offset(i * 10.0, 50 + sin(i.toDouble())),
    ];
    final shape = recognizeShape(points);
    expect(shape?.kind, ImageEditorSnapKind.line);
    expect(shape!.start, points.first);
    expect(shape.end, points.last);
  });

  test('open curves, scribbles and tiny strokes stay as drawn', () {
    final arc = [
      for (var i = 0; i <= 30; i++)
        Offset(100 + cos(pi * i / 30) * 80, 100 + sin(pi * i / 30) * 80),
    ];
    final zigzag = [
      for (var i = 0; i <= 30; i++)
        Offset(i * 6.0, i.isEven ? 0 : 90) + Offset(0, i * 1.0),
    ];
    final tiny = wobblyEllipse(const Rect.fromLTWH(0, 0, 10, 10));
    expect(recognizeShape(arc), isNull);
    expect(recognizeShape(zigzag), isNull);
    expect(recognizeShape(tiny), isNull);
  });
}
