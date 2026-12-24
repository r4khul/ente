import "dart:async";
import "dart:math";
import "dart:ui" show lerpDouble;

import "package:ente_strings/ente_strings.dart";
import "package:flutter/rendering.dart"
    show RenderBox, RenderClipOval, RenderClipRect, RenderObject;
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:logging/logging.dart";
import "package:photos/models/ml/face/box.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_censor.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_draw_geometry.dart";
import "package:pro_image_editor/core/models/layers/layer_interaction.dart";
import "package:pro_image_editor/core/models/transform_helper.dart";
import "package:pro_image_editor/core/utils/size_utils.dart";
import "package:pro_image_editor/features/main_editor/services/layer_copy_manager.dart";
import "package:pro_image_editor/features/paint_editor/models/paint_editor_response_model.dart";
import "package:pro_image_editor/pro_image_editor.dart";

enum ImageEditorDrawTool { pen, marker, shapes, blur }

enum ImageEditorDrawPanel { options, size, customColor }

enum ImageEditorShape {
  rectangle(PaintMode.rect),
  ellipse(PaintMode.circle),
  triangle(PaintMode.custom1),
  line(PaintMode.line),
  arrow(PaintMode.arrow);

  const ImageEditorShape(this.paintMode);

  final PaintMode paintMode;
}

class ImageEditorDrawEnvironment {
  const ImageEditorDrawEnvironment({
    required this.loadFaces,
    required this.canDetectFaces,
    required this.detectFaces,
    required this.showMessage,
    required this.snapHintsShown,
    required this.onSnapHintShown,
  });

  final Future<List<FaceBox>?> Function() loadFaces;
  final bool Function() canDetectFaces;
  final Future<List<FaceBox>> Function() detectFaces;
  final ValueChanged<String> showMessage;
  final int Function() snapHintsShown;
  final VoidCallback onSnapHintShown;
}

class ImageEditorDrawSettings {
  ImageEditorDrawSettings._();

  static final instance = ImageEditorDrawSettings._();

  ImageEditorDrawTool tool = ImageEditorDrawTool.pen;
  Color? color;
  ImageEditorShape shape = ImageEditorShape.rectangle;
  bool fill = false;
  double blurStrength = 0.5;
  final Map<ImageEditorDrawTool, double> sizes = {
    for (final tool in ImageEditorDrawTool.values) tool: sizeRanges[tool]!.$3,
  };

  static const Map<ImageEditorDrawTool, (double, double, double)> sizeRanges = {
    ImageEditorDrawTool.pen: (1, 40, 6),
    ImageEditorDrawTool.marker: (6, 60, 18),
    ImageEditorDrawTool.shapes: (1, 24, 4),
    ImageEditorDrawTool.blur: (8, 80, 32),
  };

  PaintMode get paintMode => switch (tool) {
    ImageEditorDrawTool.pen ||
    ImageEditorDrawTool.marker => PaintMode.freeStyle,
    ImageEditorDrawTool.shapes => shape.paintMode,
    ImageEditorDrawTool.blur => PaintMode.eraser,
  };

  double get opacity =>
      tool == ImageEditorDrawTool.marker ? imageEditorMarkerOpacity : 1;
}

const imageEditorMarkerOpacity = 0.5;
const imageEditorSnapHintLimit = 2;
const _holdToSnap = Duration(milliseconds: 500);
const _holdSlop = 6.0;
const _drawSlop = 4.0;
const _faceMargin = 0.15;
const _minBlurSigma = 8.0;
const _maxBlurSigma = 28.0;

class ImageEditorDrawController extends ChangeNotifier {
  ImageEditorDrawController._(this.editor, this._environment) {
    _facesLoad = _loadFaces();
  }

  static final _controllers = Expando<ImageEditorDrawController>();
  static final _logger = Logger("ImageEditorDraw");

  static ImageEditorDrawController of(
    PaintEditorState editor,
    ImageEditorDrawEnvironment environment,
  ) =>
      _controllers[editor] ??= ImageEditorDrawController._(editor, environment);

