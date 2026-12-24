import "dart:io";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/viewer/file/hdr_image_overlay.dart";
import "package:photos/ui/viewer/file/image_zoom/image_zoom_viewer.dart";

const _hdrChannel = MethodChannel("io.ente.photos.platform/hdr_image");

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ui.Image image;
  late List<MethodCall> calls;
  late Map<String, double>? preparedSize;

  setUpAll(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      const Rect.fromLTWH(0, 0, 1200, 800),
      ui.Paint()..color = const Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    image = await picture.toImage(1200, 800);
    picture.dispose();
  });

  tearDownAll(() => image.dispose());

  setUp(() {
    calls = [];
    preparedSize = {"width": 1200, "height": 800};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_hdrChannel, (call) async {
      calls.add(call);
      return call.method == "prepare" ? preparedSize : null;
    });
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_hdrChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    imageCache
      ..clear()
      ..clearLiveImages();
  });

  Future<ImageZoomController> pumpViewer(
    WidgetTester tester, {
    EnteFile? photo,
  }) async {
    final controller = ImageZoomController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PageView(
          children: [
            ImageZoomViewer(
              imageProvider: _ImageProvider(image),
              controller: controller,
              overlay: HdrImageOverlay(
                photo: photo ?? (EnteFile()..localID = "asset"),
                file: File("/cache/photo.jpg"),
                zoomController: controller,
              ),
            ),
            const SizedBox.expand(),
          ],
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  final nativeView = find.byType(UiKitView);

  testWidgets("shows HDR at the fitted size and hides it while zoomed", (
    tester,
  ) async {
    final controller = await pumpViewer(tester);

    expect(calls.single.method, "prepare");
    expect(calls.single.arguments, containsPair("localId", "asset"));
    expect(calls.single.arguments, isNot(contains("path")));
    expect(calls.single.arguments, containsPair("maxPixelSize", 2400));
    expect(nativeView, findsOneWidget);
    expect(tester.getSize(nativeView), const Size(800, 1600 / 3));

    final center = tester.getCenter(find.byType(ImageZoomViewer));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.isZoomed, isTrue);
    expect(nativeView, findsNothing);

    final reset = controller.reset();
    await tester.pumpAndSettle();
    await reset;
    expect(nativeView, findsOneWidget);
    expect(calls.where((call) => call.method == "prepare"), hasLength(1));
  });

  testWidgets("hides HDR while the pager scrolls", (tester) async {
    await pumpViewer(tester);
    expect(nativeView, findsOneWidget);

    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(nativeView, findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(nativeView, findsOneWidget);
  });

  testWidgets("hides HDR while the pager rests between pages", (tester) async {
    await pumpViewer(tester);
    expect(nativeView, findsOneWidget);
    final position = Scrollable.of(
      tester.element(find.byType(ImageZoomViewer)),
    ).position;

    position.jumpTo(300);
    final hold = position.hold(() {});
    await tester.pump();
    expect(position.isScrollingNotifier.value, isFalse);
    expect(nativeView, findsNothing);

    hold.cancel();
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
    expect(nativeView, findsOneWidget);
  });

  for (final (label, photo) in [
    ("remote files", EnteFile()..uploadedFileID = 1),
    ("media shared into Ente", EnteFile()..localID = "ente-shared-media://a"),
  ]) {
    testWidgets("reads $label by path", (tester) async {
      await pumpViewer(tester, photo: photo);

      expect(calls.single.arguments, containsPair("path", "/cache/photo.jpg"));
      expect(calls.single.arguments, isNot(contains("localId")));
    });
  }

  testWidgets("shows nothing for SDR images or a mismatched decode", (
    tester,
  ) async {
    preparedSize = null;
    await pumpViewer(tester);
    expect(nativeView, findsNothing);

    preparedSize = {"width": 800, "height": 1200};
    await tester.pumpWidget(const SizedBox());
    await pumpViewer(tester);
    expect(nativeView, findsNothing);
  });

  testWidgets("releases the native image when the page goes away", (
    tester,
  ) async {
    await pumpViewer(tester);
    final id = (calls.single.arguments as Map)["id"];

    await tester.pumpWidget(const SizedBox());

    expect(calls.last.method, "release");
    expect(calls.last.arguments, id);
  });
}

class _ImageProvider extends ImageProvider<_ImageProvider> {
  const _ImageProvider(this.image);

  final ui.Image image;

  @override
  Future<_ImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _ImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
  );
}
