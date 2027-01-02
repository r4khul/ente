import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photos/core/configuration.dart';
import 'package:photos/core/errors.dart';
import 'package:photos/core/event_bus.dart';
import 'package:photos/db/file_updation_db.dart';
import 'package:photos/db/files_db.dart';
import 'package:photos/db/ignored_files_db.dart';
import 'package:photos/events/local_photos_updated_event.dart';
import 'package:photos/events/sync_status_update_event.dart';
import 'package:photos/main.dart' as app;
import 'package:photos/models/collection/action.dart';
import 'package:photos/models/file/file.dart';
import 'package:photos/module/upload/service/file_uploader.dart';
import 'package:photos/service_locator.dart';
import 'package:photos/services/app_lifecycle_service.dart';
import 'package:photos/services/collections_service.dart';
import 'package:photos/services/sync/local_sync_service.dart';
import 'package:photos/services/sync/remote_sync_service.dart';
import 'package:photos/services/sync/sync_service.dart';

import 'backup_preparation_test.dart' show PreparationFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final collections = _Collections();
  final local = _LocalSync();
  final events = <SyncStatusUpdate>[];
  final uploader = _Uploader();
  late PreparationFixture fixture;
  late RemoteSyncService remote;
  late SyncService backup;

  setUpAll(() async {
    final wasBackground = app.isProcessBg;
    app.isProcessBg = false;
    addTearDown(() => app.isProcessBg = wasBackground);
    fixture = await PreparationFixture.create();
    addTearDown(fixture.close);
    addTearDown(() async => (await FileUpdationDB.instance.database).close());
    addTearDown(() async => (await IgnoredFilesDB.instance.database).close());
    final prefs = ServiceLocator.instance.prefs;
    await prefs.setBool('ls.internal_user_disabled', true);
    await prefs.setString('remote_flags', '{}');
    await prefs.setBool(RemoteSyncService.kHasSyncedEditTime, true);
    await prefs.setBool(RemoteSyncService.kHasSyncedArchiveKey, true);
    AppLifecycleService.instance
      ..init(prefs)
      ..isForeground = true;
    ServiceLocator.instance.enteDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(
            requestOptions: options,
            data: {'diff': [], 'hasMore': false},
          ),
        ),
      ),
    );
    FileUploader.instance = uploader;
    remote = RemoteSyncService.forTesting(
      filesDB: FilesDB.instance,
      configuration: _Configuration(),
      collectionsService: collections,
    );
    remote.init(prefs);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
          (_) async => null,
        );
    backup = SyncService.forTesting(local, remote);
    await backup.init(prefs);
    final subscription = Bus.instance.on<SyncStatusUpdate>().listen(events.add);
    addTearDown(subscription.cancel);
  });

  setUp(() async {
    await fixture.reset();
    events.clear();
    local.syncAllCalls = 0;
    local.changed = false;
    collections.synced = true;
    collections.onSync = () async {};
    uploader.cleanedUp = false;
  });

  const pausedUpload = [SyncStatus.preparingForUpload, SyncStatus.paused];
  final disconnected = DioException.connectionError(
    requestOptions: RequestOptions(path: '/upload'),
    reason: 'Broken pipe',
  );

  Future<void> expectBackup(bool success, List<SyncStatus> statuses) async {
    events.clear();
    expect(await backup.sync(), success);
    await pumpEventQueue();
    expect(events.map((e) => e.status), statuses);
  }

  test('a disconnected upload stays paused until a successful retry', () async {
    expect(flagService.internalUser, isFalse);
    await fixture.file('photo', collection: 1);
    uploader.onUpload = (_) async => throw disconnected;

    final owner = remote.sync();
    await expectBackup(false, pausedUpload);
    expect(await owner, isFalse);
    expect(await fixture.pendingIDs(), ['photo']);
    expect(events.last.reason, 'Waiting for network...');
    expect(local.syncAllCalls, 1);

    collections.onSync = () async => throw disconnected;
    await expectBackup(false, [SyncStatus.paused]);

    collections.onSync = () async {};
    uploader.onUpload = (file) async {
      await fixture.raw.execute('UPDATE files SET uploaded_file_id = 10');
      return file..uploadedFileID = 10;
    };
    await expectBackup(true, [
      SyncStatus.preparingForUpload,
      SyncStatus.completedBackup,
    ]);
    expect(await fixture.pendingIDs(), isEmpty);
  });

  test('a cancellation cannot mask a disconnected upload', () async {
    await fixture.file('cancel', collection: 1, created: 101);
    await fixture.file('photo', collection: 1);
    uploader.onUpload = (file) async {
      if (file.localID == 'cancel') throw UserCancelledUploadError();
      throw disconnected;
    };
    await expectBackup(false, pausedUpload);
    await fixture.raw.execute('UPDATE files SET collection_id = NULL');
    await expectBackup(true, [SyncStatus.completedBackup]);
  });

  test('an empty queue completes after applying the remote diff', () async {
    collections.synced = false;
    await expectBackup(true, [
      SyncStatus.applyingRemoteDiff,
      SyncStatus.completedBackup,
    ]);
    expect(uploader.cleanedUp, isTrue);
  });

  test('deferring a video does not exclude it from backup', () async {
    await fixture.file('video', collection: 1);
    await fixture.raw.execute('UPDATE files SET file_type = 1');
    addTearDown(() => AppLifecycleService.instance.isForeground = true);
    addTearDown(() => backupSettings.setBackupVideos(true));
    uploader.onUpload = (_) async {
      AppLifecycleService.instance.isForeground = false;
      throw disconnected;
    };

    await expectBackup(false, pausedUpload);
    await expectBackup(false, [SyncStatus.paused]);
    await backupSettings.setBackupVideos(false);
    await expectBackup(true, [SyncStatus.completedBackup]);
    expect(await fixture.pendingIDs(), ['video']);
  });

  Future<void> expectPermissionFailure(
    Future<bool> result,
    NoMediaLocationAccessError denied,
  ) async {
    expect(await result, isFalse);
    await pumpEventQueue();
    expect(events.single.status, SyncStatus.error);
    expect(events.single.error, same(denied));
  }

  test(
    'photo updates show one access error and stop a joining backup',
    () async {
      final started = Completer<void>();
      final pending = Completer<void>();
      collections.onSync = () {
        started.complete();
        return pending.future;
      };
      Bus.instance.fire(LocalPhotosUpdatedEvent([], source: 'test'));
      await started.future;
      final joined = backup.sync();
      await pumpEventQueue();
      final denied = NoMediaLocationAccessError();
      pending.completeError(denied);

      await expectPermissionFailure(joined, denied);
      expect(local.syncAllCalls, 0);
    },
  );

  test('a silent sync handles missing access and allows retry', () async {
    final denied = NoMediaLocationAccessError();
    collections.onSync = () async => throw denied;
    await expectPermissionFailure(remote.sync(silently: true), denied);

    final wifi = WiFiUnavailableError();
    collections.onSync = () async => throw wifi;
    final owner = expectLater(remote.sync(silently: true), throwsA(same(wifi)));
    expect(await backup.sync(), isFalse);
    await owner;
    await pumpEventQueue();
    expect(events.last.status, SyncStatus.paused);
  });

  test('share approval pulls again after an in-flight sync', () async {
    final started = Completer<void>();
    final pending = Completer<void>();
    var pulls = 0;
    collections.onSync = () async {
      if (++pulls == 1) {
        started.complete();
        await pending.future;
      }
      throw Exception('remote failure');
    };

    final first = remote.sync();
    await started.future;
    final approval = remote.syncAfterShareAcceptance();
    pending.complete();
    await first;
    await approval;
    expect(pulls, 2);
  });

  test('a non-fatal remote error still lets both callers continue', () async {
    collections.onSync = () async => throw Exception('remote failure');
    final owner = remote.sync();
    final joined = remote.sync();
    expect(await owner, isTrue);
    expect(await joined, isTrue);
    await pumpEventQueue();
    expect(events, isEmpty);
  });

  test('missing access on the second remote sync stops backup', () async {
    local.changed = true;
    final denied = NoMediaLocationAccessError();
    collections.onSync = () async {
      if (local.syncAllCalls == 0) throw Exception('remote failure');
      throw denied;
    };
    await expectPermissionFailure(backup.sync(), denied);
    expect(local.syncAllCalls, 1);
  });
}

