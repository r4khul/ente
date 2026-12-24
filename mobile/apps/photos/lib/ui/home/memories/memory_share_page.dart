import "dart:async";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/core/constants.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/memories/memory.dart";
import "package:photos/models/memories/memory_music_track.dart";
import "package:photos/models/selected_files.dart";
import "package:photos/services/memories/just_audio_memory_music_player.dart";
import "package:photos/services/memories/memory_music_controller.dart";
import "package:photos/services/memories/memory_music_player.dart";
import "package:photos/services/memories/memory_video_end_card_animation.dart";
import "package:photos/services/memories/memory_video_exporter.dart";
import "package:photos/src/rust/api/memories_api.dart" show MemoryPhotoFraming;
import "package:photos/ui/home/memories/memory_music_session.dart";
import "package:photos/ui/home/memories/memory_share_sheet.dart";
import "package:photos/ui/home/memories/memory_viewer_cards.dart";
import "package:photos/ui/home/memories/memory_viewer_constants.dart";
import "package:photos/ui/notification/toast.dart";
import "package:photos/ui/viewer/file/thumbnail_widget.dart";
import "package:photos/ui/viewer/gallery/state/boundary_reporter_mixin.dart";
import "package:photos/ui/viewer/gallery/state/gallery_boundaries_provider.dart";
import "package:photos/utils/share_util.dart";

enum _ShareTab { video, photos, collage }

class MemorySharePage extends StatefulWidget {
  const MemorySharePage({
    required this.title,
    required this.memories,
    required this.initialIndex,
    required this.canShareLink,
    required this.tracks,
    required this.initialTrack,
    required this.planFraming,
    required this.onShareLink,
    required this.onShareVideo,
    this.createMusicPlayer = JustAudioMemoryMusicPlayer.new,
    super.key,
  });

  final String title;
  final List<Memory> memories;
  final int initialIndex;
  final bool canShareLink;
  final List<MemoryMusicTrack> tracks;
  final MemoryMusicTrack? initialTrack;
  final MemoryPhotoFraming? Function(BuildContext context, int index)
  planFraming;
  final Future<void> Function(BuildContext context, List<Memory> memories)
  onShareLink;
  final Future<void> Function(
    BuildContext context,
    List<Memory> memories,
    MemoryMusicTrack? track,
  )
  onShareVideo;
  final MemoryMusicPlayer Function() createMusicPlayer;

  @override
  State<MemorySharePage> createState() => _MemorySharePageState();
}

