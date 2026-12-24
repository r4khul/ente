import "dart:math" as math;

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file_load_result.dart";
import "package:photos/models/memories/memory.dart";
import "package:photos/models/selected_files.dart";
import "package:photos/ui/viewer/gallery/gallery.dart";
import "package:photos/ui/viewer/gallery/state/boundary_reporter_mixin.dart";
import "package:photos/ui/viewer/gallery/state/gallery_boundaries_provider.dart";
import "package:photos/ui/viewer/gallery/state/gallery_files_inherited_widget.dart";

enum MemoryShareSheetAction { shareMemory, shareItems }

class MemoryShareSheetResult {
  final MemoryShareSheetAction action;
  final List<Memory> selectedMemories;

  MemoryShareSheetResult({
    required this.action,
    required List<Memory> selectedMemories,
  }) : selectedMemories = List.unmodifiable(selectedMemories);
}

Future<MemoryShareSheetResult?> showMemoryShareSelectionSheet(
  BuildContext context, {
  required List<Memory> memories,
  required int initialIndex,
  required bool canShareMemoryLink,
}) {
  return showBottomSheetComponent<MemoryShareSheetResult>(
    context: context,
    builder: (_) => _MemoryShareSelectionSheet(
      memories: memories,
      initialIndex: initialIndex,
      canShareMemoryLink: canShareMemoryLink,
    ),
  );
}

class _MemoryShareSelectionSheet extends StatefulWidget {
  final List<Memory> memories;
  final int initialIndex;
  final bool canShareMemoryLink;

  const _MemoryShareSelectionSheet({
    required this.memories,
    required this.initialIndex,
    required this.canShareMemoryLink,
  });

  @override
  State<_MemoryShareSelectionSheet> createState() =>
      _MemoryShareSelectionSheetState();
}