class _LocalSync extends Fake implements LocalSyncService {
  int syncAllCalls = 0;
  bool changed = false;

  @override
  Future<void> sync() async {}

  @override
  bool hasCompletedFirstImportOrBypassed() => true;

  @override
  Future<bool> syncAll() async {
    syncAllCalls++;
    return changed;
  }
}

class _Configuration extends Fake implements Configuration {
  @override
  bool hasConfiguredAccount() => true;

  @override
  int getUserID() => 42;
}

class _Collections extends Fake implements CollectionsService {
  late Future<void> Function() onSync;
  bool synced = true;

  @override
  bool hasSyncedCollections() => synced;

  @override
  Future<List<CollectionAction>> fetchPendingRemovalActions() async => [];

  @override
  Future<Map<int, int>> getCollectionIDsToBeSynced() async => {};

  @override
  Future<void> sync() async {
    await onSync();
    synced = true;
  }
}

class _Uploader extends Fake implements FileUploader {
  late Future<EnteFile> Function(EnteFile) onUpload;
  bool cleanedUp = false;

  @override
  Future<void> verifyMediaLocationAccess() async {}

  @override
  Future<void> checkNetworkForUpload({bool isForceUpload = false}) async {}

  @override
  Future<void> validateUploadEligibility() async {}

  @override
  Future<EnteFile> upload(EnteFile file, int collectionID) => onUpload(file);

  @override
  int getCurrentSessionUploadCount() => 0;

  @override
  Future<void> removeStaleFiles() async {
    cleanedUp = true;
  }
}
