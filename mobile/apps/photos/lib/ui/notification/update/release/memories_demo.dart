import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_icons/ente_icons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:intl/intl.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/backup_demo.dart";
import "package:photos/ui/notification/update/release/home_screen.dart";

class ChangeLogMemoriesDemo extends StatelessWidget {
  const ChangeLogMemoriesDemo({super.key});

  static const _photos = [
    ChangeLogPhoto.openSea,
    ChangeLogPhoto.peaksSunset,
    ChangeLogPhoto.blueRidges,
    ChangeLogPhoto.paleDunes,
    ChangeLogPhoto.snowPeaks,
    ChangeLogPhoto.seaSunset,
    ChangeLogPhoto.cityLights,
    ChangeLogPhoto.greenLake,
    ChangeLogPhoto.warmRidges,
    ChangeLogPhoto.amberLake,
    ChangeLogPhoto.peaksDusk,
    ChangeLogPhoto.alpineLake,
    ChangeLogPhoto.duneSunset,
    ChangeLogPhoto.milkyWay,
    ChangeLogPhoto.lakeSunset,
  ];
  static const _memory = [
    ChangeLogPhoto.milkyWay,
    ChangeLogPhoto.alpineLake,
    ChangeLogPhoto.duneSunset,
    ChangeLogPhoto.lakeSunset,
  ];
  static const _covers = [
    ChangeLogPhoto.milkyWay,
    ChangeLogPhoto.lakeSunset,
    ChangeLogPhoto.duneSunset,
  ];
  static const _openAt = 0.85;
  static const _closeAt = 8.8;
  static const List<ChangeLogPhoto> photos = [..._memory, ..._photos];

  @override
  Widget build(BuildContext context) {
    return ChangeLogDeviceFrame(
      child: LayoutBuilder(
        builder: (context, constraints) => ChangeLogTimeline(
          seconds: 9.4,
          restAt: 2,
          builder: (context, t) {
            final screen = Offset.zero & constraints.biggest;
            final top =
                MediaQuery.paddingOf(context).top +
                ChangeLogHomeScreen.headerHeight +
                _MemoryStrip.topPadding;
            final card = Rect.fromLTWH(
              _MemoryStrip.gap,
              top,
              _MemoryStrip.cardSize.width,
              _MemoryStrip.cardSize.height,
            );
            final open =
                changeLogSpan(
                  t,
                  _openAt + 0.05,
                  _openAt + 0.5,
                  changeLogExpoOut,
                ) -
                changeLogSpan(
                  t,
                  _closeAt,
                  _closeAt + 0.4,
                  Curves.easeInOutCubic,
                );
            final tap = ChangeLogTouchDot.tap(t, _openAt);
            return Stack(
              children: [
                if (open < 1)
                  const Positioned.fill(
                    child: ChangeLogHomeScreen(
                      center: ChangeLogHomeLogo(),
                      strip: _MemoryStrip(covers: _covers),
                      photos: _photos,
                    ),
                  ),
                if (open > 0)
                  Positioned.fromRect(
                    rect: Rect.lerp(card, screen, open)!,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        _MemoryStrip.radius * (1 - open),
                      ),
                      child: OverflowBox(
                        minWidth: screen.width,
                        maxWidth: screen.width,
                        minHeight: screen.height,
                        maxHeight: screen.height,
                        child: ChangeLogMemoryViewer(
                          photos: _memory,
                          time: t - _openAt - 0.4,
                          chrome: changeLogSpan(open, 0.7, 1),
                        ),
                      ),
                    ),
                  ),
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: card.center,
                    width: ChangeLogTouchDot.size,
                    height: ChangeLogTouchDot.size,
                  ),
                  child: ChangeLogTouchDot(
                    opacity: tap.opacity,
                    scale: tap.scale,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MemoryStrip extends StatelessWidget {
  const _MemoryStrip({required this.covers});

  static const topPadding = 12.0;
  static const gap = 5.0;
  static const radius = 18.0;
  static const cardSize = Size(145, 145 * 42 / 29);

  final List<ChangeLogPhoto> covers;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final titles = [
      strings.lastYearsTrip,
      strings.thisWeekXYearsAgo(count: 3),
      strings.onThisDay,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: topPadding, bottom: 10),
      child: SizedBox(
        height: cardSize.height + 2,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: gap / 2),
          scrollDirection: Axis.horizontal,
          children: [
            for (final (index, cover) in covers.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: gap / 2),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _card(cover, titles[index]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(ChangeLogPhoto cover, String title) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: SizedBox.fromSize(
      size: cardSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ChangeLogSample(cover),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.72),
                ],
                stops: const [0.53663, 0.89955],
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.bottomStart,
            child: Padding(
              padding: const EdgeInsets.all(Spacing.lg),
              child: Text(
                title,
                maxLines: 3,
                style: const TextStyle(
                  fontSize: 14,
                  height: 16 / 14,
                  fontFamily: TextStyles.outfitFontFamily,
                  package: TextStyles.fontPackage,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ChangeLogMemoryViewer extends StatelessWidget {
  const ChangeLogMemoryViewer({
    required this.photos,
    required this.time,
    this.chrome = 1,
    this.bottomBar,
    super.key,
  });

  static const _slide = 1.9;
  static const _crossfade = 0.8;

  final List<ChangeLogPhoto> photos;
  final double time;
  final double chrome;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final elapsed = time < 0 ? 0.0 : time;
    final current = (elapsed ~/ _slide).clamp(0, photos.length - 1);
    final intoSlide = elapsed - current * _slide;
    final fade = current == 0 ? 1.0 : changeLogSpan(intoSlide, 0, _crossfade);
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (fade < 1) _photo(current - 1, _slide + intoSlide),
          Opacity(opacity: fade, child: _photo(current, intoSlide)),
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: double.infinity,
              height: MediaQuery.paddingOf(context).top + 104,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xB8000000),
                      Color(0x70000000),
                      Colors.transparent,
                    ],
                    stops: [0, 0.6, 1],
                  ),
                ),
              ),
            ),
          ),
          Opacity(
            opacity: chrome,
            child: _header(context, current, intoSlide / _slide),
          ),
          if (bottomBar case final bar?)
            Align(alignment: Alignment.bottomCenter, child: bar),
        ],
      ),
    );
  }

