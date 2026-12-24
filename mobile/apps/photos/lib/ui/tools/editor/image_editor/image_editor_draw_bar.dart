import "dart:math";

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:hugeicons/hugeicons.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_app_bar.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_bar_controls.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_color_picker.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_constants.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_draw_canvas.dart";
import "package:photos/ui/tools/editor/image_editor/image_editor_draw_controller.dart";
import "package:pro_image_editor/pro_image_editor.dart";

const _trayPadding = Spacing.xs;
final _trayWidth =
    _trayPadding * 2 +
    (imageEditorControlSize + Spacing.xs) *
        (ImageEditorShape.values.length + 1) +
    Spacing.sm * 2 +
    1;

PaintEditorConfigs imageEditorPaintConfigs(
  BuildContext context, {
  required ImageEditorDrawEnvironment environment,
  required SystemUiOverlayStyle uiOverlayStyle,
}) {
  final colors = context.componentColors;
  final settings = ImageEditorDrawSettings.instance;
  ImageEditorDrawController controllerOf(PaintEditorState editor) =>
      ImageEditorDrawController.of(editor, environment);
  return PaintEditorConfigs(
    initialPaintMode: settings.paintMode,
    isInitiallyFilled: settings.fill,
    customPathBuilders: const {
      PaintMode.freeStyle: ImageEditorSmoothPathBuilder.new,
      PaintMode.custom1: ImageEditorTrianglePathBuilder.new,
    },
    style: PaintEditorStyle(
      initialColor: settings.color ?? colors.caution,
      initialStrokeWidth: settings.sizes[settings.tool]!,
      initialOpacity: settings.opacity,
      background: colors.backgroundBase,
      uiOverlayStyle: uiOverlayStyle,
    ),
    widgets: PaintEditorWidgets(
      appBar: (editor, rebuildStream) {
        final controller = controllerOf(editor);
        return ReactiveAppbar(
          stream: rebuildStream,
          builder: (context) => PreferredSize(
            preferredSize: const Size.fromHeight(kToolbarHeight),
            child: _DrawChrome(
              controller: controller,
              child: ImageEditorAppBar(
                enableRedo: editor.canRedo,
                enableUndo: editor.canUndo,
                key: const Key('image_editor_app_bar'),
                redo: () => editor.redoAction(),
                undo: () => editor.undoAction(),
                configs: editor.configs,
                done: controller.done,
                close: () => editor.close(),
              ),
            ),
          ),
        );
      },
      colorPicker: (_, _, _, _) => null,
      bottomBar: (editor, rebuildStream) => ReactiveWidget(
        stream: rebuildStream,
        builder: (context) =>
            ImageEditorDrawBar(controller: controllerOf(editor)),
      ),
      bodyItemsRecorded: (editor, rebuildStream) => [
        ReactiveWidget(
          stream: rebuildStream,
          builder: (_) =>
              ImageEditorDrawCanvas(controller: controllerOf(editor)),
        ),
      ],
      bodyItems: (editor, rebuildStream) => [
        ReactiveWidget(
          stream: rebuildStream,
          builder: (_) => ImageEditorDrawHint(controller: controllerOf(editor)),
        ),
      ],
    ),
  );
}

class _DrawChrome extends StatelessWidget {
  const _DrawChrome({required this.controller, required this.child});

