import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path_provider_platform_interface/path_provider_platform_interface.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/db/device_files_db.dart";
import "package:photos/db/files_db.dart";
import "package:photos/events/backup_preview_event.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/module/upload/model/media_upload_data.dart";
import "package:photos/module/upload/service/file_uploader.dart";
import "package:photos/services/app_lifecycle_service.dart";
import "package:photos/services/sync/sync_service.dart";
import "package:photos/src/rust/frb_generated.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final files = FilesDB.instance;
  late Directory directory;
  late PathProviderPlatform previousPathProvider;

  setUpAll(() async {
    EntePhotosRust.initMock(api: _PhotosRustApi());
    directory = await Directory.systemTemp.createTemp("files_db_hash_");
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _PathProvider(directory.path);
  });

  tearDownAll(() async {
    await (await files.sqliteAsyncDB).close();
    PathProviderPlatform.instance = previousPathProvider;
    await directory.delete(recursive: true);
  });

  test("matches owned hashes and treats shared hashes as data", () async {
    await files.clearTable();
    await files.insertMultiple([
      _storedFile(uploadedFileID: 1, ownerID: 7, hash: "owned-hash"),
      _storedFile(uploadedFileID: 2, ownerID: 8, hash: "other-owner-hash"),
      _storedFile(uploadedFileID: 3, ownerID: 8, hash: "owned-hash"),
      _storedFile(uploadedFileID: 4, ownerID: 7, hash: "image-hash:video-hash"),
      _storedFile(uploadedFileID: 5, ownerID: 7, hash: "quote'only"),
    ]);

    final ordinary = await files
        .getUserOwnedFilesWithSameHashForGivenListOfFiles([
          _sharedFile("owned-hash"),
          _sharedFile("other-owner-hash"),
          _sharedFile("image-hash:video-hash"),
        ], 7);
    expect(
      ordinary.keys,
      unorderedEquals(["owned-hash", "image-hash:video-hash"]),
    );
    expect(ordinary["owned-hash"]?.uploadedFileID, 1);
    expect(ordinary["owned-hash"]?.ownerID, 7);
    expect(ordinary["image-hash:video-hash"]?.uploadedFileID, 4);

    final quoted = await files.getUserOwnedFilesWithSameHashForGivenListOfFiles(
      [_sharedFile("quote'only")],
      7,
    );
    expect(quoted.keys, ["quote'only"]);
    expect(quoted["quote'only"]?.uploadedFileID, 5);
  });

  test(
    "backup previews require the saved upload in the target album",
    () async {
      await files.clearTable();
      EnteFile row(int id, int album) =>
          _storedFile(uploadedFileID: id, ownerID: 7, hash: "hash")
            ..collectionID = album;
      final photo = row(1, 10);
      await files.insertMultiple([photo, row(1, 20), row(2, 30)]);
      final bytes = Uint8List.fromList([1, 2, 3]);
      final previews = <BackupPreviewEvent>[];
      final subscription = Bus.instance.on<BackupPreviewEvent>().listen(
        previews.add,
      );
      addTearDown(subscription.cancel);
      Future<void> emit(Uint8List? thumbnail, {bool deleted = false}) =>
          FileUploader.instance.emitBackupPreview(
            photo,
            MediaUploadData(
              sourceFile: File("preview.jpg"),
              thumbnail: thumbnail,
              isDeleted: deleted,
              fileHash: "hash",
              derivedMetadata: const DerivedMediaMetadata(),
            ),
          );
      await emit(bytes);
      AppLifecycleService.instance.isForeground = true;
      addTearDown(() => AppLifecycleService.instance.isForeground = false);
      await emit(null);
      await emit(bytes, deleted: true);
      final session = SyncService.instance.largeBackupSessionTracker;
      session.setStandbyScreenActive(true);
      await emit(bytes);
      session.setStandbyScreenActive(false);
      await emit(bytes);
      await files.insertMultiple([row(1, 10)..hash = "edited"]);
      await emit(bytes);
      await files.removeFromCollection(10, [1]);
      await emit(bytes);
      expect(previews.single.file.uploadedFileID, 1);
      expect(previews.single.file.collectionID, 10);
      expect(previews.single.thumbnail, same(bytes));
    },
  );

  test("merges results across hash lookup batches", () async {
    await files.clearTable();
    const count = 1001;
    final hashes = List.generate(count, (index) => "hash-$index");
    await files.insertMultiple([
      for (var index = 0; index < count; index++)
        _storedFile(uploadedFileID: index + 1, ownerID: 7, hash: hashes[index]),
    ]);

    final matches = await files
        .getUserOwnedFilesWithSameHashForGivenListOfFiles(
          hashes.map(_sharedFile).toList(),
          7,
        );

    expect(matches, hasLength(count));
    expect(matches["hash-1000"]?.uploadedFileID, 1001);
  });

  test("looks up files by uploaded ID and collection", () async {
    await files.clearTable();
    const pairs = [(1, 10), (1, 20), (-1, 10), (1, -1), (-1, -1)];
    await files.insertMultiple([
      for (final (id, collection) in pairs)
        _storedFile(uploadedFileID: id, ownerID: 7, hash: "")
          ..collectionID = collection,
    ]);
    for (final (id, collection) in pairs) {
      final file = await files.getUploadedFile(id, collection);
      expect(file, isNotNull);
      expect(file!.uploadedFileID, id == -1 ? null : id);
      expect(file.collectionID, collection == -1 ? null : collection);
    }
    expect(await files.getUploadedFile(2, 10), isNull);
    final db = await files.sqliteAsyncDB;
    await db.execute(
      "UPDATE files SET uploaded_file_id = NULL WHERE collection_id = 20",
    );
    expect(await files.getUploadedFile(1, 20), isNull);
  });

  test("writes and removes device album mappings across chunks", () async {
    final db = await files.sqliteAsyncDB;
    await db.execute("DELETE FROM device_files");
    await db.execute(
      "INSERT INTO device_files (id, path_id) VALUES ('0', 'album-a')",
    );
    final shared = {for (var i = 0; i < 7001; i++) "$i"};
    final mappings = {
      "album-a": shared,
      "album-b": shared,
      "album-c": {for (var i = 0; i < 7001; i++) "c-$i"},
    };

    await files.insertPathIDToLocalIDMapping(mappings);
    expect(await files.getDevicePathIDToLocalIDMap(), mappings);

    await files.deletePathIDToLocalIDMapping({
      "album-a": mappings["album-a"]!,
      "album-b": {for (var i = 1; i < 7001; i++) "$i"},
    });
    expect(await files.getDevicePathIDToLocalIDMap(), {
      "album-b": {"0"},
      "album-c": mappings["album-c"],
    });
  });
}

EnteFile _storedFile({
  required int uploadedFileID,
  required int ownerID,
  required String hash,
}) => EnteFile()
  ..uploadedFileID = uploadedFileID
  ..ownerID = ownerID
  ..collectionID = 10
  ..title = "photo.jpg"
  ..fileType = FileType.image
  ..creationTime = 100
  ..modificationTime = 100
  ..hash = hash;

EnteFile _sharedFile(String hash) => EnteFile()
  ..ownerID = 9
  ..hash = hash;

class _PhotosRustApi extends Fake implements EntePhotosRustApi {
  @override
  int crateApiMetadataApiPhotoLocalTime({
    required int creationTime,
    String? localDateTime,
    required int utcOffsetSeconds,
  }) => creationTime;
}

class _PathProvider extends PathProviderPlatform {
  _PathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
