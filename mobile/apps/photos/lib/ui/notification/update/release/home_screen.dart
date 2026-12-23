import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";

class ChangeLogHomeScreen extends StatelessWidget {
  const ChangeLogHomeScreen({
    required this.center,
    required this.photos,
    this.strip,
    this.isBackedUp,
    super.key,
  });

  static const headerHeight = 48.0;
  static const _columns = 3;

  final Widget center;
  final Widget? strip;
  final List<ChangeLogPhoto> photos;
  final bool Function(int index)? isBackedUp;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Column(
      children: [
        SizedBox(height: MediaQuery.paddingOf(context).top),
        SizedBox(
          height: headerHeight,
          child: Row(
            children: [
              _headerIcon(colors, HugeIcons.strokeRoundedMenu01),
              Expanded(child: Center(child: center)),
              _headerIcon(colors, HugeIcons.strokeRoundedUpload01),
            ],
          ),
        ),
        ?strip,
        Padding(
          padding: const EdgeInsets.fromLTRB(Spacing.md, 10, Spacing.md, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.strings.dayToday,
                  style: TextStyles.body.copyWith(color: colors.textBase),
                ),
              ),
              HugeIcon(
                icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                size: IconSizes.small,
                color: colors.textLight,
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.count(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            crossAxisCount: _columns,
            mainAxisSpacing: 1,
            crossAxisSpacing: 1,
            children: [
              for (final (index, photo) in photos.indexed)
                Stack(
                  fit: StackFit.expand,
                  children: [
                    ChangeLogSample(photo),
                    if (isBackedUp?.call(index) == false)
                      const _NotBackedUpIcon(),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _headerIcon(ColorTokens colors, ChangeLogIcon icon) => SizedBox.square(
    dimension: headerHeight,
    child: Center(
      child: HugeIcon(icon: icon, color: colors.textBase),
    ),
  );
}

class _NotBackedUpIcon extends StatelessWidget {
  const _NotBackedUpIcon();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.center,
        colors: [
          Color.fromRGBO(0, 0, 0, 0.14),
          Color.fromRGBO(0, 0, 0, 0.05),
          Color.fromRGBO(0, 0, 0, 0),
        ],
        stops: [0, 0.6, 1],
      ),
    ),
    child: Align(
      alignment: Alignment.bottomLeft,
      child: Padding(
        padding: EdgeInsets.only(left: 4, bottom: 4),
        child: Icon(Icons.cloud_off_outlined, size: 18, color: Colors.white),
      ),
    ),
  );
}