class _MemorySharePageState extends State<MemorySharePage>
    with SingleTickerProviderStateMixin {
  static const _maxNameLength = 36;
  static const _compactHeight = 480.0;

  late final _tabs = TabController(
    length: _ShareTab.values.length,
    initialIndex: _ShareTab.photos.index,
    vsync: this,
  );
  late final _files = [for (final memory in widget.memories) memory.file];
  late final _tracks = [
    ?widget.initialTrack,
    for (final track in widget.tracks)
      if (track.id != widget.initialTrack?.id) track,
  ];
  late final MemoryMusicController? _music = _tracks.isEmpty
      ? null
      : MemoryMusicController(
          assignments: {for (final track in _tracks) track.id: track},
          initiallyMuted: false,
          persistMuted: (_) async {},
          player: widget.createMusicPlayer(),
          tracks: const [],
        );
  late final _name = TextEditingController(text: widget.title);
  late final AppLifecycleListener _lifecycle;
  final _video = SelectedFiles();
  final _photos = SelectedFiles();
  final _collage = SelectedFiles(dedupeByUploadID: true);

  late MemoryMusicTrack? _track = widget.initialTrack;
  _ShareTab _tab = _ShareTab.photos;
  bool _isPlaying = true;
  bool _isSharing = false;
  bool _isRouteCurrent = true;
  ({Set<EnteFile> files, MemoryMusicTrack? track, String name})? _beforeEdit;

  bool get _isEditing => _beforeEdit != null;

  bool get _isLandscape =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  bool get _isCompact => MediaQuery.sizeOf(context).height < _compactHeight;

  bool get _isPreviewPlaying =>
      _tab == _ShareTab.video &&
      _isPlaying &&
      !_isSharing &&
      _isRouteCurrent &&
      _video.files.isNotEmpty;

  SelectedFiles get _selection => switch (_tab) {
    _ShareTab.video => _video,
    _ShareTab.photos => _photos,
    _ShareTab.collage => _collage,
  };

  @override
  void initState() {
    super.initState();
    _video.selectAll(_files.toSet());
    _photos.selectAll(_files.toSet());
    _collage.selectAll(
      MemoryCollage(widget.memories, landscape: false).files.toSet(),
    );
    for (final listenable in [_video, _photos, _collage, _name]) {
      listenable.addListener(_update);
    }
    _collage.addListener(_limitCollage);
    _tabs.addListener(_update);
    _tabs.animation!.addListener(_onTabMoved);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          unawaited(_music?.setAppActive(state == AppLifecycleState.resumed)),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isRouteCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _syncMusic();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _tabs.dispose();
    _music?.dispose();
    _name.dispose();
    _video.dispose();
    _photos.dispose();
    _collage.dispose();
    super.dispose();
  }

  void _update([VoidCallback? change]) {
    setState(change ?? () {});
    _syncMusic();
  }

  void _syncMusic() {
    final music = _music;
    if (music == null) return;
    final track = _track;
    final shouldPlay = _isPreviewPlaying && track != null;
    unawaited(music.setViewerActionPaused(!shouldPlay));
    if (shouldPlay) {
      unawaited(music.activateMemory(track.id, currentItemIsVideo: false));
    }
  }

  void _onTabMoved() {
    final tab = _ShareTab.values[_tabs.animation!.value.round()];
    if (tab != _tab) _update(() => _tab = tab);
  }

  void _limitCollage() {
    final extra = _collage.files.length - MemoryCollage.maxPhotos;
    if (extra <= 0) return;
    final added = _collage.lastSelectionOperationFiles.toList();
    _collage.unSelectAll(added.sublist(added.length - extra).toSet());
    showShortToast(
      context,
      pendingTranslation(
        "A collage fits up to ${MemoryCollage.maxPhotos} photos",
      ),
    );
  }

  List<Memory> _selected(SelectedFiles files) => [
    for (final memory in widget.memories)
      if (files.isFileSelected(memory.file)) memory,
  ];

  void _startEditing() => _update(
    () => _beforeEdit = (
      files: _selection.files.toSet(),
      track: _track,
      name: _name.text,
    ),
  );

  void _finishEditing({required bool save}) {
    final before = _beforeEdit;
    if (before == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!save) {
      _track = before.track;
      _name.text = before.name;
      _selection.replaceSelection(before.files);
    }
    _update(() => _beforeEdit = null);
  }

  void _selectTrack(MemoryMusicTrack? track) {
    final music = _music!;
    if (track != null && music.isMuted) unawaited(music.toggleMuted());
    _update(() {
      _track = track;
      _isPlaying = true;
    });
  }

  Future<void> _share(Future<void> Function() action) async {
    if (_isSharing) return;
    _update(() => _isSharing = true);
    try {
      await action();
    } finally {
      if (mounted) _update(() => _isSharing = false);
    }
  }

  MemoryCollage _buildCollage(BuildContext context) => MemoryCollage(
    _selected(_collage),
    landscape: _isLandscape,
    limit: MemoryCollage.maxPhotos,
    caption: (
      name: _name.text.trim(),
      date: memoryDateRange(context, widget.memories),
      locale: Localizations.localeOf(context),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: !_isEditing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finishEditing(save: false);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: context.componentColors.backgroundBase,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            minimum: const EdgeInsets.only(bottom: Spacing.lg),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2,
              child: GalleryBoundariesProvider(
                child: Builder(
                  builder: (context) => Column(
                    children: [
                      _buildHeader(context),
                      if (!_isEditing && !_isCompact)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.xl,
                          ),
                          child: _buildTabBar(context),
                        ),
                      const SizedBox(height: Spacing.lg),
                      Expanded(
                        child: TabBarView(
                          controller: _tabs,
                          physics:
                              _isEditing ||
                                  _tabs.index == _ShareTab.photos.index
                              ? const NeverScrollableScrollPhysics()
                              : null,
                          children: [
                            _buildVideo(context),
                            _buildPhotos(context),
                            _buildCollagePage(context),
                          ],
                        ),
                      ),
                      _buildFooter(context),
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

  Widget _buildHeader(BuildContext context) {
    final l10n = context.strings;
    final title = switch (_tab) {
      _ when !_isEditing => widget.title,
      _ShareTab.collage => pendingTranslation("Edit collage"),
      _ => pendingTranslation("Edit video"),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.xl,
        vertical: Spacing.sm,
      ),
      child: Row(
        spacing: Spacing.md,
        children: [
          IconButtonComponent(
            key: const ValueKey("memory-share-close"),
            tooltip: _isEditing ? l10n.back : l10n.close,
            variant: IconButtonComponentVariant.circular,
            shouldSurfaceExecutionStates: false,
            icon: HugeIcon(
              icon: _isEditing
                  ? HugeIcons.strokeRoundedArrowLeft01
                  : HugeIcons.strokeRoundedCancel01,
              size: IconSizes.small,
            ),
            onTap: () => unawaited(Navigator.of(context).maybePop()),
          ),
          Expanded(
            child: _isCompact && !_isEditing
                ? _buildTabBar(context)
                : Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyles.display3.copyWith(
                      color: context.componentColors.textBase,
                    ),
                  ),
          ),
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final colors = context.componentColors;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(Spacing.xs),
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(22),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.6,
        child: TabBar(
          controller: _tabs,
          dividerColor: Colors.transparent,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: colors.textBase,
            borderRadius: BorderRadius.circular(18),
          ),
          labelPadding: EdgeInsets.zero,
          labelStyle: TextStyles.bodyBold,
          labelColor: colors.textReverse,
          unselectedLabelStyle: TextStyles.bodyBold,
          unselectedLabelColor: colors.textLight,
          tabs: [
            Tab(text: context.strings.video),
            Tab(text: context.strings.photos),
            Tab(text: pendingTranslation("Collage")),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo(BuildContext context) {
    final l10n = context.strings;
    final track = _track;
    final artist = track?.artist;
    final music = _music;
    return _buildEditable(
      preview: AspectRatio(
        aspectRatio: MediaQuery.sizeOf(context).aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MediaQuery(
              data: MediaQuery.of(this.context),
              child: _MemoryVideoPreview(
                slides: [
                  for (final (index, memory) in widget.memories.indexed)
                    if (_video.isFileSelected(memory.file))
                      (
                        file: memory.file,
                        framing: widget.planFraming(this.context, index),
                      ),
                ],
                title: widget.title,
                dateCaption: memoryDateRange(context, widget.memories),
                isPlaying: _isPreviewPlaying,
                showPlayIcon: !_isPlaying,
                onTap: () => _update(() => _isPlaying = !_isPlaying),
              ),
            ),
            if (music != null && track != null)
              PositionedDirectional(
                end: 0,
                top: 0,
                child: MemoryAudioScope(
                  controller: music,
                  isMusicMuted: false,
                  isVideoMuted: false,
                  toggleMusicMuted: music.toggleMuted,
                  toggleVideoMuted: music.toggleMuted,
                  child: Builder(
                    builder: (context) => MemoryAudioMuteButton(
                      MemoryAudioScope.maybeOf(context)!,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      info: _MemoryShareInfo(
        icon: HugeIcons.strokeRoundedMusicNote03,
        title: _trackTitle(track),
        subtitle: [
          l10n.photosCount(count: _video.files.length),
          if (artist != null) pendingTranslation("Song by $artist"),
        ].join(" · "),
        onEdit: _startEditing,
      ),
      editor: () => _buildGrid(
        _video,
        header: Column(
          children: [
            if (_tracks.isNotEmpty)
              SingleChildScrollView(
                key: const PageStorageKey("memory-share-songs"),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
                child: Row(
                  spacing: Spacing.sm,
                  children: [
                    for (final option in [..._tracks, null])
                      SizedBox(
                        width: 188,
                        child: MenuComponent(
                          title: _trackTitle(option),
                          subtitle: option == null
                              ? pendingTranslation("Photos only")
                              : option.artist,
                          titleMaxLines: 1,
                          subtitleMaxLines: 1,
                          selected: option?.id == track?.id,
                          leading: HugeIcon(
                            icon: option == null
                                ? HugeIcons.strokeRoundedVolumeOff
                                : HugeIcons.strokeRoundedMusicNote03,
                            size: IconSizes.small,
                          ),
                          onTap: () => _selectTrack(option),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                Spacing.lg,
                Spacing.xl,
                Spacing.lg,
              ),
              child: MemoryShareSelectionControls(
                files: _files,
                selectedFiles: _video,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _trackTitle(MemoryMusicTrack? track) => track == null
      ? pendingTranslation("No music")
      : track.title ?? pendingTranslation("Song");

  Widget _buildPhotos(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          child: MemoryShareSelectionControls(
            files: _files,
            selectedFiles: _photos,
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Expanded(
          child: _buildGrid(
            _photos,
            fileToReveal:
                _files[math.min(widget.initialIndex, _files.length - 1)],
          ),
        ),
        if (widget.canShareLink && !_isCompact)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.md,
              Spacing.xl,
              0,
            ),
            child: _buildShareOriginals(context, isPrimary: false),
          ),
      ],
    );
  }

  Widget _buildCollagePage(BuildContext context) {
    final l10n = context.strings;
    final count = _collage.files.length;
    final name = _name.text.trim();
    return _buildEditable(
      preview: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 400),
        child: _buildCollage(context).preview,
      ),
      info: _MemoryShareInfo(
        icon: HugeIcons.strokeRoundedDashboardSquare01,
        title: name.isEmpty ? pendingTranslation("No name") : name,
        subtitle: l10n.photosCount(count: count),
        onEdit: _startEditing,
      ),
      editor: () => _buildGrid(
        _collage,
        header: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
          child: Column(
            children: [
              NotificationListener<SizeChangedLayoutNotification>(
                onNotification: (_) => true,
                child: TextInputComponent(
                  controller: _name,
                  label: l10n.name,
                  hintText: pendingTranslation("Add a name"),
                  maxLength: math.max(
                    _maxNameLength,
                    widget.title.characters.length,
                  ),
                  isClearable: true,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                ),
              ),
              const SizedBox(height: Spacing.lg),
              Row(
                spacing: Spacing.md,
                children: [
                  Expanded(
                    child: Text(
                      l10n.photosCount(count: count),
                      style: TextStyles.body.copyWith(
                        color: context.componentColors.textBase,
                      ),
                    ),
                  ),
                  IconButtonComponent(
                    tooltip: pendingTranslation("Remove a photo"),
                    variant: IconButtonComponentVariant.circular,
                    shouldSurfaceExecutionStates: false,
                    icon: const HugeIcon(
                      icon: HugeIcons.strokeRoundedMinusSign,
                      size: IconSizes.small,
                    ),
                    onTap: count > 1
                        ? () => _collage.toggleSelection(
                            _selected(_collage).last.file,
                          )
                        : null,
                  ),
                  IconButtonComponent(
                    tooltip: pendingTranslation("Add a photo"),
                    variant: IconButtonComponentVariant.circular,
                    shouldSurfaceExecutionStates: false,
                    icon: const HugeIcon(
                      icon: HugeIcons.strokeRoundedPlusSign,
                      size: IconSizes.small,
                    ),
                    onTap:
                        count < math.min(MemoryCollage.maxPhotos, _files.length)
                        ? () => _collage.toggleSelection(
                            _files.firstWhere(
                              (file) => !_collage.isFileSelected(file),
                            ),
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: Spacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditable({
    required Widget preview,
    required Widget info,
    required Widget Function() editor,
  }) {
    return Flex(
      direction: _isLandscape ? Axis.horizontal : Axis.vertical,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: Center(child: preview),
          ),
        ),
        const SizedBox.square(dimension: Spacing.lg),
        if (_isEditing)
          Expanded(flex: _isLandscape ? 1 : 2, child: editor())
        else if (_isLandscape)
          Expanded(child: info)
        else
          info,
      ],
    );
  }

  Widget _buildGrid(
    SelectedFiles selectedFiles, {
    Widget? header,
    EnteFile? fileToReveal,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: Size(constraints.maxWidth, MediaQuery.sizeOf(context).height),
        ),
        child: Column(
          children: [
            MemoryShareBoundary(
              position: BoundaryPosition.top,
              child: SizedBox(width: constraints.maxWidth),
            ),
            Expanded(
              child: MemoryShareGrid(
                files: _files,
                selectedFiles: selectedFiles,
                header: header,
                fileToReveal: fileToReveal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return MemoryShareBoundary(
      position: BoundaryPosition.bottom,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.xl,
          Spacing.md,
          Spacing.xl,
          0,
        ),
        child: Row(
          spacing: Spacing.md,
          children: [
            if (_tab == _ShareTab.photos && widget.canShareLink && _isCompact)
              Expanded(child: _buildShareOriginals(context, isPrimary: false)),
            Expanded(child: _buildPrimaryAction(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryAction(BuildContext context) {
    if (_isEditing) {
      return _buildAction(
        context.strings.done,
        onTap: () async => _finishEditing(save: true),
      );
    }
    return switch (_tab) {
      _ShareTab.video => _buildAction(
        pendingTranslation("Share video"),
        icon: HugeIcons.strokeRoundedVideo01,
        onTap: () => _share(
          () => widget.onShareVideo(this.context, _selected(_video), _track),
        ),
      ),
      _ShareTab.photos when widget.canShareLink => _buildAction(
        context.strings.sharePrivateLink,
        icon: HugeIcons.strokeRoundedLink02,
        onTap: () =>
            _share(() => widget.onShareLink(context, _selected(_photos))),
      ),
      _ShareTab.photos => _buildShareOriginals(context, isPrimary: true),
      _ShareTab.collage => _buildAction(
        pendingTranslation("Share collage"),
        icon: HugeIcons.strokeRoundedDashboardSquare01,
        onTap: () => _share(
          () => share(
            context,
            const [],
            preparePng: _buildCollage(context).prepare,
          ),
        ),
      ),
    };
  }

  Widget _buildShareOriginals(
    BuildContext context, {
    required bool isPrimary,
  }) => _buildAction(
    pendingTranslation("Share originals"),
    icon: HugeIcons.strokeRoundedImage01,
    selection: _photos,
    variant: isPrimary
        ? ButtonComponentVariant.primary
        : ButtonComponentVariant.secondary,
    onTap: () => _share(
      () => share(context, Memory.filesFromMemories(_selected(_photos))),
    ),
  );

  Widget _buildAction(
    String label, {
    required Future<void> Function() onTap,
    List<List<dynamic>>? icon,
    SelectedFiles? selection,
    ButtonComponentVariant variant = ButtonComponentVariant.primary,
  }) {
    final isDisabled = (selection ?? _selection).files.isEmpty;
    return ButtonComponent(
      label: label,
      variant: variant,
      leading: icon == null
          ? null
          : HugeIcon(icon: icon, size: IconSizes.small),
      isDisabled: isDisabled,
      shouldSurfaceExecutionStates: false,
      onTap: isDisabled ? null : onTap,
    );
  }
}

class _MemoryShareInfo extends StatelessWidget {
  const _MemoryShareInfo({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onEdit,
  });

  final List<List<dynamic>> icon;
  final String title;
  final String subtitle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
        child: Row(
          spacing: Spacing.md,
          children: [
            HugeIcon(icon: icon, size: IconSizes.small, color: colors.textBase),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.bodyBold.copyWith(color: colors.textBase),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.mini.copyWith(color: colors.textLight),
                  ),
                ],
              ),
            ),
            ButtonComponent(
              label: context.strings.edit,
              size: ButtonComponentSize.small,
              density: ButtonComponentDensity.compact,
              variant: ButtonComponentVariant.secondary,
              leading: const HugeIcon(
                icon: HugeIcons.strokeRoundedPencilEdit02,
                size: IconSizes.small,
              ),
              shouldSurfaceExecutionStates: false,
              onTap: onEdit,
            ),
          ],
        ),
      ),
    );
  }
}

typedef _MemoryVideoSlide = ({EnteFile file, MemoryPhotoFraming? framing});

class _MemoryVideoPreview extends StatefulWidget {
  const _MemoryVideoPreview({
    required this.slides,
    required this.title,
    required this.dateCaption,
    required this.isPlaying,
    required this.showPlayIcon,
    required this.onTap,
  });

  final List<_MemoryVideoSlide> slides;
  final String title;
  final String dateCaption;
  final bool isPlaying;
  final bool showPlayIcon;
  final VoidCallback onTap;

  @override
  State<_MemoryVideoPreview> createState() => _MemoryVideoPreviewState();
}

class _MemoryVideoPreviewState extends State<_MemoryVideoPreview>
    with SingleTickerProviderStateMixin {
  static const _slideMs = 5000;
  static const _endingMs =
      MemoryVideoEndCardAnimation.frameCount *
      1000 ~/
      MemoryVideoEndCardAnimation.frameRate;
  static final _fadeMs = MemoryVideoExporter.crossfade.inMilliseconds;

  late final _controller = AnimationController(
    vsync: this,
    duration: _duration,
    animationBehavior: AnimationBehavior.preserve,
  );
  final _photos = <EnteFile, ({Widget photo, Widget backdrop})>{};

  bool get _hasEnding => widget.slides.lastOrNull?.framing != null;

  Duration get _duration => Duration(
    milliseconds: math.max(
      1,
      widget.slides.length * _slideMs + (_hasEnding ? _endingMs : 0),
    ),
  );

  @override
  void initState() {
    super.initState();
    _syncPlayback();
  }

  @override
  void didUpdateWidget(_MemoryVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFiles = [for (final slide in oldWidget.slides) slide.file];
    final files = [for (final slide in widget.slides) slide.file];
    if (!listEquals(oldFiles, files)) {
      final elapsed = _controller.duration! * _controller.value;
      final index = elapsed.inMilliseconds ~/ _slideMs;
      final next = index < oldFiles.length ? files.indexOf(oldFiles[index]) : 0;
      _controller.duration = _duration;
      _controller.value =
          math.max(0, next) * _slideMs / _duration.inMilliseconds;
    }
    _syncPlayback();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncPlayback() {
    if (!widget.isPlaying) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  ({Widget photo, Widget backdrop}) _photo(EnteFile file) =>
      _photos.putIfAbsent(
        file,
        () => (
          photo: ThumbnailWidget(
            file,
            rawThumbnail: true,
            fit: BoxFit.contain,
            placeholderColor: Colors.transparent,
            thumbnailSize: thumbnailLargeSize,
            useRequestedThumbnailSizeForLocalCache: true,
            useCachedThumbnailAsPlaceholder: true,
          ),
          backdrop: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: kMemoryPhotoBackgroundBlur / 2,
              sigmaY: kMemoryPhotoBackgroundBlur / 2,
              tileMode: TileMode.clamp,
            ),
            child: ThumbnailWidget(
              file,
              rawThumbnail: true,
              placeholderColor: Colors.transparent,
            ),
          ),
        ),
      );

  Widget _buildSlide(int index, double elapsed) {
    final (:file, :framing) = widget.slides[index];
    final start = index * _slideMs;
    final (:photo, :backdrop) = _photo(file);
    return Opacity(
      key: ObjectKey(file),
      opacity: index == 0 ? 1 : ((elapsed - start) / _fadeMs).clamp(0, 1),
      child: ColoredBox(
        color: Colors.black,
        child: framing == null
            ? photo
            : ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!framing.fills) backdrop,
                    framedMemoryPhoto(
                      framing,
                      ((elapsed - start) / (_slideMs + _fadeMs)).clamp(0, 1),
                      photo,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildFrame(BuildContext context, Widget? _) {
    final slides = widget.slides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final elapsed = _controller.value * _duration.inMilliseconds;
    final current = math.min(elapsed ~/ _slideMs, slides.length - 1);
    final viewport = MediaQuery.sizeOf(context);
    final opening =
        1 -
        (elapsed - memoryOpeningHold.inMilliseconds) /
            memoryOpeningFade.inMilliseconds;
    final ending = (elapsed - slides.length * _slideMs) / _fadeMs;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (
          var index = math.max(0, current - 1);
          index <= math.min(current + 1, slides.length - 1);
          index++
        )
          _buildSlide(index, elapsed),
        if (opening > 0)
          Opacity(
            opacity: opening.clamp(0, 1),
            child: FittedBox(
              child: SizedBox.fromSize(
                size: viewport,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    memoryViewerBottomScrim(viewport.height),
                    MemoryOpeningTitle(
                      title: widget.title,
                      dateCaption: widget.dateCaption,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (ending > 0)
          Opacity(
            opacity: ending.clamp(0, 1),
            child: ColoredBox(
              color: Colors.black,
              child: FittedBox(
                child: SizedBox.fromSize(
                  size: viewport,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: Spacing.lg,
                    children: [
                      SvgPicture.asset(
                        "assets/memories/end_card_wordmark.svg",
                        width: 120,
                      ),
                      Text(
                        context.strings.memoryVideoEndCardHeadline,
                        textAlign: TextAlign.center,
                        textScaler: TextScaler.noScaling,
                        style: TextStyles.display3.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: Spacing.md,
          right: Spacing.md,
          bottom: Spacing.xs,
          child: LinearProgressIndicator(
            value: _controller.value,
            minHeight: 2,
            color: Colors.white,
            backgroundColor: Colors.white24,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return Semantics(
      container: true,
      button: true,
      label: widget.showPlayIcon
          ? l10n.facesTimelinePlaybackPlay
          : l10n.facesTimelinePlaybackPause,
      child: GestureDetector(
        onTap: widget.onTap,
        child: ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.button),
            child: ColoredBox(
              color: context.componentColors.fillLight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(animation: _controller, builder: _buildFrame),
                  if (widget.showPlayIcon)
                    const Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0x66000000),
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(Spacing.md),
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedPlay,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