  final PaintEditorState editor;
  final ImageEditorDrawEnvironment _environment;
  final _settings = ImageEditorDrawSettings.instance;
  final _copyManager = LayerCopyManager();

  var panel = ImageEditorDrawPanel.options;
  var isAdjustingSize = false;
  var isPicking = false;
  var gestureActive = false;
  var isDrawing = false;
  Color? pickedColor;
  Offset? pickPoint;
  List<FaceBox>? _faceBoxes;
  late final Future<void> _facesLoad;
  var isFindingFaces = false;
  BuildContext? canvasContext;
  List<Layer>? _pendingFaces;
  List<Layer>? _strengthLayers;
  bool _isClosing = false;

  int? _pointer;
  final Set<int> _activePointers = {};
  Offset? _downPoint;
  Offset? _lastPoint;
  bool _multiTouch = false;
  Set<String> _layerIdsAtDown = const {};
  Timer? _holdTimer;
  Offset? _holdAnchor;
  ImageEditorSnappedShape? snappedShape;
  bool _hintShownThisStroke = false;

  final List<Offset> blurPoints = [];

  ImageEditorDrawTool get tool => _settings.tool;
  ImageEditorShape get shape => _settings.shape;
  bool get fill => _settings.fill;
  Color get color => editor.activeColor;

  double get size => _settings.sizes[tool]!;
  (double, double) get sizeRange {
    final (min, max, _) = ImageEditorDrawSettings.sizeRanges[tool]!;
    return (min, max);
  }

  bool get usesColor =>
      tool == ImageEditorDrawTool.pen ||
      tool == ImageEditorDrawTool.marker ||
      tool == ImageEditorDrawTool.shapes;

  bool get hasSize => tool != ImageEditorDrawTool.blur;

  bool get capturesInput => isPicking || tool == ImageEditorDrawTool.blur;

  bool get showSnapHint =>
      isDrawing &&
      _hintShownThisStroke &&
      (tool == ImageEditorDrawTool.pen || tool == ImageEditorDrawTool.marker);

  List<Layer> get _layers => editor.activeHistory.layers;

  ImageEditorCensor? get _latestCensor => _layers.reversed
      .whereType<WidgetLayer>()
      .map((layer) => layer.widget)
      .whereType<ImageEditorCensor>()
      .firstOrNull;

  double get blurStrength {
    final censor = _latestCensor;
    if (censor == null) return _settings.blurStrength;
    final sigma = censor.censorConfigs.blurSigmaX;
    return ((sigma - _minBlurSigma) / (_maxBlurSigma - _minBlurSigma)).clamp(
      0.0,
      1.0,
    );
  }

  CensorConfigs get censorConfigs => _censorConfigsFor(blurStrength);

  CensorConfigs _censorConfigsFor(double strength) {
    final sigma = lerpDouble(_minBlurSigma, _maxBlurSigma, strength)!;
    return CensorConfigs(blurSigmaX: sigma, blurSigmaY: sigma);
  }

  bool get facesBlurred => _layers.any(_isFaceLayer);

  double get _stackScale => TransformHelper(
    mainBodySize: getValidSizeOrDefault(
      editor.mainBodySize,
      editor.editorBodySize,
    ),
    mainImageSize: getValidSizeOrDefault(
      editor.mainImageSize,
      editor.editorBodySize,
    ),
    editorBodySize: editor.editorBodySize,
    transformConfigs: editor.initialTransformConfigs,
  ).scale;

  Offset get _bodyCenter => editor.editorBodySize.center(Offset.zero);

  static bool isDrawingLayer(Layer layer) =>
      layer is PaintLayer ||
      (layer is WidgetLayer && layer.widget is ImageEditorCensor);

  bool _isFaceLayer(Layer layer) =>
      layer is WidgetLayer &&
      layer.widget is ImageEditorCensor &&
      (layer.widget as ImageEditorCensor).isFace;

  void selectTool(ImageEditorDrawTool tool) {
    if (tool == this.tool) return;
    cancelGesture();
    _settings.tool = tool;
    panel = ImageEditorDrawPanel.options;
    isPicking = false;
    _applyPaintSettings();
    unawaited(HapticFeedback.selectionClick());
    notifyListeners();
  }

