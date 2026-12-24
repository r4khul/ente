import "dart:io";
import "dart:math";

import "package:ente_photos_platform/ente_photos_platform.dart";
import "package:flutter/material.dart";
import "package:logging/logging.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/viewer/file/image_zoom/image_zoom_viewer.dart";

class HdrImageOverlay extends StatefulWidget {
  final EnteFile photo;
  final File? file;
  final ImageZoomController zoomController;

  const HdrImageOverlay({
    super.key,
    required this.photo,
    required this.file,
    required this.zoomController,
  });

  @override
  State<HdrImageOverlay> createState() => _HdrImageOverlayState();
}

class _HdrImageOverlayState extends State<HdrImageOverlay> {
  static final _logger = Logger("HdrImageOverlay");
  static var _nextId = 0;

  final _id = "${_nextId++}";
  bool _requested = false;
  Size? _hdrSize;

  @override
  void dispose() {
    if (_requested) EnteHdrImage.release(_id).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final position = Scrollable.maybeOf(context)?.position;
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.zoomController,
        position,
        position?.isScrollingNotifier,
        route?.animation,
        route?.secondaryAnimation,
      ]),
      builder: (context, _) {
        final isSettled =
            _isAtRest(position) &&
            (route?.animation?.isCompleted ?? true) &&
            (route?.secondaryAnimation?.isDismissed ?? true);
        if (!isSettled) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final fitted = constraints.biggest;
            _prepare(context, fitted);
            final hdrSize = _hdrSize;
            final matchesFit =
                hdrSize != null &&
                (hdrSize.aspectRatio / fitted.aspectRatio - 1).abs() < 0.01;
            if (!matchesFit || widget.zoomController.isZoomed) {
              return const SizedBox.shrink();
            }
            return EnteHdrImageView(_id);
          },
        );
      },
    );
  }

  bool _isAtRest(ScrollPosition? position) {
    if (position == null) return true;
    if (position.isScrollingNotifier.value ||
        !position.hasPixels ||
        !position.hasViewportDimension) {
      return false;
    }
    final page = position.pixels / position.viewportDimension;
    return (page - page.roundToDouble()).abs() < 0.001;
  }

  void _prepare(BuildContext context, Size fitted) {
    final file = widget.file;
    if (_requested || file == null || fitted.isEmpty) return;
    _requested = true;
    final photo = widget.photo;
    final localId = photo.isSharedMediaToAppSandbox ? null : photo.localID;
    final display = View.of(context).display.size;
    final aspect = Size(fitted.aspectRatio, 1);
    final largestFit = max(
      applyBoxFit(BoxFit.contain, aspect, display).destination.longestSide,
      applyBoxFit(
        BoxFit.contain,
        aspect,
        display.flipped,
      ).destination.longestSide,
    );
    EnteHdrImage.prepare(
          _id,
          path: localId == null ? file.path : null,
          localId: localId,
          maxPixelSize: largestFit.ceil(),
        )
        .then((size) {
          if (mounted && size != null) setState(() => _hdrSize = size);
        })
        .catchError((Object e, StackTrace s) {
          _logger.warning("Could not prepare HDR image", e, s);
        });
  }
}
