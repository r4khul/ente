import "dart:async";

import "package:logging/logging.dart";
import "package:photos/db/ml/db.dart";
import "package:photos/gateways/files/file_data_gateway.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/filedata/model/file_data.dart";
import "package:shared_preferences/shared_preferences.dart";

class FileDataService {
  final _logger = Logger("FileDataService");
  final SharedPreferences _prefs;
  final FileDataGateway _gateway;
  late Map<int, PreviewInfo> previewIds;
  bool _previewIdsLoaded = false;
  Map<int, PreviewInfo>? _previewsAppendedDuringSync;
  Future<void>? _syncFDStatusFuture;

  FileDataService(this._prefs, this._gateway) {
    _logger.info("FileDataService constructor called");
    previewIds = <int, PreviewInfo>{};
  }

  // Update the local preview cache without syncing after every upload.
  void appendPreview(int id, String objectId, int objectSize) {
    if (previewIds.containsKey(id)) return;
    final preview = PreviewInfo(objectId: objectId, objectSize: objectSize);
    previewIds[id] = preview;
    _previewsAppendedDuringSync?[id] = preview;
  }

  Future<void> syncFDStatus() {
    final existing = _syncFDStatusFuture;
    if (existing != null) {
      _logger.info("syncFDStatus already running, joining existing run");
      return existing;
    }
    final future = _syncFDStatusInternal();
    _syncFDStatusFuture = future;
    return future.whenComplete(() {
      if (identical(_syncFDStatusFuture, future)) {
        _syncFDStatusFuture = null;
      }
    });
  }

  Future<void> _syncFDStatusInternal() async {
    if (isLocalGalleryMode) {
      _logger.fine("Skipping file data sync in local gallery mode");
      return;
    }
    final appendedPreviews = <int, PreviewInfo>{};
    _previewsAppendedDuringSync = appendedPreviews;
    try {
      bool hasMoreData = false;
      do {
        final lastTime = _prefs.getInt("fd.lastSyncTime") ?? 0;
        final res = await _gateway.getStatusDiff(lastUpdatedAt: lastTime);
        final data = (res["diff"] ?? []) as List;
        final List<FDStatus> result = [];
        int maxUpdatedAt = lastTime;
        for (var entry in data) {
          result.add(FDStatus.fromJson(entry));
          if (entry["updatedAt"] > maxUpdatedAt) {
            maxUpdatedAt = entry["updatedAt"];
          }
        }
        await MLDataDB.instance.putFDStatus(result);
        await _prefs.setInt("fd.lastSyncTime", maxUpdatedAt);
        _logger.info('found ${result.length} fd entries');
        hasMoreData = result.isNotEmpty;
        if (hasMoreData) {
          await _cacheSavedPreviews(result, appendedPreviews);
        }
      } while (hasMoreData);
      await _reloadPreviewIds(appendedPreviews);
    } catch (e) {
      if (!_previewIdsLoaded) {
        await _reloadPreviewIds(appendedPreviews);
      }
      _logger.severe("Failed to syncDiff", e);
      rethrow;
    } finally {
      _previewsAppendedDuringSync = null;
    }
  }

  Future<void> _cacheSavedPreviews(
    List<FDStatus> statuses,
    Map<int, PreviewInfo> appendedPreviews,
  ) async {
    if (!_previewIdsLoaded) {
      return _reloadPreviewIds(appendedPreviews);
    }
    for (final status in statuses) {
      final objectID = status.objectID;
      if (status.type == "vid_preview" && objectID != null) {
        previewIds[status.fileID] = PreviewInfo(
          objectId: objectID,
          objectSize: status.size,
        );
      }
    }
  }

  Future<void> _reloadPreviewIds(Map<int, PreviewInfo> appendedPreviews) async {
    final reloaded = await MLDataDB.instance.getFileIDsVidPreview();
    appendedPreviews.forEach((id, preview) {
      reloaded.putIfAbsent(id, () => preview);
    });
    previewIds = reloaded;
    _previewIdsLoaded = true;
  }
}