  Widget _photo(int index, double elapsed) {
    final t = Curves.easeInOut.transform(
      changeLogSpan(elapsed, 0, _slide + _crossfade),
    );
    final zoom = index.isEven ? t : 1 - t;
    return ClipRect(
      child: Transform.scale(
        key: ValueKey(index),
        scale: 1 + 0.10 * zoom,
        alignment: Alignment(0, index.isEven ? 0.2 : -0.2),
        child: ChangeLogSample(photos[index]),
      ),
    );
  }

  Widget _header(BuildContext context, int current, double progress) {
    final locale = Localizations.localeOf(context).languageCode;
    final now = DateTime.now();
    final date = DateFormat.yMMMd(
      locale,
    ).format(DateTime(now.year - 1, 8, 14 + current));
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.lg,
        MediaQuery.paddingOf(context).top + Spacing.md,
        Spacing.lg,
        0,
      ),
      child: Column(
        children: [
          Row(
            spacing: 10,
            children: [
              for (var index = 0; index < photos.length; index++)
                Expanded(
                  child: LinearProgressIndicator(
                    value: index < current
                        ? 1
                        : index == current
                        ? progress.clamp(0.0, 1.0)
                        : 0,
                    backgroundColor: Colors.white.withValues(alpha: 0.4),
                    color: Colors.white,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedCancel01,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.strings.lastYearsTrip,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.display3.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              date,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.mini.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const CustomPaint(
                            size: Size(4, 8),
                            painter: _ChevronPainter(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox.square(
                  dimension: 48,
                  child: Icon(EnteIcons.favoriteStroke, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0.5, 0.5)
      ..lineTo(size.width - 0.5, size.height / 2)
      ..lineTo(0.5, size.height - 0.5),
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) => false;
}
