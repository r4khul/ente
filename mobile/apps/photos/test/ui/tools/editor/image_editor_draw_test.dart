import 'dart:math';

import 'package:ente_strings/ente_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:photos/ente_theme_data.dart';
import 'package:photos/models/ml/face/box.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_censor.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_draw_bar.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_draw_canvas.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_draw_controller.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_layer_selection.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_main_bottom_bar.dart';
import 'package:photos/ui/tools/editor/image_editor/image_editor_text_bar.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('packages/ente_components/Inter')..addFont(
          rootBundle.load('packages/ente_components/fonts/Inter-Regular.ttf'),
        ))
        .load();
  });

  setUp(() {
    final settings = ImageEditorDrawSettings.instance
      ..tool = ImageEditorDrawTool.pen
      ..color = null
      ..shape = ImageEditorShape.rectangle
      ..fill = false
      ..blurStrength = 0.5;
    for (final entry in ImageEditorDrawSettings.sizeRanges.entries) {
      settings.sizes[entry.key] = entry.value.$3;
    }
  });

  testWidgets('a pen stroke comes back to the photo on done', (tester) async {
    final editor = await _openDraw(tester);
    await _stroke(tester, _line(tester));
    expect(_drawings(tester), hasLength(1));
    await _tap(tester, find.text('Done').last);
    expect(editor.activeLayers.whereType<PaintLayer>(), hasLength(1));
  });

  testWidgets('marker strokes are wider and see-through', (tester) async {
    await _openDraw(tester);
    await _tap(tester, find.byTooltip('Marker'));
    await _stroke(tester, _line(tester));
    final layer = _drawings(tester).single as PaintLayer;
    expect(layer.opacity, imageEditorMarkerOpacity);
    expect(layer.item.strokeWidth, 18);
  });

  testWidgets('blur strokes are kept as blur layers and can be undone', (
    tester,
  ) async {
    final editor = await _openDraw(tester);
    await _tap(tester, find.byTooltip('Blur'));
    await _stroke(tester, _line(tester));
    expect(_drawings(tester).single, isA<WidgetLayer>());
    await _tap(tester, find.byTooltip('Undo').last);
    expect(_drawings(tester), isEmpty);
    await _tap(tester, find.byTooltip('Redo').last);
    await _tap(tester, find.text('Done').last);
    final layer = editor.activeLayers.single as WidgetLayer;
    expect(layer.widget, isA<ImageEditorCensor>());
  });

  testWidgets('blur strokes are baked into the exported photo', (tester) async {
    final editor = await _openDraw(tester, image: _stripes());
    await _tap(tester, find.byTooltip('Blur'));
    await _stroke(tester, _line(tester));
    await _tap(tester, find.text('Done').last);
    final bytes = await tester.runAsync(editor.captureEditorImage);
    final exported = img.decodeImage(bytes!)!;
    final y = exported.height ~/ 2;
    final row = [
      for (var x = exported.width ~/ 3; x < exported.width * 2 ~/ 3; x++)
        exported.getPixel(x, y).r.toInt(),
    ];
    expect(row.reduce(max) - row.reduce(min), lessThan(200));
  });

  testWidgets('blur layers stay where they were painted', (tester) async {
    final editor = await _openDraw(tester);
    await _tap(tester, find.byTooltip('Blur'));
    await _stroke(tester, _line(tester));
    await _tap(tester, find.text('Done').last);
    final interaction = editor.activeLayers.single.interaction;
    expect(interaction.enableSelection, isFalse);
    expect(interaction.enableMove, isFalse);
  });

  testWidgets('a two finger touch leaves no mark and drawing resumes', (
    tester,
  ) async {
    await _openDraw(tester);
    final center = tester.getCenter(find.byType(ImageEditorDrawCanvas));
    final first = await tester.startGesture(center);
    final second = await tester.startGesture(center + const Offset(60, 0));
    await first.moveBy(const Offset(0, 40));
    await second.moveBy(const Offset(0, 40));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(_drawings(tester), isEmpty);
    await _stroke(tester, _line(tester));
    expect(_drawings(tester), hasLength(1));
  });

  testWidgets('faces toggles blur over every saved face', (tester) async {
    await _openDraw(
      tester,
      faces: const [FaceBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2)],
    );
    await _tap(tester, find.byTooltip('Blur'));
    await _tap(tester, find.text('Faces'));
    final face = _drawings(tester).single as WidgetLayer;
    expect((face.widget as ImageEditorCensor).isFace, isTrue);
    await _tap(tester, find.text('Faces'));
    expect(_drawings(tester), isEmpty);
  });

  testWidgets('faces says so when the photo has no faces', (tester) async {
    final messages = <String>[];
    await _openDraw(tester, messages: messages);
    await _tap(tester, find.byTooltip('Blur'));
    await _tap(tester, find.text('Faces'));
    expect(_drawings(tester), isEmpty);
    expect(messages, ['No faces found. Paint over them with the brush.']);
  });

  testWidgets('faces asks for machine learning when it is off', (tester) async {
    final messages = <String>[];
    await _openDraw(tester, faces: null, messages: messages);
    await _tap(tester, find.byTooltip('Blur'));
    await _tap(tester, find.text('Faces'));
    expect(_drawings(tester), isEmpty);
    expect(messages, ['Turn on machine learning in settings to find faces']);
  });

  testWidgets('faces finds faces in a photo that is not scanned yet', (
    tester,
  ) async {
    await _openDraw(
      tester,
      faces: null,
      detectedFaces: const [FaceBox(x: 0.4, y: 0.3, width: 0.2, height: 0.3)],
    );
    await _tap(tester, find.byTooltip('Blur'));
    await _tap(tester, find.text('Faces'));
    final face = _drawings(tester).single as WidgetLayer;
    expect((face.widget as ImageEditorCensor).isFace, isTrue);
  });

  testWidgets('strength changes every blur in one undo step', (tester) async {
    await _openDraw(
      tester,
      faces: const [FaceBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2)],
    );
    await _tap(tester, find.byTooltip('Blur'));
    await _stroke(tester, _line(tester));
    await _tap(tester, find.text('Faces'));
    double sigma(Layer layer) => _censor(layer).censorConfigs.blurSigmaX;
    final before = _drawings(tester).map(sigma).toSet();
    expect(before, hasLength(1));

    final slider = find.byType(Slider);
    expect(slider, findsOneWidget);
    expect(find.bySemanticsLabel('Strength'), findsOneWidget);
    await tester.drag(slider, const Offset(-400, 0));
    await tester.pumpAndSettle();
    final after = _drawings(tester).map(sigma).toSet();
    expect(after, hasLength(1));
    expect(after.single, lessThan(before.single));

    final lowered = tester.widget<Slider>(slider).value;
    await _tap(tester, find.byTooltip('Undo').last);
    expect(_drawings(tester).map(sigma).toSet(), before);
    expect(tester.widget<Slider>(slider).value, greaterThan(lowered));
  });

  testWidgets('blur shows only strength and faces', (tester) async {
    await _openDraw(
      tester,
      faces: const [FaceBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2)],
    );
    await _tap(tester, find.byTooltip('Blur'));
    expect(find.byType(Slider), findsOneWidget);
    expect(find.bySemanticsLabel('Strength'), findsOneWidget);
    expect(find.byTooltip('Blur faces'), findsOneWidget);
    expect(find.byTooltip('Size'), findsNothing);
    expect(find.text('Pixelate'), findsNothing);
  });

  testWidgets('a filled triangle comes back to the photo on done', (
    tester,
  ) async {
    final editor = await _openDraw(tester);
    await _tap(tester, find.byTooltip('Shapes'));
    await _tap(tester, find.byTooltip('Shapes'));
    await _tap(tester, find.byTooltip('Triangle'));
    await _tap(tester, find.byTooltip('Shapes'));
    await _tap(tester, find.byTooltip('Fill shape'));
    await _tap(tester, find.byTooltip('Shapes'));
    final center = tester.getCenter(find.byType(ImageEditorDrawCanvas));
    await _stroke(tester, [
      for (var i = 0; i <= 10; i++)
        center + Offset(-60 + i * 12.0, -40 + i * 8.0),
    ]);
    final layer = _drawings(tester).single as PaintLayer;
    expect(layer.item.mode, PaintMode.custom1);
    expect(layer.item.fill, isTrue);

    await _tap(tester, find.text('Done').last);
    final result = editor.activeLayers.whereType<PaintLayer>().single;
    expect(result.item.mode, PaintMode.custom1);
  });

  testWidgets('the shape tray stays on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openDraw(tester);
    await _tap(tester, find.byTooltip('Shapes'));
    await _tap(tester, find.byTooltip('Shapes'));
    for (final label in [
      'Rectangle',
      'Ellipse',
      'Triangle',
      'Line',
      'Arrow',
      'Fill shape',
    ]) {
      final rect = tester.getRect(find.byTooltip(label));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('holding at the end of a loop snaps it to an ellipse', (
    tester,
  ) async {
    await _openDraw(tester);
    final center = tester.getCenter(find.byType(ImageEditorDrawCanvas));
    final loop = [
      for (var i = 0; i <= 48; i++)
        center + Offset(cos(2 * pi * i / 48) * 80, sin(2 * pi * i / 48) * 50),
    ];
    await _stroke(tester, loop, hold: const Duration(milliseconds: 700));
    final layer = _drawings(tester).single as PaintLayer;
    expect(layer.item.mode, PaintMode.circle);
  });

  testWidgets('tapping done twice closes only the draw tool', (tester) async {
    final editor = await _openDraw(tester);
    await _stroke(tester, _line(tester));
    await tester.tap(find.text('Done').last);
    await tester.tap(find.text('Done').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(editor.mounted, isTrue);
    expect(find.byType(ImageEditorDrawBar), findsNothing);
  });

  testWidgets('every tool fits a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openDraw(
      tester,
      textScaler: const TextScaler.linear(1.3),
      faces: const [FaceBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2)],
    );
    for (final tool in ['Pen', 'Marker', 'Shapes', 'Blur']) {
      await _tap(tester, find.byTooltip(tool));
      if (tool != 'Blur') await _tap(tester, find.byTooltip('Size'));
      expect(tester.takeException(), isNull);
    }
    await _tap(tester, find.byTooltip('Pen'));
    await _tap(tester, find.byTooltip('Custom color'));
    await _tap(tester, find.byTooltip('Shapes'));
    await _tap(tester, find.byTooltip('Shapes'));
    expect(find.byTooltip('Fill shape'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the draw bar lays out in landscape', (tester) async {
    tester.view.physicalSize = const Size(874, 402);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openDraw(tester);
    for (final tool in ['Marker', 'Shapes', 'Blur', 'Pen']) {
      await _tap(tester, find.byTooltip(tool));
      expect(tester.takeException(), isNull);
    }
    await _stroke(tester, _line(tester));
    expect(_drawings(tester), hasLength(1));
  });
}

ImageEditorCensor _censor(Layer layer) =>
    (layer as WidgetLayer).widget as ImageEditorCensor;

List<Layer> _drawings(WidgetTester tester) => tester
    .state<PaintEditorState>(find.byType(PaintEditor))
    .activeHistory
    .layers
    .where(ImageEditorDrawController.isDrawingLayer)
    .toList();

List<Offset> _line(WidgetTester tester, {double dy = 0}) {
  final center = tester.getCenter(find.byType(ImageEditorDrawCanvas));
  return [for (var i = 0; i <= 12; i++) center + Offset(-90 + i * 15.0, dy)];
}

Future<void> _stroke(
  WidgetTester tester,
  List<Offset> points, {
  Duration hold = Duration.zero,
}) async {
  final gesture = await tester.startGesture(points.first);
  for (final point in points.skip(1)) {
    await gesture.moveTo(point);
    await tester.pump(const Duration(milliseconds: 16));
  }
  if (hold > Duration.zero) await tester.pump(hold);
  await gesture.up();
  await tester.pumpAndSettle();
}

img.Image _stripes() {
  final image = img.Image(width: 400, height: 300);
  for (final pixel in image) {
    final value = pixel.x ~/ 4 % 2 == 0 ? 0 : 255;
    pixel
      ..r = value
      ..g = value
      ..b = value;
  }
  return image;
}

Future<ProImageEditorState> _openDraw(
  WidgetTester tester, {
  img.Image? image,
  List<FaceBox>? faces = const [],
  List<FaceBox>? detectedFaces,
  List<String>? messages,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  final key = GlobalKey<ProImageEditorState>();
  SubEditor? activeSubEditor;
  final scaleRotate = ImageEditorLayerScaleRotate();
  var hintsShown = 0;
  await tester.pumpWidget(
    MaterialApp(
      theme: darkThemeData,
      localizationsDelegates: StringsLocalizations.localizationsDelegates,
      supportedLocales: StringsLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: Builder(
        builder: (context) => ProImageEditor.memory(
          Uint8List.fromList(
            img.encodePng(image ?? img.Image(width: 400, height: 300)),
          ),
          key: key,
          callbacks: ProImageEditorCallbacks(
            mainEditorCallbacks: MainEditorCallbacks(
              onOpenSubEditor: (editor) => activeSubEditor = editor,
            ),
          ),
          configs: ProImageEditorConfigs(
            theme: Theme.of(context),
            imageGeneration: const ImageGenerationConfigs(
              enableIsolateGeneration: false,
              enableBackgroundGeneration: false,
            ),
            layerInteraction: imageEditorLayerInteractionConfigs(
              context,
              () => key.currentState,
              scaleRotate,
            ),
            paintEditor: imageEditorPaintConfigs(
              context,
              uiOverlayStyle: SystemUiOverlayStyle.light,
              environment: ImageEditorDrawEnvironment(
                loadFaces: () async => faces,
                canDetectFaces: () => detectedFaces != null,
                detectFaces: () async => detectedFaces!,
                showMessage: (message) => messages?.add(message),
                snapHintsShown: () => hintsShown,
                onSnapHintShown: () => hintsShown++,
              ),
            ),
            mainEditor: MainEditorConfigs(
              style: MainEditorStyle(
                subEditorPage: imageEditorSubEditorPageStyle(
                  () => activeSubEditor,
                ),
              ),
              widgets: MainEditorWidgets(
                bottomBar: (editor, stream, barKey) => ReactiveWidget(
                  key: barKey,
                  stream: stream,
                  builder: (_) => ImageEditorMainBottomBar(
                    editor: editor,
                    configs: editor.configs,
                    callbacks: editor.callbacks,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() => key.currentState!.decodeImage());
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Draw').last);
  await _tap(tester, find.text('Draw').last);
  return key.currentState!;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
