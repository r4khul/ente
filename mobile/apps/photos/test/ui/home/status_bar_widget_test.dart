import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:ente_strings/ente_strings.dart";
import "package:flutter_svg/flutter_svg.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path_provider_platform_interface/path_provider_platform_interface.dart";
import "package:photos/core/configuration.dart";
import "package:photos/core/errors.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/db/files_db.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/events/collection_updated_event.dart";
import "package:photos/events/file_uploaded_event.dart";
import "package:photos/events/files_updated_event.dart";
import "package:photos/events/force_reload_home_gallery_event.dart";
import "package:photos/events/local_photos_updated_event.dart";
import "package:photos/events/sync_status_update_event.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/models/metadata/common_keys.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/collections_service.dart";
import "package:photos/services/sync/sync_service.dart";
import "package:photos/src/rust/frb_generated.dart";
import "package:photos/ui/home/backup_status_indicator.dart";
import "package:photos/ui/home/header_error_widget.dart";
import "package:photos/ui/home/status_bar_widget.dart";

import "../account/accounts_test_support.dart";
import "../sharing/library_sharing_test_helpers.dart";

void main() {
  late Directory directory;
  late PathProviderPlatform previousPathProvider;

  setUpAll(() async {
    await initializeAccountsTest(FakeAccountsClient());
    await Configuration.instance.setUserID(1);
    await flagService.tryRefreshFlags();
    EntePhotosRust.dispose();
    EntePhotosRust.initMock(api: _LocalTimeRustApi());
    directory = await Directory.systemTemp.createTemp("status_bar_");
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _PathProvider(directory.path);
  });

  tearDownAll(() async {
    await (await FilesDB.instance.sqliteAsyncDB).close();
    PathProviderPlatform.instance = previousPathProvider;
    await directory.delete(recursive: true);
  });

  final indicator = find.byType(BackupStatusIndicator);
  final syncing = SyncStatusUpdate(SyncStatus.applyingRemoteDiff);
  SyncStatusUpdate preparing(int? total) =>
      SyncStatusUpdate(SyncStatus.preparingForUpload, total: total);
  SyncStatusUpdate uploading(int completed, int total) => SyncStatusUpdate(
    SyncStatus.inProgress,
    completed: completed,
    total: total,
  );
  final paused = SyncStatusUpdate(
    SyncStatus.paused,
    reason: "Waiting for WiFi...",
  );
  SyncStatusUpdate completed() => SyncStatusUpdate(SyncStatus.completedBackup);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double textScale = 1,
    double width = 320,
    Locale locale = const Locale("en"),
  }) => tester.pumpWidget(
    MaterialApp(
      theme: darkThemeData,
      localizationsDelegates: StringsLocalizations.localizationsDelegates,
      supportedLocales: StringsLocalizations.supportedLocales,
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );

  Future<void> fire(WidgetTester tester, Object event) async {
    Bus.instance.fire(event);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets("each sync status shows its caption, progress and icon", (
    tester,
  ) async {
    await show(tester, const SyncStatusWidget());
    final stopped = SyncStatusUpdate(
      SyncStatus.completedBackup,
      wasStopped: true,
    );
    final done = completed();
    final rows = [
      (
        SyncStatusUpdate(SyncStatus.startedFirstGalleryImport),
        "Loading gallery...",
        null,
      ),
      (
        SyncStatusUpdate(SyncStatus.completedFirstGalleryImport),
        "Loading gallery...",
        null,
      ),
      (syncing, "Syncing...", null),
      (preparing(null), "Encrypting backup...", null),
      (preparing(1), "Preserving 1 memory...", null),
      (preparing(1234), "Preserving 1,234 memories...", null),
      (uploading(1, 4), "1/4 memories preserved", 0.25),
      (paused, paused.reason, null),
      (stopped, "Sync stopped", null),
      (done, "All memories preserved", 1.0),
    ];
    for (final (event, caption, progress) in rows) {
      await fire(tester, event);
      expect(find.text(caption), findsOneWidget);
      expect(
        tester.widget<BackupStatusIndicator>(indicator).progress,
        progress,
      );
      expect(
        find.byIcon(Icons.pause_rounded),
        event == paused || event == stopped ? findsOneWidget : findsNothing,
      );
      expect(
        find.byIcon(Icons.check_rounded),
        event == done ? findsOneWidget : findsNothing,
      );
    }

    await fire(tester, uploading(999, 1000));
    expect(
      tester.getSemantics(indicator),
      isSemantics(label: "999/1,000 memories preserved", value: "99%"),
    );
    await fire(
      tester,
      SyncStatusUpdate(SyncStatus.error, error: NoActiveSubscriptionError()),
    );
    expect(indicator, findsNothing);
  });

  testWidgets("the latest new upload shows while it is on the home gallery", (
    tester,
  ) async {
    final collections = CollectionsService.instance.collectionIDToCollections;
    collections[1] = librarySharingTestAlbum(1);
    collections[2] = librarySharingTestAlbum(2)
      ..mMdVersion = 1
      ..magicMetadata.visibility = archiveVisibility;
    collections[3] = librarySharingTestAlbum(3);
    addTearDown(collections.clear);
    final thumbnail = base64Decode(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==",
    );
    EnteFile file(int id, int collectionID) => EnteFile()
      ..uploadedFileID = id
      ..ownerID = 1
      ..collectionID = collectionID
      ..localID = "local-$id-$collectionID"
      ..title = "$id.jpg"
      ..deviceFolder = "Camera"
      ..fileType = FileType.image
      ..creationTime = DateTime(2026, 1, id).microsecondsSinceEpoch
      ..modificationTime = DateTime(2026, 1, id).microsecondsSinceEpoch;
    final photo = file(1, 1), archivedAlbumPhoto = file(2, 2);
    final image = find.byType(Image);
    Future<void> database(Future<void> Function(FilesDB) change) =>
        tester.runAsync(() => change(FilesDB.instance));
    Future<void> upload(EnteFile file) async {
      await database((db) => db.insertMultiple([file]));
      await fire(tester, FileUploadedEvent(file, thumbnail: thumbnail));
    }

    Future<void> expectPhoto(Matcher matcher, {Object? after}) async {
      if (after != null) Bus.instance.fire(after);
      for (var i = 0; i < 100 && (i < 10 || !matcher.matches(image, {})); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(image, matcher);
    }

    Future<void> setVisibility(int visibility) => database((db) async {
      final row = (await db.getUploadedFile(1, 1))!
        ..mMdEncodedJson = jsonEncode({"visibility": visibility})
        ..mMdVersion = 1;
      await db.update(row);
    });

    final changed = CollectionUpdatedEvent(3, [], "sync");
    await database((db) => db.clearTable());
    await show(tester, const SyncStatusWidget());

    await fire(tester, preparing(8));
    await upload(photo);
    await expectPhoto(findsNothing);
    await expectPhoto(findsOneWidget, after: uploading(1, 8));

    await database((db) => db.insertMultiple([file(1, 3)]));
    await expectPhoto(findsOneWidget, after: changed);
    await setVisibility(archiveVisibility);
    await expectPhoto(
      findsNothing,
      after: LocalPhotosUpdatedEvent(
        [file(1, 1)],
        type: EventType.archived,
        source: "vizChange",
      ),
    );
    await setVisibility(visibleVisibility);
    await expectPhoto(findsOneWidget, after: changed);
    await database((db) => db.deleteFilesFromCollection(3, [1]));
    await expectPhoto(findsOneWidget, after: changed);

    await database((db) => db.insertMultiple([file(1, 2)]));
    await expectPhoto(findsNothing, after: changed);
    await database((db) => db.deleteFilesFromCollection(2, [1]));
    await expectPhoto(findsOneWidget, after: changed);
    await database((db) => db.insertMultiple([file(1, 2)]));
    await expectPhoto(
      findsNothing,
      after: CollectionUpdatedEvent(2, [file(1, 2)], "fileUpload"),
    );
    await database((db) => db.deleteFilesFromCollection(2, [1]));
    await expectPhoto(findsOneWidget, after: changed);

    collections[1]!
      ..mMdVersion = 1
      ..magicMetadata.visibility = hiddenVisibility;
    await expectPhoto(findsNothing, after: changed);
    collections[1]!.magicMetadata.visibility = visibleVisibility;
    await expectPhoto(findsOneWidget, after: changed);

    for (final (visibility, photoShown) in [
      (archiveVisibility, findsNothing),
      (visibleVisibility, findsOneWidget),
    ]) {
      await setVisibility(visibility);
      await expectPhoto(photoShown, after: changed);
    }

    await upload(file(5, 4));
    await expectPhoto(findsOneWidget);

    await database(
      (db) => db.insertMultiple([archivedAlbumPhoto, file(3, 1), file(4, 1)]),
    );
    await expectPhoto(
      findsNothing,
      after: FileUploadedEvent(archivedAlbumPhoto, thumbnail: thumbnail),
    );
    final newerThumbnail = Uint8List.fromList(thumbnail);
    await expectPhoto(
      findsOneWidget,
      after: FileUploadedEvent(file(4, 1), thumbnail: newerThumbnail),
    );
    await expectPhoto(findsOneWidget, after: FileUploadedEvent(file(3, 1)));
    expect(
      tester.widget<BackupStatusIndicator>(indicator).thumbnail,
      same(newerThumbnail),
    );

    await expectPhoto(findsOneWidget, after: paused);
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    await database((db) => db.deleteCollection(1));
    await expectPhoto(findsNothing, after: changed);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

    await fire(tester, uploading(2, 8));
    await upload(photo);
    await expectPhoto(findsOneWidget);
    await expectPhoto(findsNothing, after: syncing);
    await expectPhoto(findsOneWidget, after: uploading(3, 8));

    final standby = SyncService.instance.largeBackupSessionTracker;
    standby.setStandbyScreenActive(true);
    addTearDown(() => standby.setStandbyScreenActive(false));
    await expectPhoto(
      findsNothing,
      after: FileUploadedEvent(photo, thumbnail: thumbnail),
    );
    standby.setStandbyScreenActive(false);
    await expectPhoto(
      findsOneWidget,
      after: ForceReloadHomeGalleryEvent("largeBackupStandbyEnded"),
    );
    Bus.instance.fire(FileUploadedEvent(photo, thumbnail: thumbnail));
    await tester.pump();
    standby.setStandbyScreenActive(true);
    await expectPhoto(findsNothing);
    standby.setStandbyScreenActive(false);
    await expectPhoto(
      findsOneWidget,
      after: ForceReloadHomeGalleryEvent("largeBackupStandbyEnded"),
    );

    await expectPhoto(findsNothing, after: syncing);
    await expectPhoto(findsOneWidget, after: completed());
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await database((db) => db.clearTable());
    await expectPhoto(findsNothing, after: changed);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets("a whole-library milestone plays once, for its own hold", (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final milestone = find.text("5,000");
    int? shownMilestone() =>
        tester.widget<BackupStatusIndicator>(indicator).milestone;
    EnteFile upload(int id) => EnteFile()..uploadedFileID = 100 + id;
    Future<void> uploadNew(int id) =>
        fire(tester, FileUploadedEvent(upload(id)));
    Future<void> startBackup(int libraryCount) async {
      await tester.runAsync(() async {
        final have = await FilesDB.instance.countOwnedUploadedFiles(1);
        await FilesDB.instance.insertMultiple([
          for (var id = have; id < libraryCount; id++)
            EnteFile()
              ..uploadedFileID = 10000 + id
              ..ownerID = 1
              ..collectionID = 9
              ..title = "$id.jpg"
              ..fileType = FileType.image
              ..creationTime = id
              ..modificationTime = id,
        ]);
      });
      await fire(tester, syncing);
      await fire(tester, preparing(40));
      await tester.runAsync(() async {
        await FilesDB.instance.countOwnedUploadedFiles(1);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    }

    await show(tester, const StatusBarWidget());
    await startBackup(4998);
    expect(localSettings.backupMilestone, 1000);
    await uploadNew(1);
    await fire(tester, FileUploadedEvent(upload(1), isReupload: true));
    expect(milestone, findsNothing);
    await uploadNew(2);
    expect(milestone, findsOneWidget);
    expect(find.text("memories preserved"), findsOneWidget);
    expect(
      tester.getSemantics(indicator),
      isSemantics(label: "5,000 memories preserved", isButton: true),
    );
    expect(localSettings.backupMilestone, 5000);

    await fire(tester, uploading(3, 40));
    await fire(tester, completed());
    await tester.pump(const Duration(milliseconds: 2500));
    expect(shownMilestone(), 5000);
    await tester.pump(const Duration(milliseconds: 200));
    expect(shownMilestone(), isNull);
    expect(find.text("All memories preserved"), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1800));
    expect(indicator, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(indicator, findsNothing);

    await startBackup(5001);
    await uploadNew(3);
    expect(milestone, findsNothing);
    await fire(tester, completed());

    await startBackup(9999);
    await fire(tester, paused);
    await uploadNew(4);
    expect(shownMilestone(), isNull);
    await startBackup(9999);
    await uploadNew(5);
    expect(shownMilestone(), 10000);
    expect(find.text("10,000"), findsOneWidget);
    await fire(tester, paused);
    expect(shownMilestone(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets("a milestone fits every header width, text size and language", (
    tester,
  ) async {
    await show(
      tester,
      const BackupStatusIndicator(caption: "", milestone: 1000),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    for (final (language, textScale, width, reducedMotion) in [
      for (final language in ["en", "de", "ar", "ja"])
        for (final textScale in [1.0, 1.5, 2.0])
          for (final width in [240.0, 375.0])
            (language, textScale, width, false),
      ("en", 2.0, 240.0, true),
    ]) {
      Widget line(int? milestone) => Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reducedMotion),
          child: BackupStatusIndicator(
            caption: "1,234,567/7,654,321 memories preserved",
            progress: 0.16,
            milestone: milestone,
            widestCaption: "7,654,321/7,654,321 memories preserved",
          ),
        ),
      );
      Future<void> showLine(int? milestone) => show(
        tester,
        line(milestone),
        textScale: textScale,
        width: width,
        locale: Locale(language),
      );
      await showLine(null);
      await showLine(1000000);
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      }
      expect(find.textContaining("1,000,000"), findsOneWidget);
      await showLine(null);
      await tester.pump(const Duration(seconds: 5));
      expect(find.textContaining("1,000,000"), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  test("the album copies of an upload are found through an index", () async {
    final db = await FilesDB.instance.sqliteAsyncDB;
    final plan = await db.getAll(
      "EXPLAIN QUERY PLAN ${FilesDB.uploadedFileInCollectionsQuery([1, 2, 3])}",
      [1],
    );
    expect(
      plan.single["detail"],
      allOf(startsWith("SEARCH"), contains("cid_uid")),
    );
  });

  testWidgets("a narrow app bar fits long captions and returns to the logo", (
    tester,
  ) async {
    final logo = find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          widget.bytesLoader ==
              const SvgAssetLoader("assets/ente-branding.svg"),
    );
    await show(tester, const StatusBarWidget(), textScale: 2, width: 240);
    expect(logo, findsOneWidget);
    await fire(tester, syncing);
    for (final event in [
      preparing(1234567),
      uploading(1234567, 7654321),
      SyncStatusUpdate(
        SyncStatus.paused,
        reason: "Waiting for a much longer network condition to pass...",
      ),
      completed(),
    ]) {
      await fire(tester, event);
      expect(indicator, findsOneWidget);
      expect(logo, findsNothing);
      expect(tester.takeException(), isNull);
    }
    expect(
      tester.getSemantics(indicator),
      isSemantics(
        label: "All memories preserved",
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1400));
    expect(indicator, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 500));
    expect(logo, findsOneWidget);
    expect(indicator, findsNothing);

    await fire(
      tester,
      SyncStatusUpdate(SyncStatus.error, error: NoActiveSubscriptionError()),
    );
    expect(find.byType(HeaderErrorWidget), findsOneWidget);
    expect(logo, findsOneWidget);
  });
}

class _PathProvider extends PathProviderPlatform {
  _PathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

class _LocalTimeRustApi extends Fake implements EntePhotosRustApi {
  @override
  int crateApiMetadataApiPhotoLocalTime({
    required int creationTime,
    String? localDateTime,
    required int utcOffsetSeconds,
  }) => creationTime + utcOffsetSeconds * Duration.microsecondsPerSecond;
}