  void selectShape(ImageEditorShape shape) {
    _settings.shape = shape;
    _applyPaintSettings();
    notifyListeners();
  }

  void toggleFill() {
    _settings.fill = !_settings.fill;
    editor.setFill(_settings.fill);
    notifyListeners();
  }

  void setColor(Color color) {
    _settings.color = color;
    editor.setColor(color);
    notifyListeners();
  }

  void setSize(double value) {
    _settings.sizes[tool] = value;
    if (usesColor) editor.setStrokeWidth(value);
    notifyListeners();
  }

  void setAdjustingSize(bool value) {
    if (isAdjustingSize == value) return;
    isAdjustingSize = value;
    notifyListeners();
  }

  void togglePanel(ImageEditorDrawPanel panel) {
    this.panel = this.panel == panel ? ImageEditorDrawPanel.options : panel;
    isPicking = false;
    notifyListeners();
  }

  void togglePicking() {
    cancelGesture();
    isPicking = !isPicking;
    pickedColor = null;
    pickPoint = null;
    notifyListeners();
  }

  void updatePick(Color color, Offset point) {
    pickedColor = color;
    pickPoint = point;
    notifyListeners();
  }

  void finishPick() {
    final color = pickedColor;
    if (color == null) return;
    isPicking = false;
    setColor(color);
  }

  Future<void> toggleFaces() async {
    if (isFindingFaces) return;
    cancelGesture();
    if (facesBlurred) {
      final removed = _layers.where(_isFaceLayer).toList();
      _commit(_layers.where((layer) => !_isFaceLayer(layer)).toList(), removed);
      return;
    }
    await _facesLoad;
    if (!editor.mounted) return;
    var boxes = _faceBoxes;
    if (boxes == null) {
      if (!_environment.canDetectFaces()) {
        _toast(editor.context.strings.imageEditorFacesNeedMachineLearning);
        return;
      }
      isFindingFaces = true;
      notifyListeners();
      try {
        boxes = _faceBoxes = await _environment.detectFaces();
      } catch (e, s) {
        _logger.warning("Could not find faces in the editor", e, s);
      } finally {
        isFindingFaces = false;
        if (editor.mounted) notifyListeners();
      }
      if (!editor.mounted) return;
      if (boxes == null) {
        _toast(editor.context.strings.imageEditorFacesUnavailable);
        return;
      }
    }
    final faces = [
      for (final box in boxes)
        if (_faceBounds(box) case final bounds?)
          _censorLayer(
            bounds: bounds,
            build: (bounds) => ImageEditorCensor.face(
              size: bounds.size,
              censorConfigs: censorConfigs,
            ),
          ),
    ];
    if (faces.isEmpty) {
      _toast(editor.context.strings.imageEditorNoFacesFound);
      return;
    }
    if (gestureActive) {
      _pendingFaces = faces;
    } else {
      _commit([..._layers, ...faces], const []);
    }
  }

  void _applyPendingFaces() {
    final faces = _pendingFaces;
    _pendingFaces = null;
    if (faces == null || !editor.mounted || facesBlurred) return;
    _commit([..._layers, ...faces], const []);
  }

  Rect? _faceBounds(FaceBox box) {
    final canvas = canvasContext?.findRenderObject();
    final image = _imageBox();
    if (canvas is! RenderBox || image == null) return null;
    if (!canvas.attached || !image.attached || !image.hasSize) return null;
    final toCanvas = image.getTransformTo(canvas);
    final size = image.size;
    Offset map(double x, double y) => MatrixUtils.transformPoint(
      toCanvas,
      Offset(x * size.width, y * size.height),
    );
    final face = boundsOf([
      map(box.x, box.y),
      map(box.x + box.width, box.y),
      map(box.x, box.y + box.height),
      map(box.x + box.width, box.y + box.height),
    ]);
    final visible =
        _visibleImageRect(image, canvas) ?? Offset.zero & canvas.size;
    if (!face.overlaps(visible)) return null;
    return face.inflate(max(face.width, face.height) * _faceMargin);
  }

