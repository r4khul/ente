import "dart:math" as math;

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/memories_demo.dart";

class ChangeLogVideoDemo extends StatelessWidget {
  const ChangeLogVideoDemo({super.key});

  static const _memory = [
    ChangeLogPhoto.duneSunset,
    ChangeLogPhoto.lakeSunset,
    ChangeLogPhoto.alpineLake,
    ChangeLogPhoto.milkyWay,
  ];
  static const List<ChangeLogPhoto> photos = _memory;
  static const _shareAt = 1.2;
  static const _exportFrom = 1.8;
  static const _exportTo = 4.8;
  static const _closeAt = 5.5;

  @override
  Widget build(BuildContext context) {
    return ChangeLogDeviceFrame(
      child: ChangeLogTimeline(
        seconds: 6.4,
        restAt: 3.6,
        builder: (context, t) {
          final sheet =
              changeLogSpan(
                t,
                _shareAt + 0.1,
                _shareAt + 0.55,
                changeLogExpoOut,
              ) -
              changeLogSpan(t, _closeAt, _closeAt + 0.35, Curves.easeInCubic);
          final share = ChangeLogTouchDot.tap(t, _shareAt);
          return Stack(
            fit: StackFit.expand,
            children: [
              ChangeLogMemoryViewer(
                photos: _memory,
                time: math.min(t, _shareAt),
                bottomBar: _viewerActions(context, share),
              ),
              if (sheet > 0 || t > _shareAt - 0.3 && t < _closeAt) ...[
                ColoredBox(
                  color: context.componentColors.specialScrim.withValues(
                    alpha: 0.55 * sheet,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionalTranslation(
                    translation: Offset(0, 1 - sheet),
                    child: _ExportSheet(time: t - _exportFrom),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _viewerActions(
    BuildContext context,
    ({double opacity, double scale}) touch,
  ) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Color(0x6B000000)],
      ),
    ),
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.lg,
        180,
        Spacing.lg,
        MediaQuery.paddingOf(context).bottom +
            Spacing.lg +
            ChangeLogDeviceFrame.overflow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const SizedBox.square(
            dimension: 48,
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedVolumeHigh,
                color: Colors.white,
                size: IconSizes.medium,
              ),
            ),
          ),
          SizedBox.square(
            dimension: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const HugeIcon(
                  icon: HugeIcons.strokeRoundedShare08,
                  color: Colors.white,
                ),
                ChangeLogTouchDot(opacity: touch.opacity, scale: touch.scale),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ExportSheet extends StatelessWidget {
  const _ExportSheet({required this.time});

  static const _slide = 2.2;
  static const _crossfade = 0.6;
  static const _aspect = 375 / 812;

  final double time;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final strings = context.strings;
    final progress = changeLogSpan(
      time,
      0,
      ChangeLogVideoDemo._exportTo - ChangeLogVideoDemo._exportFrom,
      Curves.easeInOut,
    );
    final height = math.min(236.0, MediaQuery.sizeOf(context).height * 0.28);
    return BottomSheetComponent(
      title: strings.creatingVideo,
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xl,
        Spacing.xl,
        Spacing.xl + ChangeLogDeviceFrame.overflow,
      ),
      showCloseButton: false,
      illustration: Container(
        width: height * _aspect,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.fillLight,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: colors.strokeFaint),
        ),
        child: _preview(time < 0 ? 0 : time),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            strings.keepEnteOpenUntilVideoIsReady,
            textAlign: TextAlign.center,
            style: TextStyles.body.copyWith(color: colors.textLight),
          ),
          const SizedBox(height: Spacing.xl),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  color: colors.primary,
                  backgroundColor: colors.fillLight,
                  borderRadius: BorderRadius.circular(Radii.xs),
                ),
              ),
              const SizedBox(width: Spacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 40),
                child: Text(
                  "${(progress * 100).floor()}%",
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyles.mini.copyWith(
                    color: colors.textBase,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        ButtonComponent(
          label: strings.cancel,
          variant: ButtonComponentVariant.secondary,
          onTap: () {},
        ),
      ],
    );
  }

  Widget _preview(double elapsed) {
    const photos = ChangeLogVideoDemo._memory;
    final current = elapsed ~/ _slide;
    final intoSlide = elapsed - current * _slide;
    final fade = current == 0 ? 1.0 : changeLogSpan(intoSlide, 0, _crossfade);
    Widget slide(int index, double since) {
      final t = Curves.easeInOut.transform(
        changeLogSpan(since, 0, _slide + _crossfade),
      );
      return Transform.scale(
        scale: 1 + 0.12 * (index.isEven ? t : 1 - t),
        child: ChangeLogSample(photos[index % photos.length]),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (fade < 1) slide(current - 1, _slide + intoSlide),
        Opacity(opacity: fade, child: slide(current, intoSlide)),
      ],
    );
  }
}
