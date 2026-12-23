import "dart:async";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/service_locator.dart";
import "package:photos/ui/components/empty_state_illustration.dart";
import "package:photos/ui/notification/update/change_log_strings.dart";
import "package:photos/ui/notification/update/kit/change_log_art.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/change_log_release.dart";

bool _isOpening = false;

Future<void> showChangeLogPage(BuildContext context) async {
  final release = changeLogReleaseFor(Localizations.localeOf(context))
      .forAudience(
        isAndroid: Theme.of(context).platform == TargetPlatform.android,
      );
  if (release == null || _isOpening) return;
  _isOpening = true;
  try {
    await ChangeLogArt.warmUp();
    if (!context.mounted) return;
    await Navigator.of(
      context,
    ).push(ChangeLogPage.route(release: release, appTheme: lightThemeData));
  } finally {
    _isOpening = false;
  }
}

class ChangeLogPage extends StatefulWidget {
  const ChangeLogPage({
    required this.release,
    required this.appTheme,
    super.key,
  });

  final ChangeLogRelease release;
  final ThemeData appTheme;

  static Route<void> route({
    required ChangeLogRelease release,
    required ThemeData appTheme,
  }) => PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 460),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) =>
        ChangeLogPage(release: release, appTheme: appTheme),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation.drive(
        CurveTween(
          curve: animation.status == AnimationStatus.reverse
              ? Curves.easeIn
              : Curves.easeOut,
        ),
      ),
      child: child,
    ),
  );

  @override
  State<ChangeLogPage> createState() => _ChangeLogPageState();
}