class _MemoryShareSelectionSheetState
    extends State<_MemoryShareSelectionSheet> {
  late final List<Memory> _memories = List.unmodifiable(widget.memories);
  late final _files = _memories
      .map((memory) => memory.file)
      .toList(growable: false);
  final _selectedFiles = SelectedFiles();
  late final _fileToReveal = widget.initialIndex == _files.length - 1
      ? null
      : _files[widget.initialIndex];

  bool get _hasSelection => _selectedFiles.files.isNotEmpty;

  List<Memory> get _orderedSelection => _memories
      .where((memory) => _selectedFiles.isFileSelected(memory.file))
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _selectedFiles
      ..selectAll(_files.toSet())
      ..addListener(_onSelectionChanged);
  }

  @override
  void dispose() {
    _selectedFiles.dispose();
    super.dispose();
  }

  void _onSelectionChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final sheetHeight = math.min(
      screenHeight * _figmaSheetHeightRatio,
      screenHeight - 80,
    );

    return SizedBox(
      height: sheetHeight,
      child: GalleryBoundariesProvider(
        child: BottomSheetComponent(
          // Rebuild the reporter so sheet layout changes refresh the boundary.
          // ignore: prefer_const_constructors
          header: MemoryShareBoundary(
            position: BoundaryPosition.top,
            child: const _MemoryShareSheetHeader(),
          ),
          showCloseButton: false,
          padding: const EdgeInsets.symmetric(vertical: Spacing.xl),
          borderSide: BorderSide(color: colors.strokeDark),
          content: Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
                  child: MemoryShareSelectionControls(
                    files: _files,
                    selectedFiles: _selectedFiles,
                  ),
                ),
                const SizedBox(height: Spacing.lg),
                Expanded(
                  child: MemoryShareGrid(
                    files: _files,
                    selectedFiles: _selectedFiles,
                    fileToReveal: _fileToReveal,
                  ),
                ),
              ],
            ),
          ),
          actions: _buildActions(l10n, maxHeight: sheetHeight / 2),
        ),
      ),
    );
  }

  List<Widget> _buildActions(
    StringsLocalizations l10n, {
    required double maxHeight,
  }) {
    return [
      MemoryShareBoundary(
        position: BoundaryPosition.bottom,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.canShareMemoryLink) ...[
                  _buildAction(
                    l10n.shareMemory,
                    MemoryShareSheetAction.shareMemory,
                    leading: const HugeIcon(
                      icon: HugeIcons.strokeRoundedLink02,
                      size: IconSizes.small,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                ],
                _buildAction(
                  l10n.shareItemCount(count: _selectedFiles.files.length),
                  MemoryShareSheetAction.shareItems,
                  variant: widget.canShareMemoryLink
                      ? ButtonComponentVariant.secondary
                      : ButtonComponentVariant.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildAction(
    String label,
    MemoryShareSheetAction action, {
    ButtonComponentVariant variant = ButtonComponentVariant.primary,
    Widget? leading,
  }) {
    return ButtonComponent(
      label: label,
      variant: variant,
      density: ButtonComponentDensity.compact,
      leading: leading,
      isDisabled: !_hasSelection,
      shouldSurfaceExecutionStates: false,
      onTap: _hasSelection ? () => _complete(action) : null,
    );
  }

  void _complete(MemoryShareSheetAction action) {
    Navigator.of(context).pop(
      MemoryShareSheetResult(
        action: action,
        selectedMemories: _orderedSelection,
      ),
    );
  }
}

// The reference sheet is 634px on the 812px Share memory viewport.
// Source: https://www.figma.com/design/BuBNPPytxlVnqfmCUW0mgz/Ente-Visual-Design?node-id=18629-312441&m=dev
const double _figmaSheetHeightRatio = 634 / 812;

class _MemoryShareSheetHeader extends StatelessWidget {
  const _MemoryShareSheetHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      child: SizedBox(
        height: 38,
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.shareMemory,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.h1Bold.copyWith(color: colors.textBase),
              ),
            ),
            const SizedBox(width: Spacing.md),
            IconButtonComponent(
              key: const ValueKey("memory-share-close"),
              tooltip: l10n.close,
              variant: IconButtonComponentVariant.circular,
              shouldSurfaceExecutionStates: false,
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedCancel01,
                size: IconSizes.small,
              ),
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class MemoryShareSelectionControls extends StatelessWidget {
  final List<EnteFile> files;
  final SelectedFiles selectedFiles;

  const MemoryShareSelectionControls({
    required this.files,
    required this.selectedFiles,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final hasSelection = selectedFiles.files.isNotEmpty;
    final areAllSelected = files.every(selectedFiles.isFileSelected);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SelectionSummaryChipComponent(
          key: const ValueKey("memory-share-select-all"),
          label: l10n.selectAll,
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedTick02,
            size: IconSizes.small,
          ),
          semanticLabel: l10n.selectAll,
          isSelected: areAllSelected,
          onTap: areAllSelected
              ? null
              : () => selectedFiles.replaceSelection(files.toSet()),
        ),
        SelectionSummaryChipComponent(
          key: const ValueKey("memory-share-selected-count"),
          label: l10n.selectedPhotos(count: selectedFiles.files.length),
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedCancel01,
            size: IconSizes.small,
          ),
          semanticLabel: l10n.clearSelection,
          isSelected: hasSelection,
          onTap: hasSelection
              ? () => selectedFiles.clearAll(fireEvent: false)
              : null,
        ),
      ],
    );
  }
}

class MemoryShareGrid extends StatelessWidget {
  final List<EnteFile> files;
  final SelectedFiles selectedFiles;
  final Widget? header;
  final EnteFile? fileToReveal;

  const MemoryShareGrid({
    required this.files,
    required this.selectedFiles,
    this.header,
    this.fileToReveal,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return GalleryFilesState(
      child: Gallery(
        initialFiles: files,
        asyncLoader: (_, _, {limit, asc}) async => FileLoadResult(files, false),
        tagPrefix: "memory_share_gallery",
        selectedFiles: selectedFiles,
        enableFileGrouping: false,
        inSelectionMode: true,
        showSelectAll: false,
        disablePinnedGroupHeader: true,
        disableVerticalPaddingForScrollbar: true,
        fileToReveal: fileToReveal,
        header: header,
        footer: const SizedBox.shrink(),
      ),
    );
  }
}

class MemoryShareBoundary extends StatefulWidget {
  final BoundaryPosition position;
  final Widget child;

  const MemoryShareBoundary({
    required this.position,
    required this.child,
    super.key,
  });

  @override
  State<MemoryShareBoundary> createState() => _MemoryShareBoundaryState();
}

class _MemoryShareBoundaryState extends State<MemoryShareBoundary>
    with BoundaryReporter {
  @override
  Widget build(BuildContext context) {
    return boundaryWidget(position: widget.position, child: widget.child);
  }
}
