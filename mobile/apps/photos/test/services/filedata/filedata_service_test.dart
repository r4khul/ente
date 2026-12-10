import "dart:async";

import "package:dio/dio.dart";
import "package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart"
    show PlatformInt64;
import "package:flutter_test/flutter_test.dart";
import "package:package_info_plus/package_info_plus.dart";
import "package:path_provider_platform_interface/path_provider_platform_interface.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/db/ml/db.dart";
import "package:photos/events/user_logged_out_event.dart";
import "package:photos/gateways/files/file_data_gateway.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/filedata/filedata_service.dart";
import "package:photos/services/filedata/model/file_data.dart";
import "package:photos/src/rust/api/ml_db_api.dart" as rust;
import "package:photos/src/rust/frb_generated.dart";
import "package:shared_preferences/shared_preferences.dart";

const _cursorKey = "fd.lastSyncTime";

final _store = _FakeMlStore();

void main() {
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    ServiceLocator.instance.init(
      prefs,
      Dio(),
      Dio(),
      Dio(),
      PackageInfo(
        appName: "Photos",
        packageName: "photos",
        version: "1.0.0",
        buildNumber: "1",
      ),
    );
    PathProviderPlatform.instance = _FakePathProvider();
    EntePhotosRust.initMock(api: _FakeRustApi());
  });

  setUp(() async {
    await prefs.remove(_cursorKey);
    _store.reset();
  });

  test(
    "shows a saved page's video previews before the sync finishes",
    () async {
      await MLDataDB.instance.putFDStatus([FDStatus.fromJson(_preview(7, 50))]);
      await prefs.setInt(_cursorKey, 50);
      final secondPage = Completer<List<Map<String, dynamic>>>();
      final gateway = _FakeGateway([
        () => [],
        () => [
          _preview(1, 100),
          _preview(1, 105, type: "mldata"),
          _preview(4, 110, type: "img_preview"),
        ],
        () => secondPage.future,
        () => [],
      ]);
      final service = FileDataService(prefs, gateway);
      await service.syncFDStatus();
      expect(service.previewIds.keys, [7]);

      final sync = service.syncFDStatus();
      await pumpEventQueue();
      expect(gateway.cursors, [50, 50, 110]);
      expect(service.previewIds.keys, unorderedEquals([7, 1]));
      secondPage.complete([_preview(2, 120), _preview(2, 130, type: "mldata")]);
      await sync;

      expect(gateway.cursors, [50, 50, 110, 130]);
      expect(service.previewIds.keys, unorderedEquals([7, 1, 2]));
      expect(prefs.getInt(_cursorKey), 130);
    },
  );

  test(
    "shows stored and saved previews when a later page fails, then resumes from the saved cursor",
    () async {
      await MLDataDB.instance.putFDStatus([FDStatus.fromJson(_preview(7, 50))]);
      final secondPage = Completer<List<Map<String, dynamic>>>();
      final gateway = _FakeGateway([
        () => [_preview(1, 100), _preview(2, 110)],
        () => secondPage.future,
        () => [_preview(3, 120)],
        () => [],
      ]);
      final service = FileDataService(prefs, gateway);

      final sync = service.syncFDStatus();
      await pumpEventQueue();
      expect(service.previewIds.keys, unorderedEquals([7, 1, 2]));
      secondPage.completeError(Exception("network"));
      await expectLater(sync, throwsException);

      expect(service.previewIds.keys, unorderedEquals([7, 1, 2]));
      expect(prefs.getInt(_cursorKey), 110);

      await service.syncFDStatus();

      expect(gateway.cursors, [0, 110, 110, 120]);
      expect(service.previewIds.keys, unorderedEquals([7, 1, 2, 3]));
      expect(prefs.getInt(_cursorKey), 120);
    },
  );

  test(
    "loads stored previews and keeps uploaded ones when syncs fail",
    () async {
      await MLDataDB.instance.putFDStatus([FDStatus.fromJson(_preview(7, 50))]);
      final service = FileDataService(
        prefs,
        _FakeGateway([
          () => throw Exception("offline"),
          () => throw Exception("offline"),
        ]),
      );
      service.appendPreview(42, "uploaded", 420);

      await expectLater(service.syncFDStatus(), throwsException);
      expect(service.previewIds.keys, unorderedEquals([7, 42]));

      service.appendPreview(43, "uploaded", 430);
      await expectLater(service.syncFDStatus(), throwsException);
      expect(service.previewIds.keys, unorderedEquals([7, 42, 43]));
    },
  );

  test(
    "keeps previews uploaded during a sync unless a stored row replaces them",
    () async {
      final page = Completer<List<Map<String, dynamic>>>();
      final gateway = _FakeGateway([
        () => [_preview(7, 50)],
        () => [],
        () => page.future,
        () => [],
      ]);
      final service = FileDataService(prefs, gateway);
      await service.syncFDStatus();
      final reloadStarted = Completer<void>();
      final reload = Completer<void>();
      _store.onPreviewRead = () {
        reloadStarted.complete();
        return reload.future;
      };

      final sync = service.syncFDStatus();
      await pumpEventQueue();
      service.appendPreview(1, "local", 10);
      service.appendPreview(42, "uploaded", 420);
      page.complete([_preview(1, 100)]);
      await reloadStarted.future;
      expect(service.previewIds[1]!.objectId, "obj-1");
      service.appendPreview(43, "uploaded", 430);
      reload.complete();
      await sync;

      expect(service.previewIds.keys, unorderedEquals([7, 1, 42, 43]));
      expect(service.previewIds[1]!.objectId, "obj-1");
      expect(service.previewIds[42]!.objectId, "uploaded");
    },
  );

  test(
    "drops the previous account's previews on logout, even mid-sync",
    () async {
      final page = Completer<List<Map<String, dynamic>>>();
      final gateway = _FakeGateway([
        () => [_preview(1, 100)],
        () => [],
        () => [],
        () => page.future,
        () => [_preview(2, 200)],
        () => [],
      ]);
      final service = FileDataService(prefs, gateway);
      Future<void> logout() async {
        await prefs.remove(_cursorKey);
        _store.reset();
        Bus.instance.fire(UserLoggedOutEvent());
        await pumpEventQueue();
      }

      await service.syncFDStatus();
      expect(service.previewIds.keys, [1]);
      final reloadStarted = Completer<void>();
      final reload = Completer<void>();
      _store.onPreviewRead = () {
        reloadStarted.complete();
        return reload.future;
      };

      var sync = service.syncFDStatus();
      await reloadStarted.future;
      await logout();
      expect(service.previewIds, isEmpty);
      reload.complete();
      await sync;
      expect(service.previewIds, isEmpty);

      sync = service.syncFDStatus();
      await logout();
      service.appendPreview(42, "uploaded", 420);
      final nextSync = service.syncFDStatus();
      await pumpEventQueue();
      expect(gateway.cursors, hasLength(4));
      page.complete([_preview(5, 150)]);
      await sync;
      await nextSync;
      expect(service.previewIds.keys, unorderedEquals([2, 42]));
    },
  );
}