class _ChangeLogPageState extends State<ChangeLogPage>
    with SingleTickerProviderStateMixin {
  static final _logger = Logger("ChangeLogPage");
  static const _pageTurn = Duration(milliseconds: 520);
  static const _dwell = Duration(seconds: 5);
  static const _illustration = Size(490, 367.5);
  static const _illustrationArrival = 3.0;

  final _pageController = PageController();
  late final _autoplay = AnimationController(vsync: this, duration: _dwell)
    ..addStatusListener((status) {
      final turning =
          _pageController.hasClients &&
          _pageController.position.isScrollingNotifier.value;
      if (status == AnimationStatus.completed && !turning) _goTo(_page + 1);
    });
  late final AppLifecycleListener _lifecycle;
  final Set<int> _played = {};
  final _art = ChangeLogArt();
  ui.Image? _doodle;
  int _page = 0;
  int _target = 0;
  int _turn = 0;
  int _touches = 0;
  Duration _touchedAt = Duration.zero;
  bool _held = false;
  bool _openingAction = false;

  List<ChangeLogStory> get _stories => widget.release.stories;

  static const _maxNotes = 4;

  late final List<ChangeLogNote> _notes = widget.release.notes
      .take(_maxNotes)
      .toList(growable: false);

  int get _pageCount => 1 + _stories.length + (_notes.isEmpty ? 0 : 1);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _syncAutoplay());
    unawaited(_loadDoodle());
    unawaited(_art.load());
    _preparePhotosAfter(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAutoplay();
  }

  bool get _onTop =>
      TickerMode.valuesOf(context).enabled &&
      (ModalRoute.isCurrentOf(context) ?? true);

  bool get _scrollable => ChangeLogStage.usesScrollableLayout(context);

  bool get _autoplays => !_scrollable && _animates;

  bool get _animates =>
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.accessibleNavigationOf(context);

  void _syncAutoplay() {
    final state = WidgetsBinding.instance.lifecycleState;
    final foreground = state == null || state == AppLifecycleState.resumed;
    if (_autoplays &&
        !_openingAction &&
        _touches == 0 &&
        foreground &&
        _onTop) {
      if (!_autoplay.isCompleted) unawaited(_autoplay.forward());
    } else {
      _autoplay.stop();
    }
  }

  void _onTouchDown(PointerDownEvent event) {
    if (!mounted) return;
    _touchedAt = event.timeStamp;
    _touches++;
    _syncAutoplay();
  }

  void _onTouchUp(PointerEvent event) {
    if (!mounted) return;
    _held = event.timeStamp - _touchedAt >= kLongPressTimeout;
    if (_held) _target = _pageValue.round();
    _touches = math.max(0, _touches - 1);
    _syncAutoplay();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pageController.dispose();
    _autoplay.dispose();
    _doodle?.dispose();
    _art.dispose();
    super.dispose();
  }

  Future<void> _loadDoodle() async {
    try {
      final image = await _DoodlePainter.rasterize();
      if (mounted) {
        setState(() => _doodle = image);
      } else {
        image.dispose();
      }
    } catch (e, s) {
      _logger.warning("Failed to load the changelog texture", e, s);
    }
  }

  double get _pageValue {
    final page = _pageController.hasClients ? _pageController.page : null;
    return page ?? _page.toDouble();
  }

  void _goTo(int index) {
    if (_openingAction || index < 0 || index >= _pageCount) return;
    _target = index;
    _turn++;
    unawaited(
      _pageController.animateToPage(
        index,
        duration: _pageTurn,
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  void _onTapUp(TapUpDetails details) {
    if (_held && details.kind != PointerDeviceKind.unknown) return;
    final width = _pageController.position.viewportDimension;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dx = rtl
        ? width - details.localPosition.dx
        : details.localPosition.dx;
    _goTo(dx < width / 3 && _target > 0 ? _target - 1 : _target + 1);
  }

  void _onSettled() {
    final turn = _turn;
    scheduleMicrotask(() {
      if (!mounted || _touches > 0 || turn != _turn) return;
      _target = _page;
      if (_autoplay.isCompleted && _page < _pageCount - 1) {
        _autoplay.value = 0;
        _syncAutoplay();
      }
    });
  }

  void _onPageChanged(int index) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _played.add(_page);
      _page = index;
    });
    _autoplay
      ..duration = _dwellOf(index)
      ..value = 0;
    _syncAutoplay();
    _preparePhotosAfter(index);
  }

  Duration _dwellOf(int page) {
    if (page <= 0 || page > _stories.length) return _dwell;
    return _stories[page - 1].dwell ?? _dwell;
  }

  void _preparePhotosAfter(int page) {
    if (page < _stories.length) _art.prepare(_stories[page].photos);
  }

  void _close() {
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop();
  }

  double _clearOf(double systemInset, double minimum, [double gap = 0]) {
    final scale = ChangeLogStage.scaleOf(context);
    final margin =
        (MediaQuery.sizeOf(context).height -
            ChangeLogStage.size.height * scale) /
        2;
    return math.max(minimum, (systemInset - margin) / scale + gap);
  }

  double get _chromeTop => _clearOf(MediaQuery.paddingOf(context).top, 56);

  double _clearOfSystemBar(double minimum) => _scrollable
      ? Spacing.xl
      : _clearOf(MediaQuery.paddingOf(context).bottom, minimum, Spacing.sm);

  ChangeLogStrings get _text =>
      ChangeLogStrings.of(Localizations.localeOf(context));

  Future<void> _openAction(Future<void> Function(BuildContext) open) async {
    if (_openingAction || ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => _openingAction = true);
    _syncAutoplay();
    try {
      await open(context);
    } finally {
      if (mounted) {
        setState(() => _openingAction = false);
        _syncAutoplay();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lightBars = _onTop || Theme.of(context).brightness == Brightness.dark;
    return Theme(
      data: ComponentTheme.darkTheme(),
      child: ChangeLogTheme(
        appTheme: widget.appTheme,
        art: _art,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (lightBars
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark)
                  .copyWith(
                    systemNavigationBarColor: Colors.transparent,
                    systemNavigationBarIconBrightness: lightBars
                        ? Brightness.light
                        : Brightness.dark,
                  ),
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedBuilder(
                  animation: _pageController,
                  builder: (context, _) => _backdrop(),
                ),
                IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _DoodlePainter(_doodle)),
                  ),
                ),
                SafeArea(
                  top: _scrollable,
                  bottom: false,
                  left: _scrollable,
                  right: _scrollable,
                  child: Column(
                    children: [
                      if (_scrollable)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Spacing.xl,
                            Spacing.sm,
                            Spacing.xl,
                            0,
                          ),
                          child: Builder(builder: _chrome),
                        ),
                      Expanded(child: _pager()),
                    ],
                  ),
                ),
                if (!_scrollable)
                  ChangeLogStage(
                    child: Stack(
                      children: [
                        Positioned(
                          left: Spacing.xl,
                          right: Spacing.xl,
                          top: _chromeTop,
                          child: Builder(builder: _chrome),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pager() => NotificationListener<ScrollEndNotification>(
    onNotification: (notification) {
      if (notification.depth == 0) _onSettled();
      return false;
    },
    child: Listener(
      onPointerDown: _onTouchDown,
      onPointerUp: _onTouchUp,
      onPointerCancel: _onTouchUp,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _onTapUp,
        child: PageView.builder(
          physics: _openingAction ? const NeverScrollableScrollPhysics() : null,
          controller: _pageController,
          itemCount: _pageCount,
          onPageChanged: _onPageChanged,
          itemBuilder: _buildPage,
        ),
      ),
    ),
  );

  ChangeLogTone _toneOf(int page) {
    if (page <= 0 || page > _stories.length) return ChangeLogTone.green;
    return _stories[page - 1].tone;
  }

  static ({Color inner, Color outer}) _colorsOf(ChangeLogTone tone) =>
      switch (tone) {
        ChangeLogTone.green => const (
          inner: Color(0xff1fae3d),
          outer: Color(0xff018232),
        ),
        ChangeLogTone.violet => const (
          inner: Color(0xffc986de),
          outer: Color(0xff814eb5),
        ),
        ChangeLogTone.blue => const (
          inner: Color(0xff77a2fd),
          outer: Color(0xff4362ca),
        ),
        ChangeLogTone.pink => const (
          inner: Color(0xffea7d9e),
          outer: Color(0xffa84075),
        ),
        ChangeLogTone.azure => const (
          inner: Color(0xff0eb4ea),
          outer: Color(0xff0a71b3),
        ),
        ChangeLogTone.indigo => const (
          inner: Color(0xffab90f9),
          outer: Color(0xff6457c9),
        ),
      };

  Widget _backdrop() {
    final page = _pageValue.clamp(0.0, _pageCount - 1.0);
    final from = page.floor();
    final to = math.min(from + 1, _pageCount - 1);
    final t = page - from;
    final a = _colorsOf(_toneOf(from));
    final b = _colorsOf(_toneOf(to));
    final coverness = (1 - page).clamp(0.0, 1.0);
    final outer = Color.lerp(a.outer, b.outer, t)!;
    final inner = Color.lerp(a.inner, b.inner, t)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: changeLogRadialGradient(
          inner: inner,
          outer: Color.lerp(outer, inner, coverness)!,
          center: const Alignment(0, 0.48),
          radius: 1.2,
        ),
      ),
    );
  }

  Widget _chrome(BuildContext context) {
    final colors = context.componentColors;
    return Column(
      children: [
        SizedBox(
          height: 4,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_pageController, _autoplay]),
              builder: (context, _) {
                final page = _pageValue;
                final autoplays = _autoplays;
                return Row(
                  children: [
                    for (var index = 0; index < _pageCount; index++) ...[
                      if (index > 0) const SizedBox(width: Spacing.xs),
                      Expanded(
                        child: _ProgressSegment(
                          fill: !autoplays
                              ? (page + 1 - index).clamp(0.0, 1.0)
                              : index == _page
                              ? _autoplay.value
                              : index < _page
                              ? 1
                              : 0,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Row(
          children: [
            SvgPicture.asset(
              "packages/ente_components/assets/ente_wordmark.svg",
              width: 50,
              excludeFromSemantics: true,
              colorFilter: ColorFilter.mode(
                colors.specialWhite,
                BlendMode.srcIn,
              ),
            ),
            const Spacer(),
            _GlassButton(
              label: context.strings.close,
              onTap: _close,
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedCancel01,
                size: IconSizes.small,
                color: colors.specialWhite,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPage(BuildContext context, int index) {
    final offset = _PageOffset(_pageController, index);
    return TickerMode(
      enabled: index == _page,
      child: AnimatedBuilder(
        animation: _pageController,
        builder: (context, child) {
          final distance = offset.value.abs().clamp(0.0, 1.0);
          return Opacity(opacity: 1 - distance, child: child);
        },
        child: _Entrance(
          active: index == _page,
          complete: _played.contains(index),
          builder: (context, entrance) {
            final content = index == 0
                ? _cover(context, entrance)
                : index <= _stories.length
                ? _story(context, entrance, _stories[index - 1], offset, index)
                : _more(context, entrance);
            if (_scrollable) {
              return SingleChildScrollView(
                key: PageStorageKey(index),
                primary: false,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom,
                ),
                child: content,
              );
            }
            return ChangeLogStage(child: content);
          },
        ),
      ),
    );
  }

  Widget _visual(Widget child, {double height = 560}) => _scrollable
      ? FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: ChangeLogStage.size.width,
            height: height,
            child: child,
          ),
        )
      : Expanded(child: child);

  Widget _cover(BuildContext context, Animation<double> entrance) {
    final colors = context.componentColors;
    final strings = context.strings;
    final tint = ColorTokens.light.greenStroke;
    final opening =
        ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    final arrives = _animates && !_played.contains(0);
    final width =
        MediaQuery.sizeOf(context).width / ChangeLogStage.scaleOf(context);
    final margin = arrives
        ? math.max(0.0, (width - ChangeLogStage.size.width) / 2)
        : 0.0;
    Widget label(
      String text,
      TextStyle style, {
      required double at,
      double rise = 20,
      double inset = Spacing.xl,
    }) => Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: _Reveal(
        animation: entrance,
        at: at,
        rise: rise,
        child: Text(text, textAlign: TextAlign.center, style: style),
      ),
    );

    return Column(
      children: [
        if (!_scrollable) const SizedBox(height: 200),
        _visual(
          AnimatedBuilder(
            animation: opening,
            builder: (context, child) {
              final opened =
                  opening.isCompleted ||
                  opening.status == AnimationStatus.reverse;
              return Transform.translate(
                offset: Offset(opened ? 0 : margin * (1 - opening.value), 0),
                child: TickerMode(enabled: _animates && opened, child: child!),
              );
            },
            child: OverflowBox(
              minWidth: 0,
              maxWidth: _illustration.width,
              minHeight: 0,
              maxHeight: _illustration.height,
              child: EmptyStateIllustration(
                assetPath: "assets/captain_ducky.riv",
                size: _illustration,
                startAt: arrives ? 0 : _illustrationArrival,
              ),
            ),
          ),
          height: 300,
        ),
        const SizedBox(height: Spacing.lg),
        label(
          strings
              .appVersion(
                versionValue: ServiceLocator.instance.packageInfo.version,
              )
              .toUpperCase(),
          TextStyles.mini.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 1,
            color: tint,
          ),
          at: 0.1,
          rise: 14,
        ),
        const SizedBox(height: Spacing.sm),
        label(
          strings.whatsNew,
          TextStyles.display1.copyWith(color: colors.textBase),
          at: 0.16,
        ),
        const SizedBox(height: Spacing.md),
        label(
          widget.release.summary,
          TextStyles.body.copyWith(color: colors.textDark),
          at: 0.24,
          inset: 36,
        ),
        SizedBox(height: _scrollable ? Spacing.xl : 86),
        label(
          _text.tapToContinue,
          TextStyles.mini.copyWith(color: colors.textDark),
          at: 0.5,
          rise: 8,
        ),
        SizedBox(height: _clearOfSystemBar(48)),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    Animation<double> entrance, {
    required String title,
    String? description,
    Widget? action,
  }) {
    final colors = context.componentColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        32,
        _scrollable ? Spacing.lg : _chromeTop + 72,
        32,
        Spacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: description == null ? 0 : 116),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Reveal(
              animation: entrance,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyles.display1.copyWith(color: colors.textBase),
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: Spacing.sm),
              _Reveal(
                animation: entrance,
                at: 0.06,
                child: Text(
                  description,
                  textAlign: TextAlign.center,
                  style: TextStyles.body.copyWith(color: colors.textDark),
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: Spacing.lg),
              _Reveal(animation: entrance, at: 0.12, child: action),
            ],
          ],
        ),
      ),
    );
  }

  Widget _story(
    BuildContext context,
    Animation<double> entrance,
    ChangeLogStory story,
    _PageOffset offset,
    int index,
  ) {
    final visual = _Parallax(
      offset: offset,
      child: _Reveal(
        animation: entrance,
        at: 0.14,
        span: 0.62,
        rise: 56,
        child: story.visual,
      ),
    );
    return Column(
      children: [
        _header(
          context,
          entrance,
          title: story.title,
          description: story.description,
          action: story.onTakeALook == null
              ? null
              : _GlassPill(
                  label: _text.takeALook,
                  icon: Directionality.of(context) == TextDirection.rtl
                      ? HugeIcons.strokeRoundedArrowUpLeft01
                      : HugeIcons.strokeRoundedArrowUpRight01,
                  onTap: () => _openAction(story.onTakeALook!),
                ),
        ),
        _visual(
          _scrollable || index == _pageCount - 1
              ? ClipRect(child: visual)
              : visual,
        ),
        if (index == _pageCount - 1) ..._ending(entrance),
      ],
    );
  }

  List<Widget> _ending(Animation<double> entrance) {
    final offer = widget.release.offer;
    return [
      const SizedBox(height: Spacing.lg),
      Padding(
        padding: EdgeInsets.fromLTRB(
          Spacing.xl,
          0,
          Spacing.xl,
          _clearOfSystemBar(34),
        ),
        child: Column(
          children: [
            if (offer != null) ...[
              _Reveal(
                animation: entrance,
                at: 0.36,
                rise: 16,
                child: _OfferButton(
                  label: offer.label,
                  badge: offer.badge,
                  icon: offer.icon,
                  onTap: () => _openAction(offer.onTap),
                ),
              ),
              const SizedBox(height: Spacing.md),
            ],
            _Reveal(
              animation: entrance,
              at: 0.42,
              rise: 16,
              child: _ContinueButton(
                label: context.strings.continueLabel,
                onTap: _close,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _more(BuildContext context, Animation<double> entrance) {
    final notes = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (order, note) in _notes.indexed) ...[
          if (order > 0) const SizedBox(height: Spacing.md),
          _NoteRow(note: note, entrance: entrance, order: order),
        ],
      ],
    );
    return Column(
      children: [
        _header(context, entrance, title: _text.more),
        if (_scrollable)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: notes,
          )
        else
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: ChangeLogStage.size.width - Spacing.xl * 2,
                  child: notes,
                ),
              ),
            ),
          ),
        ..._ending(entrance),
      ],
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.entrance,
    required this.order,
  });

  final ChangeLogNote note;
  final Animation<double> entrance;
  final int order;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final at = 0.14 + order * 0.07;
    return _Reveal(
      animation: entrance,
      at: at,
      span: 0.5,
      rise: 24,
      child: Container(
        constraints: const BoxConstraints(minHeight: 80),
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: BoxDecoration(
          color: colors.specialWhiteOverlay,
          borderRadius: Radii.buttonBorder,
          border: Border.all(
            color: colors.specialWhite.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          children: [
            ScaleTransition(
              scale: entrance.drive(
                CurveTween(
                  curve: Interval(
                    at + 0.08,
                    math.min(1, at + 0.4),
                    curve: Curves.easeOutBack,
                  ),
                ),
              ),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.specialWhite,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1F000000),
                      offset: Offset(0, 6),
                      blurRadius: 14,
                    ),
                  ],
                ),
                child: HugeIcon(
                  icon: note.icon,
                  size: 22,
                  strokeWidth: 1.7,
                  color: colors.primary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    style: TextStyles.display3.copyWith(
                      fontSize: 18,
                      height: 24 / 18,
                      color: colors.textBase,
                    ),
                  ),
                  Text(
                    note.description,
                    style: TextStyles.mini.copyWith(
                      fontSize: 13,
                      height: 18 / 13,
                      color: colors.textDark,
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
}

class _PageOffset {
  const _PageOffset(this.controller, this.index);

  final PageController controller;
  final int index;

  double get value {
    final page = controller.hasClients ? controller.page : null;
    return index - (page ?? controller.initialPage.toDouble());
  }
}

class _Parallax extends StatelessWidget {
  const _Parallax({required this.offset, required this.child});

  static const _shift = 64.0;

  final _PageOffset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: offset.controller,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(offset.value.clamp(-1.0, 1.0) * _shift, 0),
        child: child,
      ),
    );
  }
}

class _Entrance extends StatefulWidget {
  const _Entrance({
    required this.active,
    required this.complete,
    required this.builder,
  });

  final bool active;
  final bool complete;
  final Widget Function(BuildContext context, Animation<double> entrance)
  builder;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    value: widget.complete ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Entrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (widget.active && _controller.isDismissed) {
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.animation,
    required this.child,
    this.at = 0,
    this.span = 0.5,
    this.rise = 20,
  });

  final Animation<double> animation;
  final Widget child;
  final double at;
  final double span;
  final double rise;

  @override
  Widget build(BuildContext context) {
    final end = math.min(1.0, at + span);
    final motion = animation.drive(
      CurveTween(curve: Interval(at, end, curve: changeLogExpoOut)),
    );
    return FadeTransition(
      opacity: animation.drive(
        CurveTween(
          curve: Interval(at, at + (end - at) * 0.6, curve: Curves.easeOut),
        ),
      ),
      child: AnimatedBuilder(
        animation: motion,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, rise * (1 - motion.value)),
          child: child,
        ),
      ),
    );
  }
}

