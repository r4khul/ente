import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/material.dart";
import "package:hugeicons/hugeicons.dart";

const imageEditorControlSize = 48.0;
const imageEditorPillRadius = 25.0;
const imageEditorHueColors = [
  Color(0xFFFF0000),
  Color(0xFFFFFF00),
  Color(0xFF00FF00),
  Color(0xFF00FFFF),
  Color(0xFF0000FF),
  Color(0xFFFF00FF),
  Color(0xFFFF0000),
];

List<(Color, String)> imageEditorSwatches(BuildContext context) {
  final strings = context.strings;
  final colors = context.componentColors;
  return [
    (Colors.black, strings.black),
    (Colors.white, strings.imageEditorWhite),
    (colors.blue, strings.imageEditorBlue),
    (colors.warning, strings.imageEditorRed),
    (colors.green, strings.imageEditorGreen),
    (colors.caution, strings.imageEditorOrange),
    (colors.accentPink, strings.imageEditorPink),
    (colors.accentTeal, strings.imageEditorTeal),
    (colors.purple, strings.imageEditorPurple),
  ];
}

class ImageEditorBarButton extends StatelessWidget {
  const ImageEditorBarButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.child,
    this.isSelected,
    this.width = imageEditorControlSize,
    this.restingColor,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final List<List<dynamic>>? icon;
  final Widget? child;
  final bool? isSelected;
  final double? width;
  final Color? restingColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isSelected = this.isSelected ?? false;
    final onTap = enabled ? this.onTap : null;
    return Semantics(
      button: true,
      enabled: enabled ? null : false,
      selected: this.isSelected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Center(
            widthFactor: 1,
            child: Container(
              width: width,
              height: imageEditorControlSize,
              constraints: const BoxConstraints(
                minWidth: imageEditorControlSize,
              ),
              padding: width == null
                  ? const EdgeInsets.symmetric(horizontal: Spacing.lg)
                  : null,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected
                    ? colors.fillBase.withValues(alpha: 0.9)
                    : restingColor ?? colors.fillLight,
                borderRadius: BorderRadius.circular(imageEditorPillRadius),
              ),
              child:
                  child ??
                  HugeIcon(
                    icon: icon!,
                    size: IconSizes.small,
                    color: !enabled
                        ? colors.textLight
                        : isSelected
                        ? colors.textReverse
                        : colors.iconColor,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class ImageEditorSwatchStrip extends StatefulWidget {
  const ImageEditorSwatchStrip({
    super.key,
    required this.color,
    required this.onSelected,
  });

  final Color color;
  final ValueChanged<Color> onSelected;

  @override
  State<ImageEditorSwatchStrip> createState() => _ImageEditorSwatchStripState();
}

class _ImageEditorSwatchStripState extends State<ImageEditorSwatchStrip> {
  var _atStart = true;
  var _atEnd = true;

  bool _updateFades(ScrollMetrics metrics) {
    final atStart = metrics.extentBefore <= 0;
    final atEnd = metrics.extentAfter <= 0;
    if (atStart != _atStart || atEnd != _atEnd) {
      setState(() {
        _atStart = atStart;
        _atEnd = atEnd;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Container(
      height: imageEditorControlSize,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(imageEditorPillRadius),
      ),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _updateFades(notification.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) => _updateFades(notification.metrics),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                _atStart ? Colors.white : Colors.transparent,
                Colors.white,
                Colors.white,
                _atEnd ? Colors.white : Colors.transparent,
              ],
              stops: const [0, 0.1, 0.9, 1],
            ).createShader(rect, textDirection: Directionality.of(context)),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
              children: [
                for (final (swatch, name) in imageEditorSwatches(context))
                  _Swatch(
                    color: swatch,
                    label: name,
                    isSelected: widget.color == swatch,
                    onTap: () => widget.onSelected(swatch),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ImageEditorCustomColorButton extends StatelessWidget {
  const ImageEditorCustomColorButton({
    super.key,
    required this.isSelected,
    required this.onTap,
  });

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ImageEditorBarButton(
      label: context.strings.imageEditorCustomColor,
      onTap: onTap,
      child: ImageEditorSwatchRing(
        isSelected: isSelected,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: imageEditorHueColors),
          ),
        ),
      ),
    );
  }
}

class ImageEditorCloseButton extends StatelessWidget {
  const ImageEditorCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ImageEditorBarButton(
      label: context.strings.close,
      icon: HugeIcons.strokeRoundedCancel01,
      onTap: onTap,
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: onTap,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: imageEditorControlSize,
            child: Center(
              child: ImageEditorSwatchRing(
                isSelected: isSelected,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.componentColors.strokeFaint,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ImageEditorSwatchRing extends StatelessWidget {
  const ImageEditorSwatchRing({
    super.key,
    required this.isSelected,
    required this.child,
  });

  final bool isSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected
              ? context.componentColors.fillBase
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: child,
    );
  }
}
