import "dart:typed_data";

import "package:ente_components/ente_components.dart";
import "package:flutter/material.dart";
import "package:intl/intl.dart" show Intl, NumberFormat;

class BackupStatusThumbnail extends InheritedWidget {
  const BackupStatusThumbnail({
    required this.bytes,
    required super.child,
    super.key,
  });

  final Uint8List? bytes;

  @override
  bool updateShouldNotify(BackupStatusThumbnail oldWidget) =>
      bytes != oldWidget.bytes;
}

class BackupStatusIndicator extends StatelessWidget {
  const BackupStatusIndicator({
    required this.caption,
    required this.progress,
    required this.showPauseIcon,
    required this.done,
    super.key,
  });

  final String caption;
  final double? progress;
  final bool showPauseIcon;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final bytes = context
        .dependOnInheritedWidgetOfExactType<BackupStatusThumbnail>()
        ?.bytes;
    final compact = progress == null && !done;
    final captionText = Text(
      caption,
      key: ValueKey(caption),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: compact ? null : TextAlign.center,
      style: compact
          ? null
          : TextStyles.mini.copyWith(
              color: colors.textLight,
              fontWeight: FontWeight.w400,
            ),
    );
    final statusIcon = showPauseIcon
        ? Icons.pause_rounded
        : reducedMotion
        ? Icons.sync_rounded
        : null;

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: caption,
      value: _progressLabel(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact || bytes != null)
              _thumbnail(context, reducedMotion, bytes)
            else if (statusIcon != null)
              Icon(statusIcon, size: 18, color: colors.textLight)
            else
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.green,
                ),
              ),
            const SizedBox(width: Spacing.md),
            Flexible(
              child: compact
                  ? captionText
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: AnimatedSwitcher(
                            duration: reducedMotion
                                ? Duration.zero
                                : Duration(milliseconds: done ? 650 : 220),
                            switchInCurve: done
                                ? const Interval(
                                    300 / 650,
                                    1,
                                    curve: Curves.easeInOutCubic,
                                  )
                                : Curves.easeInOut,
                            switchOutCurve: Curves.easeInOut,
                            child: captionText,
                          ),
                        ),
                        const SizedBox(height: Spacing.xs),
                        SizedBox(
                          width:
                              MediaQuery.textScalerOf(context).scale(12) *
                              (152 / 12),
                          child: _progressBar(
                            context,
                            value: done ? 1 : progress!,
                            reducedMotion: reducedMotion,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String? _progressLabel(BuildContext context) {
    final fraction = progress;
    if (fraction == null) return null;
    final locale = Intl.verifiedLocale(
      Localizations.localeOf(context).toString(),
      NumberFormat.localeExists,
      onFailure: (_) => "en",
    );
    final value = fraction < 1 ? fraction.clamp(0.0, 0.99) : fraction;
    return NumberFormat.percentPattern(locale).format(value);
  }

  Widget _progressBar(
    BuildContext context, {
    required double value,
    required bool reducedMotion,
  }) {
    final colors = context.componentColors;
    final radius = BorderRadius.circular(Radii.xs);
    final fill = colors.green;
    return Container(
      height: 3,
      width: double.infinity,
      decoration: BoxDecoration(color: colors.strokeDark, borderRadius: radius),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: reducedMotion ? Duration.zero : Motion.slow,
        builder: (_, fraction, child) => FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: fraction,
          child: child,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [Color.lerp(fill, colors.specialWhite, 0.32)!, fill],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbnail(
    BuildContext context,
    bool reducedMotion,
    Uint8List? bytes,
  ) {
    final colors = context.componentColors;
    final side = (36 * MediaQuery.devicePixelRatioOf(context)).ceil();
    final photo = bytes == null
        ? null
        : _BackupPhoto(
            ResizeImage(
              MemoryImage(bytes),
              width: side,
              height: side,
              policy: ResizeImagePolicy.fit,
            ),
            reducedMotion: reducedMotion,
          );
    return SizedBox.square(
      dimension: 36,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.strokeFaint,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: photo,
          ),
          if (done)
            PositionedDirectional(
              top: -5,
              end: -5,
              child: _badge(context, reducedMotion),
            ),
        ],
      ),
    );
  }

  Widget _badge(BuildContext context, bool reducedMotion) {
    final colors = context.componentColors;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: reducedMotion ? 0 : 250),
      builder: (_, value, badge) => Opacity(opacity: value, child: badge),
      child: Container(
        width: 17,
        height: 17,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.green,
          shape: BoxShape.circle,
          border: Border.all(color: colors.backgroundBase, width: 1.5),
        ),
        child: Icon(Icons.check_rounded, size: 12, color: colors.specialWhite),
      ),
    );
  }
}

class _BackupPhoto extends StatefulWidget {
  _BackupPhoto(this.image, {required this.reducedMotion})
    : super(key: ValueKey(image));

  final ImageProvider image;
  final bool reducedMotion;

  @override
  State<_BackupPhoto> createState() => _BackupPhotoState();
}

class _BackupPhotoState extends State<_BackupPhoto> {
  @override
  void dispose() {
    widget.image.evict().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: widget.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 500),
    curve: Curves.easeInOutCubic,
    builder: (_, value, photo) => Opacity(
      opacity: value,
      child: Transform.scale(scale: 1.6 - 0.6 * value, child: photo),
    ),
    child: Image(
      image: widget.image,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}
