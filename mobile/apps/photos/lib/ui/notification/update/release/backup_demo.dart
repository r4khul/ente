import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:intl/intl.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/home_screen.dart";

class ChangeLogBackupDemo extends StatelessWidget {
  const ChangeLogBackupDemo({super.key});

  static const _photos = [
    ChangeLogPhoto.lakeSunset,
    ChangeLogPhoto.openSea,
    ChangeLogPhoto.paleDunes,
    ChangeLogPhoto.snowPeaks,
    ChangeLogPhoto.cityLights,
    ChangeLogPhoto.duneSunset,
    ChangeLogPhoto.blueRidges,
    ChangeLogPhoto.amberLake,
    ChangeLogPhoto.alpineLake,
    ChangeLogPhoto.peaksSunset,
    ChangeLogPhoto.seaSunset,
    ChangeLogPhoto.greenLake,
    ChangeLogPhoto.milkyWay,
    ChangeLogPhoto.warmRidges,
    ChangeLogPhoto.peaksDusk,
  ];
  static const List<ChangeLogPhoto> photos = _photos;
  static const _total = 24;
  static const _pending = 9;
  static const _firstAt = 0.5;
  static const _interval = 0.2;
  static const _logoAt = 5.2;

  @override
  Widget build(BuildContext context) {
    return ChangeLogDeviceFrame(
      child: ChangeLogTimeline(
        seconds: 6,
        restAt: 1.48,
        builder: (context, t) {
          final moved = ((t - _firstAt) / _interval).clamp(
            0.0,
            _pending.toDouble(),
          );
          final uploaded = moved.ceil();
          final completed = _total - _pending + uploaded;
          final logo =
              changeLogSpan(t, _logoAt, _logoAt + 0.25) +
              1 -
              changeLogSpan(t, 0, 0.25);
          return ChangeLogHomeScreen(
            photos: _photos,
            isBackedUp: (index) => index >= _pending - uploaded,
            center: Stack(
              alignment: Alignment.center,
              children: [
                if (logo < 1)
                  Opacity(
                    opacity: 1 - logo,
                    child: _BackupStatus(
                      photo: uploaded == 0
                          ? _photos[_pending]
                          : _photos[_pending - uploaded],
                      completed: completed,
                      total: _total,
                      progress: (_total - _pending + moved) / _total,
                      isDone: moved >= _pending,
                    ),
                  ),
                if (logo > 0)
                  Opacity(
                    opacity: logo.clamp(0.0, 1.0),
                    child: const ChangeLogHomeLogo(),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class ChangeLogHomeLogo extends StatelessWidget {
  const ChangeLogHomeLogo({super.key});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    "assets/ente-branding.svg",
    height: 15,
    colorFilter: ColorFilter.mode(
      context.componentColors.textBase,
      BlendMode.srcIn,
    ),
  );
}

class _BackupStatus extends StatelessWidget {
  const _BackupStatus({
    required this.photo,
    required this.completed,
    required this.total,
    required this.progress,
    required this.isDone,
  });

  final ChangeLogPhoto photo;
  final int completed;
  final int total;
  final double progress;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final strings = context.strings;
    final format = NumberFormat();
    final radius = BorderRadius.circular(Radii.xs);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 36,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: ChangeLogSample(photo),
              ),
              if (isDone)
                PositionedDirectional(
                  top: -5,
                  end: -5,
                  child: Container(
                    width: 17,
                    height: 17,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.green,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.backgroundBase,
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 12,
                      color: colors.specialWhite,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: Spacing.md),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isDone
                    ? strings.allMemoriesPreserved
                    : strings.syncProgress(
                        completed: format.format(completed),
                        total: format.format(total),
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyles.mini.copyWith(
                  color: colors.textLight,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: Spacing.xs),
              Container(
                height: 3,
                width: 152,
                decoration: BoxDecoration(
                  color: colors.strokeDark,
                  borderRadius: radius,
                ),
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: progress,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [
                          Color.lerp(colors.green, colors.specialWhite, 0.32)!,
                          colors.green,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
