import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/album_screen.dart";
import "package:photos/ui/viewer/photobook/preview_book.dart";

class ChangeLogPhotobookDemo extends StatelessWidget {
  const ChangeLogPhotobookDemo({super.key});

  static final List<ChangeLogPhoto> photos = [
    ...ChangeLogAlbumScreen.photos,
    for (final slots in _PhotobookSheet._pages)
      for (final slot in slots) slot.photo,
  ];

  static const _openAt = 1.0;
  static const _openedAt = _openAt + 0.65;
  static const _closeAt = 7.0;

  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return ChangeLogDeviceFrame(
      child: ChangeLogTimeline(
        seconds: 7.6,
        restAt: _openedAt,
        builder: (context, t) {
          final sheet =
              changeLogSpan(t, _openAt + 0.05, _openedAt, changeLogExpoOut) -
              changeLogSpan(t, _closeAt, _closeAt + 0.35, Curves.easeInCubic);
          final tap = ChangeLogTouchDot.tap(t, _openAt);
          return MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: still || t < _openedAt),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ChangeLogAlbumScreen(touch: tap),
                if (sheet > 0 || t > _openAt - 0.3 && t < _closeAt) ...[
                  ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.6 * sheet)),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionalTranslation(
                      translation: Offset(0, 1 - sheet),
                      child: const _PhotobookSheet(),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

typedef _Slot = ({ChangeLogPhoto photo, Rect frame});

class _PhotobookSheet extends StatelessWidget {
  const _PhotobookSheet();

  static const _wordmark = "packages/ente_components/assets/ente_wordmark.svg";
  static const _scale = ChangeLogDeviceFrame.screenWidth / 786;
  static const _stageHeight = 688 * _scale;

  static const _pages = <List<_Slot>>[
    [(photo: ChangeLogAlbumScreen.cover, frame: Rect.fromLTWH(14, 14, 72, 72))],
    [],
    [
      (
        photo: ChangeLogPhoto.greenLake,
        frame: Rect.fromLTWH(11.9, 11.9, 76.2, 37.9),
      ),
      (
        photo: ChangeLogPhoto.blueRidges,
        frame: Rect.fromLTWH(11.9, 50.2, 76.2, 37.9),
      ),
    ],
    [
      (
        photo: ChangeLogPhoto.duneSunset,
        frame: Rect.fromLTWH(11.9, 11.9, 76.2, 41.9),
      ),
      (
        photo: ChangeLogPhoto.peaksSunset,
        frame: Rect.fromLTWH(11.9, 54.25, 37.9, 33.85),
      ),
      (
        photo: ChangeLogPhoto.paleDunes,
        frame: Rect.fromLTWH(50.2, 54.25, 37.9, 33.85),
      ),
    ],
    [
      (
        photo: ChangeLogPhoto.milkyWay,
        frame: Rect.fromLTWH(11.9, 11.9, 76.2, 76.2),
      ),
    ],
    [
      (
        photo: ChangeLogPhoto.alpineLake,
        frame: Rect.fromLTWH(11.9, 11.9, 76.2, 38.1),
      ),
      (
        photo: ChangeLogPhoto.snowPeaks,
        frame: Rect.fromLTWH(11.9, 50.45, 25.1, 37.65),
      ),
      (
        photo: ChangeLogPhoto.cityLights,
        frame: Rect.fromLTWH(37.45, 50.45, 25.1, 37.65),
      ),
      (
        photo: ChangeLogPhoto.seaSunset,
        frame: Rect.fromLTWH(63, 50.45, 25.1, 37.65),
      ),
    ],
    [
      (
        photo: ChangeLogPhoto.amberLake,
        frame: Rect.fromLTWH(11.9, 11.9, 76.2, 37.9),
      ),
      (
        photo: ChangeLogPhoto.openSea,
        frame: Rect.fromLTWH(11.9, 50.2, 76.2, 37.9),
      ),
    ],
    [],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final strings = context.strings;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: _stageHeight / 2),
          child: BottomSheetComponent(
            showCloseButton: false,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            backgroundColor: const Color(0xfffbfaf7),
            padding: const EdgeInsets.fromLTRB(
              24,
              254.5 * _scale,
              24,
              10 + ChangeLogDeviceFrame.overflow,
            ),
            content: Column(
              children: [
                _logo(colors),
                const SizedBox(height: Spacing.md),
                Text(
                  strings.photobookPreviewCaption,
                  textAlign: TextAlign.center,
                  style: TextStyles.display3.copyWith(
                    color: colors.textBase,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.46,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                FilledButton.icon(
                  onPressed: () {},
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.favorite_rounded, size: 20),
                  label: Text(strings.makeYourBook),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(239, 58),
                    backgroundColor: const Color(0xff00b900),
                    foregroundColor: colors.specialWhite,
                    textStyle: TextStyles.display3,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                TextButton(
                  onPressed: () {},
                  child: Text(
                    strings.subscriptionLearnMore,
                    style: TextStyles.bodyLink.copyWith(
                      color: colors.textLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: _stageHeight,
          child: PreviewBook(
            pageSize: 321 * .971 * _scale,
            pages: [
              for (final slots in _pages) slots.isEmpty ? null : _page(slots),
              const _BackCover(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _page(List<_Slot> slots) => LayoutBuilder(
    builder: (context, size) => Stack(
      children: [
        for (final (:photo, :frame) in slots)
          Positioned(
            left: size.maxWidth * frame.left / 100,
            top: size.maxHeight * frame.top / 100,
            width: size.maxWidth * frame.width / 100,
            height: size.maxHeight * frame.height / 100,
            child: ChangeLogSample(photo),
          ),
      ],
    ),
  );

  Widget _logo(ColorTokens colors) => SizedBox(
    height: 93 * _scale,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SvgPicture.asset(
          _wordmark,
          width: 120 * _scale,
          height: 36 * _scale,
          colorFilter: ColorFilter.mode(colors.textBase, BlendMode.srcIn),
        ),
        Text(
          "photobook",
          style: TextStyle(
            fontFamily: "Gochi Hand",
            package: TextStyles.fontPackage,
            fontSize: 52 * _scale,
            height: 1,
            color: colors.green,
          ),
        ),
      ],
    ),
  );
}

class _BackCover extends StatelessWidget {
  const _BackCover();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) => Align(
      alignment: const Alignment(0, .90),
      child: SvgPicture.asset(
        _PhotobookSheet._wordmark,
        height: size.maxHeight * .031,
        colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn),
      ),
    ),
  );
}