  final ImageEditorDrawController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) => IgnorePointer(
        ignoring: controller.gestureActive,
        child: AnimatedOpacity(
          opacity: controller.isDrawing ? 0 : 1,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Motion.standard,
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class ImageEditorDrawBar extends StatefulWidget {
  const ImageEditorDrawBar({super.key, required this.controller});

  final ImageEditorDrawController controller;

  @override
  State<ImageEditorDrawBar> createState() => _ImageEditorDrawBarState();
}

class _ImageEditorDrawBarState extends State<ImageEditorDrawBar> {
  final _shapeTray = OverlayPortalController();
  Color? _hueColor;
  var _hue = 0.5;

  ImageEditorDrawController get _controller => widget.controller;

  double _initialHue(Color color) {
    final hsv = HSVColor.fromColor(color);
    return hsv.saturation == 0 ? 0.5 : hsv.hue / 360;
  }

  void _selectTool(ImageEditorDrawTool tool) {
    if (tool == ImageEditorDrawTool.shapes &&
        _controller.tool == ImageEditorDrawTool.shapes) {
      setState(_shapeTray.toggle);
      return;
    }
    if (_shapeTray.isShowing) setState(_shapeTray.hide);
    _controller.selectTool(tool);
  }

  void _selectHue(double value) {
    final color = HSVColor.fromAHSV(1, value * 360, 1, 1).toColor();
    _hue = value;
    _hueColor = color;
    _controller.setColor(color);
  }

  @override
  Widget build(BuildContext context) {
    return _DrawChrome(
      controller: _controller,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => BottomAppBar(
          height: editorBottomBarHeight,
          padding: EdgeInsets.zero,
          child: FadeInUp(
            duration: fadeInDuration,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTools(context),
                      const SizedBox(height: Spacing.lg),
                      SizedBox(
                        height: imageEditorControlSize,
                        child: _buildOptions(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTools(BuildContext context) {
    final strings = context.strings;
    final colors = context.componentColors;
    final tools = [
      (
        ImageEditorDrawTool.pen,
        strings.imageEditorPen,
        HugeIcons.strokeRoundedPen01,
      ),
      (
        ImageEditorDrawTool.marker,
        strings.imageEditorMarker,
        HugeIcons.strokeRoundedHighlighter,
      ),
      (
        ImageEditorDrawTool.shapes,
        strings.imageEditorShapes,
        HugeIcons.strokeRoundedSquare,
      ),
      (
        ImageEditorDrawTool.blur,
        strings.imageEditorBlur,
        HugeIcons.strokeRoundedBlur,
      ),
    ];
    return Container(
      height: imageEditorControlSize,
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(imageEditorPillRadius),
      ),
      child: Row(
        children: [
          for (final (tool, label, icon) in tools)
            Expanded(
              child: tool == ImageEditorDrawTool.shapes
                  ? OverlayPortal.overlayChildLayoutBuilder(
                      controller: _shapeTray,
                      overlayChildBuilder: _buildShapeTray,
                      child: _buildTool(tool, label, icon),
                    )
                  : _buildTool(tool, label, icon),
            ),
        ],
      ),
    );
  }

  Widget _buildTool(
    ImageEditorDrawTool tool,
    String label,
    List<List<dynamic>> icon,
  ) {
    final colors = context.componentColors;
    final isSelected = _controller.tool == tool;
    final foreground = isSelected ? colors.textReverse : colors.iconColor;
    final isShapes = tool == ImageEditorDrawTool.shapes;
    return _Pressable(
      label: label,
      isSelected: isSelected,
      onTap: () => _selectTool(tool),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          isShapes
              ? _ShapeIcon(shape: _controller.shape, color: foreground)
              : HugeIcon(icon: icon, size: IconSizes.small, color: foreground),
          if (isShapes && isSelected) ...[
            const SizedBox(width: Spacing.xs),
            HugeIcon(
              icon: _shapeTray.isShowing
                  ? HugeIcons.strokeRoundedArrowDown01
                  : HugeIcons.strokeRoundedArrowUp01,
              size: IconSizes.tiny,
              color: foreground,
            ),
          ],
        ],
      ),
    );
  }

  String _shapeLabel(ImageEditorShape shape) => switch (shape) {
    ImageEditorShape.rectangle => context.strings.imageEditorRectangle,
    ImageEditorShape.ellipse => context.strings.imageEditorEllipse,
    ImageEditorShape.triangle => context.strings.imageEditorTriangle,
    ImageEditorShape.line => context.strings.imageEditorLine,
    ImageEditorShape.arrow => context.strings.imageEditorArrow,
  };

  Widget _buildShapeTray(BuildContext context, OverlayChildLayoutInfo info) {
    final colors = context.componentColors;
    final padding = MediaQueryData.fromView(View.of(context)).padding;
    final button = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    final minLeft = padding.left + Spacing.sm;
    final available =
        info.overlaySize.width - padding.horizontal - Spacing.sm * 2;
    final width = min(_trayWidth, max(0.0, available));
    final maxLeft = max(
      minLeft,
      info.overlaySize.width - padding.right - width - Spacing.sm,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(_shapeTray.hide),
          ),
        ),
        Positioned(
          left: (button.center.dx - width / 2).clamp(minLeft, maxLeft),
          bottom: info.overlaySize.height - button.top + Spacing.sm,
          width: width,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Container(
                padding: const EdgeInsets.all(_trayPadding),
                decoration: BoxDecoration(
                  color: colors.fillLight,
                  border: Border.all(color: colors.strokeFaint),
                  borderRadius: BorderRadius.circular(
                    imageEditorPillRadius + _trayPadding,
                  ),
                  boxShadow: Shadows.soft,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Spacing.xs,
                  children: [
                    for (final shape in ImageEditorShape.values)
                      ImageEditorBarButton(
                        label: _shapeLabel(shape),
                        isSelected: _controller.shape == shape,
                        restingColor: Colors.transparent,
                        onTap: () {
                          _controller.selectShape(shape);
                          setState(_shapeTray.hide);
                        },
                        child: _ShapeIcon(
                          shape: shape,
                          color: _controller.shape == shape
                              ? colors.textReverse
                              : colors.iconColor,
                        ),
                      ),
                    Container(
                      width: 1,
                      height: IconSizes.medium,
                      margin: const EdgeInsets.symmetric(
                        horizontal: Spacing.sm,
                      ),
                      color: colors.strokeFaint,
                    ),
                    ImageEditorBarButton(
                      label: context.strings.imageEditorFillShape,
                      icon: HugeIcons.strokeRoundedPaintBucket,
                      isSelected: _controller.fill,
                      restingColor: Colors.transparent,
                      onTap: _controller.toggleFill,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOptions(BuildContext context) {
    final controller = _controller;
    if (controller.panel == ImageEditorDrawPanel.size && controller.hasSize) {
      return Row(
        children: [
          _buildSizeButton(context),
          const SizedBox(width: Spacing.sm),
          Expanded(child: _buildSizeSlider(context)),
        ],
      );
    }
    if (controller.usesColor &&
        controller.panel == ImageEditorDrawPanel.customColor) {
      return _buildCustomColor(context);
    }
    return switch (controller.tool) {
      ImageEditorDrawTool.pen ||
      ImageEditorDrawTool.marker ||
      ImageEditorDrawTool.shapes => _buildColors(context),
      ImageEditorDrawTool.blur => _buildBlurOptions(context),
    };
  }

  Widget _buildStrengthSlider(BuildContext context) {
    return _BarSlider(
      label: context.strings.imageEditorStrength,
      value: _controller.blurStrength,
      min: 0,
      max: 1,
      thumb: context.componentColors.textLight,
      format: (value) => "${(value * 100).round()}%",
      onStart: _controller.beginStrength,
      onChanged: _controller.setStrength,
      onEnd: _controller.endStrength,
    );
  }

  Widget _buildSizeSlider(BuildContext context) {
    final (min, max) = _controller.sizeRange;
    return _BarSlider(
      label: context.strings.imageEditorSize,
      value: _controller.size,
      min: min,
      max: max,
      thumb: _controller.color,
      format: (value) => value.round().toString(),
      onStart: () => _controller.setAdjustingSize(true),
      onChanged: _controller.setSize,
      onEnd: () => _controller.setAdjustingSize(false),
    );
  }

  Widget _buildSizeButton(BuildContext context) {
    return ImageEditorBarButton(
      label: context.strings.imageEditorSize,
      isSelected: _controller.panel == ImageEditorDrawPanel.size,
      onTap: () => _controller.togglePanel(ImageEditorDrawPanel.size),
      child: _SizeDot(controller: _controller),
    );
  }

  Widget _buildColors(BuildContext context) {
    final color = _controller.color;
    return Row(
      children: [
        _buildSizeButton(context),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: ImageEditorSwatchStrip(
            color: color,
            onSelected: _controller.setColor,
          ),
        ),
        const SizedBox(width: Spacing.sm),
        ImageEditorCustomColorButton(
          isSelected: !imageEditorSwatches(
            context,
          ).any((swatch) => swatch.$1 == color),
          onTap: () =>
              _controller.togglePanel(ImageEditorDrawPanel.customColor),
        ),
      ],
    );
  }

  Widget _buildCustomColor(BuildContext context) {
    final color = _controller.color;
    if (color != _hueColor) {
      _hue = _initialHue(color);
      _hueColor = null;
    }
    return Row(
      children: [
        ImageEditorBarButton(
          label: context.strings.imageEditorPickColor,
          icon: HugeIcons.strokeRoundedColorPicker,
          isSelected: _controller.isPicking,
          onTap: _controller.togglePicking,
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: ImageEditorColorPicker(
            value: _hue,
            semanticLabel: context.strings.imageEditorCustomColor,
            onChangeStart: _selectHue,
            onChanged: _selectHue,
            padding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(width: Spacing.sm),
        ImageEditorCloseButton(
          onTap: () =>
              _controller.togglePanel(ImageEditorDrawPanel.customColor),
        ),
      ],
    );
  }

  Widget _buildBlurOptions(BuildContext context) {
    final strings = context.strings;
    final colors = context.componentColors;
    final facesSelected = _controller.facesBlurred;
    final facesColor = facesSelected ? colors.textReverse : colors.iconColor;
    return Row(
      children: [
        Expanded(child: _buildStrengthSlider(context)),
        const SizedBox(width: Spacing.sm),
        ImageEditorBarButton(
          label: strings.imageEditorBlurFaces,
          width: null,
          isSelected: facesSelected,
          enabled: !_controller.isFindingFaces,
          onTap: _controller.toggleFaces,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _controller.isFindingFaces
                  ? SizedBox.square(
                      dimension: IconSizes.small,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.iconColor,
                      ),
                    )
                  : HugeIcon(
                      icon: HugeIcons.strokeRoundedFaceId,
                      size: IconSizes.small,
                      color: facesColor,
                    ),
              const SizedBox(width: Spacing.xs),
              Text(
                strings.imageEditorFaces,
                maxLines: 1,
                style: TextStyles.body.copyWith(color: facesColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ShapeIcon extends StatelessWidget {
  const _ShapeIcon({required this.shape, required this.color});

  final ImageEditorShape shape;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final icon = HugeIcon(
      icon: switch (shape) {
        ImageEditorShape.rectangle => HugeIcons.strokeRoundedSquare,
        ImageEditorShape.ellipse => HugeIcons.strokeRoundedCircle,
        ImageEditorShape.triangle => HugeIcons.strokeRoundedTriangle,
        ImageEditorShape.line => HugeIcons.strokeRoundedMinusSign,
        ImageEditorShape.arrow => HugeIcons.strokeRoundedArrowUpRight01,
      },
      size: IconSizes.small,
      color: color,
    );
    return shape == ImageEditorShape.line
        ? Transform.rotate(angle: -pi / 4, child: icon)
        : icon;
  }
}

class _Pressable extends StatelessWidget {
  const _Pressable({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Motion.quick,
            height: imageEditorControlSize,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.fillBase.withValues(alpha: 0.9)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(imageEditorPillRadius),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SizeDot extends StatelessWidget {
  const _SizeDot({required this.controller});

  final ImageEditorDrawController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final (min, max) = controller.sizeRange;
    final diameter =
        4 +
        (controller.size - min) / (max - min).clamp(1, double.infinity) * 20;
    return SizedBox.square(
      dimension: diameter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: controller.tool == ImageEditorDrawTool.marker
              ? controller.color.withValues(alpha: imageEditorMarkerOpacity)
              : controller.color,
          border: Border.all(color: colors.strokeDark),
        ),
      ),
    );
  }
}

class _BarSlider extends StatelessWidget {
  const _BarSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.thumb,
    required this.format,
    required this.onStart,
    required this.onChanged,
    required this.onEnd,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color? thumb;
  final String Function(double value) format;
  final VoidCallback onStart;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Container(
      height: imageEditorControlSize,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(imageEditorPillRadius),
      ),
      child: Semantics(
        label: label,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 14,
            trackShape: _WedgeTrackShape(colors.strokeDark),
            thumbShape: _SizeThumbShape(thumb, colors.specialWhite),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 0),
            activeTrackColor: Colors.transparent,
            inactiveTrackColor: Colors.transparent,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            semanticFormatterCallback: format,
            onChangeStart: (_) => onStart(),
            onChanged: onChanged,
            onChangeEnd: (_) => onEnd(),
          ),
        ),
      ),
    );
  }
}

class _WedgeTrackShape extends SliderTrackShape {
  const _WedgeTrackShape(this.color);

  final Color color;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight!;
    const inset = 16.0;
    return Rect.fromLTWH(
      offset.dx + inset,
      offset.dy + (parentBox.size.height - height) / 2,
      parentBox.size.width - inset * 2,
      height,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    final thin = rect.height * 0.15;
    final isRtl = textDirection == TextDirection.rtl;
    final narrow = isRtl ? rect.right : rect.left;
    final wide = isRtl ? rect.left : rect.right;
    final path = Path()
      ..moveTo(narrow, rect.center.dy - thin / 2)
      ..lineTo(wide, rect.top)
      ..lineTo(wide, rect.bottom)
      ..lineTo(narrow, rect.center.dy + thin / 2)
      ..close();
    context.canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.fill,
    );
  }
}

class _SizeThumbShape extends SliderComponentShape {
  const _SizeThumbShape(this.fill, this.border);

  final Color? fill;
  final Color border;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(28, 28);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    if (fill != null) {
      canvas.drawCircle(center, 11, Paint()..color = fill!);
    }
    canvas.drawCircle(
      center,
      13,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }
}