  RenderBox? _imageBox() {
    RenderBox? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget is FilteredWidget) {
        final renderObject = element.renderObject;
        if (renderObject is RenderBox) found = renderObject;
        return;
      }
      element.visitChildren(visit);
    }

    editor.context.visitChildElements(visit);
    return found;
  }

  Rect? _visibleImageRect(RenderBox image, RenderBox canvas) {
    RenderObject? node = image.parent;
    while (node != null && node is! RenderClipRect && node is! RenderClipOval) {
      node = node.parent;
    }
    if (node is! RenderBox) return null;
    final clip = switch (node) {
      RenderClipRect(:final clipper) => clipper?.getClip(node.size),
      RenderClipOval(:final clipper) => clipper?.getClip(node.size),
      _ => null,
    };
    final local = clip ?? Offset.zero & node.size;
    final toCanvas = node.getTransformTo(canvas);
    return boundsOf([
      MatrixUtils.transformPoint(toCanvas, local.topLeft),
      MatrixUtils.transformPoint(toCanvas, local.topRight),
      MatrixUtils.transformPoint(toCanvas, local.bottomLeft),
      MatrixUtils.transformPoint(toCanvas, local.bottomRight),
    ]);
  }

  void _toast(String message) => _environment.showMessage(message);

  void beginStrength() => _strengthLayers = null;

  void setStrength(double value) {
    _settings.blurStrength = value;
    if (_layers.any(_isCensorLayer)) {
      final configs = _censorConfigsFor(value);
      for (final layer in _strengthLayers ??= _beginStrengthEdit()) {
        if (layer is WidgetLayer && layer.widget is ImageEditorCensor) {
          layer.widget = (layer.widget as ImageEditorCensor).copyWith(
            censorConfigs: configs,
          );
        }
      }
      editor.setState(() {});
    }
    notifyListeners();
  }

  List<Layer> _beginStrengthEdit() {
    final previous = [..._layers];
    _commit([for (final layer in previous) _copyCensor(layer)], const []);
    return _layers;
  }

  Layer _copyCensor(Layer layer) =>
      _isCensorLayer(layer) ? _copyManager.copyLayer(layer) : layer;

  bool _isCensorLayer(Layer layer) =>
      layer is WidgetLayer && layer.widget is ImageEditorCensor;

  void endStrength() => _strengthLayers = null;

  void done() {
    if (_isClosing) return;
    if (editor.initConfigs.convertToUint8List) {
      editor.done();
      return;
    }
    cancelGesture();
    _isClosing = true;
    final navigator = Navigator.of(editor.context);
    if (!editor.canUndo) {
      navigator.pop();
      return;
    }
    final originals = {
      for (final layer in editor.layers ?? <Layer>[]) layer.id: layer,
    };
    final scale = _stackScale;
    final layers = [
      for (final layer in _layers)
        if (isDrawingLayer(layer) && _hasChanged(layer, originals[layer.id]))
          layer
            ..offset *= scale
            ..scale *= scale,
    ];
    navigator.pop(
      PaintEditorResponse(
        layers: layers,
        removedLayers: editor.activeHistory.removedLayers,
      ),
    );
    editor.paintEditorCallbacks?.handleDone();
  }

  bool _hasChanged(Layer layer, Layer? original) {
    if (original == null) return true;
    return layer is WidgetLayer &&
        original is WidgetLayer &&
        !identical(layer.widget, original.widget);
  }

  void pointerDown(PointerDownEvent event) {
    _activePointers.add(event.pointer);
    if (_activePointers.length > 1) {
      if (!_multiTouch) {
        _multiTouch = true;
        cancelGesture();
      }
      return;
    }
    _multiTouch = false;
    _pointer = event.pointer;
    _downPoint = event.localPosition;
    _lastPoint = event.localPosition;
    gestureActive = true;
    final point = event.localPosition;
    if (isPicking) {
      notifyListeners();
      return;
    }
    switch (tool) {
      case ImageEditorDrawTool.pen || ImageEditorDrawTool.marker:
        _layerIdsAtDown = {for (final layer in _layers) layer.id};
        _hintShownThisStroke =
            _environment.snapHintsShown() < imageEditorSnapHintLimit;
        _restartHold(point);
      case ImageEditorDrawTool.shapes:
        break;
      case ImageEditorDrawTool.blur:
        blurPoints
          ..clear()
          ..add(point);
    }
    notifyListeners();
  }

  void pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer || _multiTouch) return;
    final point = event.localPosition;
    final last = _lastPoint!;
    if (!isPicking && (point - _downPoint!).distance > _drawSlop) {
      isDrawing = true;
    }
    if (isPicking) {
      _lastPoint = point;
      return;
    }
    switch (tool) {
      case ImageEditorDrawTool.pen || ImageEditorDrawTool.marker:
        if ((point - _holdAnchor!).distance > _holdSlop) {
          snappedShape = null;
          _restartHold(point);
        }
        _lastPoint = point;
      case ImageEditorDrawTool.shapes:
        _lastPoint = point;
      case ImageEditorDrawTool.blur:
        if ((point - last).distance >= 2) {
          blurPoints.add(point);
          _lastPoint = point;
        }
    }
    notifyListeners();
  }

  void pointerUp(PointerUpEvent event) {
    final isTracked = event.pointer == _pointer && !_multiTouch;
    _activePointers.remove(event.pointer);
    if (!isTracked) {
      _endMultiTouch();
      return;
    }
    if (isPicking) {
      finishPick();
      _resetGesture();
      notifyListeners();
      return;
    }
    switch (tool) {
      case ImageEditorDrawTool.pen || ImageEditorDrawTool.marker:
        final snapped = snappedShape;
        final layerIds = _layerIdsAtDown;
        if (snapped != null) {
          scheduleMicrotask(() => _applySnap(snapped, layerIds));
        }
        if (isDrawing && _hintShownThisStroke) {
          _environment.onSnapHintShown();
        }
      case ImageEditorDrawTool.shapes:
        break;
      case ImageEditorDrawTool.blur:
        if (blurPoints.isNotEmpty) _addBlurStroke([...blurPoints]);
    }
    _resetGesture();
    notifyListeners();
  }

  void pointerCancel(PointerCancelEvent event) {
    final isTracked = event.pointer == _pointer && !_multiTouch;
    _activePointers.remove(event.pointer);
    if (isTracked) {
      _resetGesture();
      notifyListeners();
      return;
    }
    _endMultiTouch();
  }

  void _endMultiTouch() {
    if (!_multiTouch || _activePointers.isNotEmpty) return;
    _multiTouch = false;
    notifyListeners();
  }

  void cancelGesture() {
    final hadGesture = gestureActive;
    _resetGesture();
    if (hadGesture) notifyListeners();
  }

  void _resetGesture() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _holdAnchor = null;
    snappedShape = null;
    _pointer = null;
    _downPoint = null;
    _lastPoint = null;
    gestureActive = false;
    isDrawing = false;
    _hintShownThisStroke = false;
    blurPoints.clear();
    pickedColor = null;
    pickPoint = null;
    if (_pendingFaces != null) scheduleMicrotask(_applyPendingFaces);
  }

  void _restartHold(Offset point) {
    _holdAnchor = point;
    _holdTimer?.cancel();
    _holdTimer = Timer(_holdToSnap, () {
      if (!editor.mounted || !gestureActive || _multiTouch) return;
      final shape = recognizeShape(
        editor.paintCtrl.offsets.whereType<Offset>().toList(),
      );
      if (shape == null) return;
      snappedShape = shape;
      unawaited(HapticFeedback.selectionClick());
      notifyListeners();
    });
  }

  void _applySnap(ImageEditorSnappedShape shape, Set<String> layerIdsAtDown) {
    if (!editor.mounted) return;
    final layers = _layers;
    final last = layers.lastOrNull;
    if (last is! PaintLayer ||
        layerIdsAtDown.contains(last.id) ||
        last.item.mode != PaintMode.freeStyle) {
      return;
    }
    final mode = switch (shape.kind) {
      ImageEditorSnapKind.line => PaintMode.line,
      ImageEditorSnapKind.rectangle => PaintMode.rect,
      ImageEditorSnapKind.ellipse => PaintMode.circle,
    };
    layers[layers.length - 1] = _paintLayer(
      PaintedModel(
        mode: mode,
        offsets: [shape.start, shape.end],
        erasedOffsets: [],
        color: last.item.color,
        strokeWidth: last.item.strokeWidth,
        fill: false,
        opacity: last.item.opacity,
      ),
      opacity: last.opacity,
    );
    editor.setState(() {});
  }

  PaintLayer _paintLayer(PaintedModel model, {required double opacity}) {
    final points = model.offsets.whereType<Offset>().toList();
    final bounds = boundsOf(points);
    final strokeOnly =
        model.mode == PaintMode.line ||
        model.mode == PaintMode.arrow ||
        model.mode.isFreeStyleMode ||
        !model.fill;
    final padding = strokeOnly ? model.strokeWidth : 0.0;
    final factor = 1 / _stackScale;
    return PaintLayer(
      item: model.copyWith(
        offsets: [
          for (final point in model.offsets)
            point == null
                ? null
                : point - bounds.topLeft + Offset(padding / 2, padding / 2),
        ],
      ),
      rawSize: Size(
        max(bounds.width + padding, model.strokeWidth),
        max(bounds.height + padding, model.strokeWidth),
      ),
      opacity: opacity,
      offset: (bounds.center - _bodyCenter) * factor,
      scale: factor,
    );
  }

  ({Rect bounds, ImageEditorCensor widget})? get blurPreview {
    if (blurPoints.isEmpty) return null;
    final radius = size / 2;
    final bounds = boundsOf(blurPoints).inflate(radius);
    return (
      bounds: bounds,
      widget: ImageEditorCensor.brush(
        size: bounds.size,
        censorConfigs: censorConfigs,
        points: [for (final point in blurPoints) point - bounds.topLeft],
        radius: radius,
      ),
    );
  }

  void _addBlurStroke(List<Offset> points) {
    final radius = size / 2;
    editor.addLayer(
      _censorLayer(
        bounds: boundsOf(points).inflate(radius),
        build: (bounds) => ImageEditorCensor.brush(
          size: bounds.size,
          censorConfigs: censorConfigs,
          points: [for (final point in points) point - bounds.topLeft],
          radius: radius,
        ),
      ),
    );
    editor.setState(() {});
  }

  WidgetLayer _censorLayer({
    required Rect bounds,
    required ImageEditorCensor Function(Rect bounds) build,
  }) {
    final factor = 1 / _stackScale;
    return WidgetLayer(
      widget: build(bounds),
      width: bounds.width,
      interaction: LayerInteraction(
        enableMove: false,
        enableScale: false,
        enableRotate: false,
        enableSelection: false,
        enableEdit: false,
      ),
      offset: (bounds.center - _bodyCenter) * factor,
      scale: factor,
    );
  }

  void _commit(List<Layer> layers, List<Layer> removed) {
    while (editor.canRedo) {
      editor.stateHistory.removeLast();
    }
    editor.stateHistory.add(
      PaintEditorResponse(
        layers: layers,
        removedLayers: [...editor.activeHistory.removedLayers, ...removed],
      ),
    );
    editor.historyPointer++;
    editor.setState(() {});
  }

  void _applyPaintSettings() {
    editor.setMode(_settings.paintMode);
    if (!usesColor) return;
    editor
      ..setStrokeWidth(size)
      ..setOpacity(_settings.opacity);
    if (tool == ImageEditorDrawTool.shapes) editor.setFill(fill);
  }

  Future<void> _loadFaces() async {
    try {
      final boxes = await _environment.loadFaces();
      if (!editor.mounted) return;
      _faceBoxes = boxes;
    } catch (e, s) {
      _logger.warning("Could not load faces for the editor", e, s);
    }
  }
}
