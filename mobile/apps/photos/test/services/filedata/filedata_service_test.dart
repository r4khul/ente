import "dart:async";

import "package:dio/dio.dart";
import "package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart"
    show PlatformInt64;
import "package:flutter_test/flutter_test.dart";
import "package:package_info_plus/package_info_plus.dart";
import "package:path_provider_platform_interface/path_provider_platform_interface.dart";
import "package:photos/gateways/files/file_data_gateway.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/filedata/filedata_service.dart";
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

  test("loads previews from every page of a multi-page sync", () async {
    final gateway = _FakeGateway([
      () => [_preview(1, 100), _preview(2, 110)],
      () => [_preview(3, 120), _mlData(4, 130)],
      () => [],
    ]);
    final service = FileDataService(prefs, gateway);

    await service.syncFDStatus();

    expect(gateway.cursors, [0, 110, 130]);
    expect(service.previewIds.keys, unorderedEquals([1, 2, 3]));
    expect(prefs.getInt(_cursorKey), 130);
  });

  test(
    "keeps saved pages visible when a later page fails and resumes from the saved cursor",
    () async {
      _store.putRows([_preview(7, 50)]);
      final gateway = _FakeGateway([
        () => [_preview(1, 100), _preview(2, 110)],
        () => throw Exception("network"),
        () => [_preview(3, 120)],
        () => [],
      ]);
      final service = FileDataService(prefs, gateway);

      await expectLater(service.syncFDStatus(), throwsException);

      expect(service.previewIds.keys, unorderedEquals([7, 1, 2]));
      expect(prefs.getInt(_cursorKey), 110);

      await service.syncFDStatus();

      expect(gateway.cursors, [0, 110, 110, 120]);
      expect(service.previewIds.keys, unorderedEquals([7, 1, 2, 3]));
      expect(prefs.getInt(_cursorKey), 120);
    },
  );

  test("shows a saved page's previews before the sync finishes", () async {
    _store.putRows([_preview(7, 50)]);
    final secondPage = Completer<List<Map<String, dynamic>>>();
    final gateway = _FakeGateway([
      () => [],
      () => [_preview(1, 100)],
      () => secondPage.future,
      () => [],
    ]);
    final service = FileDataService(prefs, gateway);
    await service.syncFDStatus();
    expect(service.previewIds.keys, [7]);

    final sync = service.syncFDStatus();
    await pumpEventQueue();
    expect(gateway.cursors, hasLength(3));
    expect(service.previewIds.keys, containsAll([7, 1]));
    secondPage.complete([_preview(2, 110)]);
    await sync;

    expect(service.previewIds.keys, unorderedEquals([7, 1, 2]));
  });

  test("loads stored previews when an upload filled the cache first", () async {
    _store.putRows([_preview(7, 50)]);
    final gateway = _FakeGateway([
      () => [_preview(1, 100), _preview(42, 110)],
      () => throw Exception("network"),
    ]);
    final service = FileDataService(prefs, gateway);
    service.appendPreview(42, "obj-42", 420);

    await expectLater(service.syncFDStatus(), throwsException);

    expect(service.previewIds.keys, unorderedEquals([7, 1, 42]));
  });

  test(
    "loads stored previews when the first page fails on a cold cache",
    () async {
      _store.putRows([_preview(7, 50)]);
      final service = FileDataService(
        prefs,
        _FakeGateway([() => throw Exception("offline")]),
      );

      await expectLater(service.syncFDStatus(), throwsException);

      expect(service.previewIds.keys, [7]);
    },
  );

  test(
    "keeps a preview uploaded while the last diff page is in flight",
    () async {
      final lastPage = Completer<List<Map<String, dynamic>>>();
      final gateway = _FakeGateway([
        () => [_preview(1, 100)],
        () => lastPage.future,
      ]);
      final service = FileDataService(prefs, gateway);

      final sync = service.syncFDStatus();
      await pumpEventQueue();
      expect(gateway.cursors, [0, 100]);
      service.appendPreview(42, "uploaded", 420);
      expect(service.previewIds, contains(42));
      lastPage.complete([]);
      await sync;

      expect(service.previewIds.keys, unorderedEquals([1, 42]));
      expect(service.previewIds[42]!.objectId, "uploaded");
    },
  );

  test("keeps a preview uploaded while the cache reloads", () async {
    final gateway = _FakeGateway([
      () => [_preview(1, 100)],
      () => [],
    ]);
    final service = FileDataService(prefs, gateway);
    final reloadStarted = Completer<void>();
    final reload = Completer<void>();
    _store.onPreviewRead = () {
      reloadStarted.complete();
      return reload.future;
    };

    final sync = service.syncFDStatus();
    await reloadStarted.future;
    service.appendPreview(42, "uploaded", 420);
    reload.complete();
    await sync;

    expect(service.previewIds.keys, unorderedEquals([1, 42]));
  });

  test("prefers the stored preview over one appended during sync", () async {
    final page = Completer<List<Map<String, dynamic>>>();
    final gateway = _FakeGateway([() => page.future, () => []]);
    final service = FileDataService(prefs, gateway);

    final sync = service.syncFDStatus();
    await pumpEventQueue();
    service.appendPreview(1, "local", 10);
    page.complete([_preview(1, 100)]);
    await sync;

    expect(service.previewIds[1]!.objectId, "obj-1");
  });
}

Map<String, dynamic> _preview(int fileID, int updatedAt) => {
  "fileID": fileID,
  "userID": 1,
  "type": "vid_preview",
  "size": fileID * 10,
  "objectID": "obj-$fileID",
  "updatedAt": updatedAt,
};

Map<String, dynamic> _mlData(int fileID, int updatedAt) => {
  "fileID": fileID,
  "userID": 1,
  "type": "mldata",
  "size": fileID * 10,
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
  final _rows = <int, rust.FdStatus>{};
  Future<void> Function()? onPreviewRead;

  void reset() {
    _rows.clear();
    onPreviewRead = null;
  }

  void putRows(List<Map<String, dynamic>> rows) {
    for (final row in rows) {
      _rows[row["fileID"] as int] = rust.FdStatus(
        fileId: row["fileID"] as int,
        userId: row["userID"] as int,
        dataType: row["type"] as String,
        size: row["size"] as int,
        objectId: row["objectID"] as String?,
        updatedAt: row["updatedAt"] as int,
      );
    }
  }

  @override
  Future<void> putFdStatus({required List<rust.FdStatus> fdStatusList}) async {
    for (final status in fdStatusList) {
      _rows[status.fileId] = status;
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