Map<String, dynamic> _preview(
  int fileID,
  int updatedAt, {
  String type = "vid_preview",
}) => {
  "fileID": fileID,
  "userID": 1,
  "type": type,
  "size": fileID * 10,
  "objectID": "obj-$fileID",
  "updatedAt": updatedAt,
};

class _FakeGateway extends Fake implements FileDataGateway {
  _FakeGateway(this._pages);

  final List<FutureOr<List<Map<String, dynamic>>> Function()> _pages;
  final cursors = <int>[];

  @override
  Future<Map<String, dynamic>> getStatusDiff({
    required int lastUpdatedAt,
  }) async {
    final page = _pages[cursors.length];
    cursors.add(lastUpdatedAt);
    return {"diff": await page()};
  }
}

class _FakeMlStore extends Fake implements rust.MlStore {
  final _rows = <(int, String), rust.FdStatus>{};
  Future<void> Function()? onPreviewRead;

  void reset() {
    _rows.clear();
    onPreviewRead = null;
  }

  @override
  Future<void> putFdStatus({required List<rust.FdStatus> fdStatusList}) async {
    for (final status in fdStatusList) {
      _rows[(status.fileId, status.dataType)] = status;
    }
  }

  @override
  Future<Map<PlatformInt64, rust.PreviewInfo>> getFileIdsVidPreview() async {
    final snapshot = {
      for (final row in _rows.values)
        if (row.dataType == "vid_preview")
          row.fileId: rust.PreviewInfo(
            objectId: row.objectId!,
            objectSize: row.size,
          ),
    };
    final hook = onPreviewRead;
    onPreviewRead = null;
    await hook?.call();
    return snapshot;
  }
}

class _FakeRustApi extends Fake implements EntePhotosRustApi {
  @override
  Future<rust.MlStore> crateApiMlDbApiMlStoreOpen({
    required String path,
  }) async => _store;
}

class _FakePathProvider extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => "documents";
}