class _ProgressSegment extends StatelessWidget {
  const _ProgressSegment({required this.fill});

  final double fill;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: ColoredBox(
        color: colors.specialWhiteOverlay,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: fill,
            heightFactor: 1,
            child: ColoredBox(color: colors.specialWhite),
          ),
        ),
      ),
    );
  }
}

class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final target = kMinInteractiveDimension / ChangeLogStage.scaleOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1,
          duration: Motion.quick,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _pressed ? 0.8 : 1,
            duration: Motion.quick,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: target, minHeight: target),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      label: label,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: context.componentColors.specialWhiteOverlay,
        ),
        child: child,
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final List<List<dynamic>> icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return _Pressable(
      label: label,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsetsDirectional.fromSTEB(
          Spacing.lg,
          Spacing.xs,
          14,
          Spacing.xs,
        ),
        decoration: BoxDecoration(
          color: colors.specialWhiteOverlay,
          borderRadius: Radii.buttonBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyles.bodyBold.copyWith(color: colors.specialWhite),
              ),
            ),
            const SizedBox(width: 6),
            HugeIcon(icon: icon, size: 16, color: colors.specialWhite),
          ],
        ),
      ),
    );
  }
}

class _OfferButton extends StatelessWidget {
  const _OfferButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.badge,
  });

  final String label;
  final String? badge;
  final ChangeLogIcon icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final ink = ColorTokens.light.textBase;
    final badge = this.badge;
    return _Pressable(
      label: badge == null ? label : "$label, $badge",
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: Radii.buttonBorder,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.specialWhite, ColorTokens.light.greenLight],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x29000000),
              offset: Offset(0, 8),
              blurRadius: 20,
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
              child: HugeIcon(
                icon: icon,
                size: IconSizes.small,
                color: colors.specialWhite,
              ),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Text(
                label,
                style: TextStyles.bodyBold.copyWith(color: ink),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: Spacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: Spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: Radii.buttonBorder,
                ),
                child: Text(
                  badge,
                  textDirection: TextDirection.ltr,
                  style: TextStyles.mini.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.specialWhite,
                  ),
                ),
              ),
            ],
            const SizedBox(width: Spacing.sm),
            HugeIcon(
              icon: Directionality.of(context) == TextDirection.rtl
                  ? HugeIcons.strokeRoundedArrowLeft01
                  : HugeIcons.strokeRoundedArrowRight01,
              size: IconSizes.small,
              color: ink,
            ),
            const SizedBox(width: Spacing.xs),
          ],
        ),
      ),
    );
  }
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return _Pressable(
      label: label,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.specialWhiteOverlay,
          borderRadius: Radii.buttonBorder,
          border: Border.all(
            color: colors.specialWhite.withValues(alpha: 0.22),
          ),
        ),
        child: Text(
          label,
          style: TextStyles.bodyBold.copyWith(color: colors.specialWhite),
        ),
      ),
    );
  }
}

class _DoodlePainter extends CustomPainter {
  const _DoodlePainter(this.image);

  static const _asset = "assets/onboarding_doodle.svg";
  static const _width = 1005;
  static const _opacity = 0.1;

  final ui.Image? image;

  static Future<ui.Image> rasterize() async {
    final info = await vg.loadPicture(const SvgAssetLoader(_asset), null);
    try {
      final scale = _width / info.size.width;
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..scale(scale)
        ..drawPicture(info.picture);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(
          _width,
          (info.size.height * scale).floor(),
        );
      } finally {
        picture.dispose();
      }
    } finally {
      info.picture.dispose();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    if (image == null) return;
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, imageSize, size);
    canvas.drawImageRect(
      image,
      Alignment.center.inscribe(fitted.source, Offset.zero & imageSize),
      Alignment.center.inscribe(fitted.destination, Offset.zero & size),
      Paint()
        ..blendMode = BlendMode.softLight
        ..color = const Color.fromRGBO(255, 255, 255, _opacity)
        ..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_DoodlePainter oldDelegate) => oldDelegate.image != image;
}
