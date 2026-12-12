import "dart:async";

import "package:logging/logging.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/db/ml/db.dart";
import "package:photos/events/user_logged_out_event.dart";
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
  int _session = 0;
  Future<void>? _pageWrite;
  Future<void>? _syncFDStatusFuture;
  int _syncFDStatusSession = 0;

  FileDataService(this._prefs, this._gateway) {
    _logger.info("FileDataService constructor called");
    previewIds = <int, PreviewInfo>{};
    Bus.instance.on<UserLoggedOutEvent>().listen((_) => clearCache());
  }

  Future<void> clearCache() async {
    _session++;
    previewIds = <int, PreviewInfo>{};
    _previewIdsLoaded = false;
    await _pageWrite?.catchError((_) {});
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
      if (_syncFDStatusSession != _session) {
        return existing.then(
          (_) => syncFDStatus(),
          onError: (_) => syncFDStatus(),
        );
      }
      _logger.info("syncFDStatus already running, joining existing run");
      return existing;
    }
    _syncFDStatusSession = _session;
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
    final session = _session;
    final appendedPreviews = <int, PreviewInfo>{
      if (!_previewIdsLoaded) ...previewIds,
    };
    _previewsAppendedDuringSync = appendedPreviews;
    try {
      bool hasMoreData = false;
      do {
        final lastTime = _prefs.getInt("fd.lastSyncTime") ?? 0;
        final res = await _gateway.getStatusDiff(lastUpdatedAt: lastTime);
        if (session != _session) return;
        final data = (res["diff"] ?? []) as List;
        final List<FDStatus> result = [];
        int maxUpdatedAt = lastTime;
        for (var entry in data) {
          result.add(FDStatus.fromJson(entry));
          if (entry["updatedAt"] > maxUpdatedAt) {
            maxUpdatedAt = entry["updatedAt"];
          }
        }
        final pageWrite = MLDataDB.instance.putFDStatus(result);
        _pageWrite = pageWrite;
        await pageWrite;
        if (session != _session) return;
        await _prefs.setInt("fd.lastSyncTime", maxUpdatedAt);
        _logger.info('found ${result.length} fd entries');
        hasMoreData = result.isNotEmpty;
        if (hasMoreData) {
          await _cacheSavedPreviews(result, appendedPreviews, session);
        }
        if (session != _session) return;
      } while (hasMoreData);
      await _reloadPreviewIds(appendedPreviews, session);
    } catch (e) {
      if (session != _session) return;
      if (!_previewIdsLoaded || previewIds.isEmpty) {
        await _reloadPreviewIds(appendedPreviews, session);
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
    int session,
  ) async {
    if (!_previewIdsLoaded) {
      return _reloadPreviewIds(appendedPreviews, session);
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

  Future<void> _reloadPreviewIds(
    Map<int, PreviewInfo> appendedPreviews,
    int session,
  ) async {
    final reloaded = await MLDataDB.instance.getFileIDsVidPreview();
    if (session != _session) return;
    appendedPreviews.forEach((id, preview) {
      reloaded.putIfAbsent(id, () => preview);
    });
    previewIds = reloaded;
    _previewIdsLoaded = true;
  }
}
