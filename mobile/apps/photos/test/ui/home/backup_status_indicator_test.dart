import "dart:async";
import "dart:convert";
import "dart:io";

import "package:ente_strings/ente_strings.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart"
    show ExternalLibrary;
import "package:flutter_svg/flutter_svg.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/core/configuration.dart";
import "package:photos/core/errors.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/events/backup_preview_event.dart";
import "package:photos/events/collection_updated_event.dart";
import "package:photos/events/files_updated_event.dart";
import "package:photos/events/local_photos_updated_event.dart";
import "package:photos/events/sync_status_update_event.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/metadata/common_keys.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/collections_service.dart";
import "package:photos/services/sync/sync_service.dart";
import "package:photos/src/rust/frb_generated.dart";
import "package:photos/ui/home/backup_status_indicator.dart";
import "package:photos/ui/home/header_error_widget.dart";
import "package:photos/ui/home/status_bar_widget.dart";
import "package:shared_preferences/shared_preferences.dart";

import "../account/accounts_test_support.dart";
import "../sharing/library_sharing_test_helpers.dart";

void main() {
  setUpAll(() async {
    await initializeAccountsTest(FakeAccountsClient());
    await Configuration.instance.setUserID(1);
    await flagService.tryRefreshFlags();
  });

  testWidgets("the app bar projects each sync status", (tester) async {
    final bar = _Bar(tester);
    await bar.show();
    bar.expectLogo();

    SyncStatusUpdate preparing([int? total]) =>
        SyncStatusUpdate(SyncStatus.preparingForUpload, total: total);
    final paused = SyncStatusUpdate(
      SyncStatus.paused,
      reason: "Waiting for WiFi...",
    );
    final stopped = SyncStatusUpdate(
      SyncStatus.completedBackup,
      wasStopped: true,
    );
    final done = SyncStatusUpdate(SyncStatus.completedBackup, completed: 3);
    final imported = SyncStatusUpdate(SyncStatus.completedFirstGalleryImport);
    final failed = SyncStatusUpdate(
      SyncStatus.error,
      error: NoActiveSubscriptionError(),
    );
    final rows = [
      (
        SyncStatusUpdate(SyncStatus.startedFirstGalleryImport),
        "Loading gallery...",
        null,
      ),
      (imported, "Loading gallery...", null),
      (SyncStatusUpdate(SyncStatus.applyingRemoteDiff), "Syncing...", null),
      (preparing(), "Encrypting backup...", null),
      (preparing(0), "Encrypting backup...", null),
      (preparing(1), "Preserving 1 memory...", null),
      (preparing(1234), "Preserving 1,234 memories...", null),
      (
        SyncStatusUpdate(SyncStatus.inProgress, completed: 1, total: 4),
        "1/4 memories preserved",
        0.25,
      ),
      (paused, paused.reason, null),
      (stopped, "Sync stopped", null),
      (done, "All memories preserved", null),
      (preparing(1), "Preserving 1 memory...", null),
      (SyncStatusUpdate(SyncStatus.completedBackup, completed: 0), null, null),
      (preparing(1), "Preserving 1 memory...", null),
      (SyncStatusUpdate(SyncStatus.completedBackup), null, null),
      (failed, null, null),
    ];
    for (final (event, caption, progress) in rows) {
      await bar.fire(event);
      if (caption == null) {
        bar.expectLogo();
      } else {
        expect(find.text(caption), findsOneWidget);
        expect(bar.progress, progress);
      }
      if (event == paused || event == stopped) {
        expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      }
      if (event == done) {
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      }
      if (event == imported || event == stopped || event == done) {
        await tester.pump(const Duration(milliseconds: 1999));
        expect(bar.indicator, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();
        bar.expectLogo();
      }
    }
    expect(find.byType(HeaderErrorWidget), findsOneWidget);
    expect(find.text("Your subscription has expired"), findsOneWidget);
    await bar.fire(preparing());
    expect(find.byType(HeaderErrorWidget), findsNothing);

    await bar.status(SyncStatus.inProgress, count: (999, 1000));
    expect(
      tester.getSemantics(bar.indicator),
      isSemantics(label: "999/1,000 memories preserved", value: "99%"),
    );

    await bar.fire(done);
    await bar.fire(preparing(1));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text("Preserving 1 memory..."), findsOneWidget);
  });

  testWidgets("progress follows continuation passes within one sync", (
    tester,
  ) async {
    final bar = _Bar(tester);
    await bar.show();
    await bar.status(SyncStatus.inProgress, count: (3, 4), progress: (3, 8));
    expect(bar.progress, 3 / 8);
    expect(find.text("3/8 memories preserved"), findsOneWidget);
    await bar.status(
      SyncStatus.preparingForUpload,
      count: (null, 4),
      progress: (4, 8),
    );
    expect(bar.progress, 4 / 8);
    expect(find.text("Preserving 4 memories..."), findsOneWidget);
    await bar.status(SyncStatus.inProgress, count: (1, 4), progress: (5, 8));
    expect(bar.progress, 5 / 8);
    expect(find.text("5/8 memories preserved"), findsOneWidget);
  });

  final library = Platform.environment["ENTE_PHOTOS_FRB_LIBRARY"] ?? "";
  testWidgets("backup progress and preview follow the whole batch", (
    tester,
  ) async {
    await tester.runAsync(() async {
      EntePhotosRust.dispose();
      await EntePhotosRust.init(externalLibrary: ExternalLibrary.open(library));
    });
    final bar = _Bar(tester);
    await bar.show();
    final collections = CollectionsService.instance.collectionIDToCollections;
    collections[1] = librarySharingTestAlbum(1);
    addTearDown(collections.clear);
    final bytes = base64Decode(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==",
    );
    EnteFile file(int id, [int owner = 1]) => EnteFile()
      ..localID = "photo"
      ..uploadedFileID = 42
      ..collectionID = id
      ..ownerID = owner;
    final photo = file(1), other = file(2);
    BackupPreviewEvent preview(EnteFile file) =>
        BackupPreviewEvent(file, thumbnail: bytes);
    final image = find.byType(Image);

    await bar.status(SyncStatus.preparingForUpload, count: (null, 1));
    await bar.fire(preview(photo));
    expect(image, findsOneWidget);
    expect(bar.progress, isNull);
    await bar.status(SyncStatus.completedBackup, count: (1, 1));
    expect(image, findsNothing);

    await bar.status(SyncStatus.inProgress, count: (1, 8));
    for (final candidate in [other, file(1, 2)]) {
      await bar.fire(preview(candidate));
      expect(image, findsNothing);
    }
    await bar.status(SyncStatus.preparingForUpload, count: (null, 8));
    await bar.fire(preview(photo));
    await bar.status(SyncStatus.inProgress, count: (3, 4), progress: (3, 8));
    expect(bar.progress, 3 / 8);
    await bar.status(
      SyncStatus.preparingForUpload,
      count: (null, 4),
      progress: (4, 8),
    );
    expect(
      tester.getSemantics(bar.indicator),
      isSemantics(label: "Preserving 4 memories...", value: "50%"),
    );
    await bar.status(SyncStatus.inProgress, count: (1, 4), progress: (5, 8));
    expect(bar.progress, 5 / 8);
    expect(image, findsOneWidget);

    const removal = EventType.deletedFromRemote;
    final album = collections[2] = librarySharingTestAlbum(2);
    final link = CollectionUpdatedEvent(2, [other], "addTo");
    for (final update in [
      FilesUpdatedEvent([photo], type: EventType.deletedFromDevice),
      BackupPreviewClearedEvent([file(1)..uploadedFileID = 43]),
      link,
      CollectionUpdatedEvent(2, [photo], "removeFrom", type: removal),
      LocalPhotosUpdatedEvent([photo], source: "removeFrom", type: removal),
    ]) {
      await bar.fire(update);
      expect(image, findsOneWidget);
    }
    for (final update in [
      CollectionUpdatedEvent(1, [other], "moveFrom", type: removal),
      CollectionUpdatedEvent(2, [other], "deleteFromRemoteOnly", type: removal),
      FilesUpdatedEvent([photo], type: EventType.hide),
      FilesUpdatedEvent([photo], type: EventType.archived),
      FilesUpdatedEvent([photo], type: EventType.deletedFromEverywhere),
      FilesUpdatedEvent([
        EnteFile()..localID = photo.localID,
      ], type: EventType.deletedFromEverywhere),
      BackupPreviewClearedEvent([file(1)]),
    ]) {
      await bar.fire(preview(photo));
      expect(image, findsOneWidget);
      await bar.fire(update);
      expect(image, findsNothing);
    }

    await bar.fire(preview(photo));
    expect(image, findsOneWidget);
    await bar.status(SyncStatus.preparingForUpload, count: (null, 8));
    await bar.status(SyncStatus.inProgress, count: (1, 8));
    expect(image, findsNothing);

    await bar.fire(preview(photo));
    await bar.fire(link);
    expect(image, findsOneWidget);
    album.mMdVersion = 1;
    album.magicMetadata.visibility = hiddenVisibility;
    await bar.fire(
      CollectionUpdatedEvent(
        2,
        [],
        "collection_visibility_changed",
        type: EventType.hide,
      ),
    );
    expect(image, findsNothing);
    await bar.fire(preview(photo));
    await bar.fire(link);
    expect(image, findsNothing);
    album.magicMetadata.visibility = visibleVisibility;

    await bar.fire(preview(photo));
    expect(image, findsOneWidget);
    await bar.fire(BackupPreviewClearedEvent());
    expect(image, findsNothing);
    bar.expectLogo();

    await bar.show(disableAnimations: false);
    await bar.status(SyncStatus.inProgress, count: (1, 8));
    await bar.fire(preview(photo));
    expect(image, findsOneWidget);
    await bar.status(SyncStatus.completedBackup);
    expect(bar.logo, findsOneWidget);
    expect(image, findsNothing);
    await tester.pump(const Duration(milliseconds: 250));
  }, skip: library.isEmpty);

  testWidgets("mounting restores the latest non-completion status", (
    tester,
  ) async {
    const channel = MethodChannel(
      "dev.fluttercommunity.plus/connectivity_status",
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await SyncService.instance.init(await SharedPreferences.getInstance());

    final bar = _Bar(tester);
    final sync = Completer<void>();
    await bar.fire(
      SyncStatusUpdate(
        SyncStatus.inProgress,
        backupProgress: (completed: 2, total: 5),
        run: sync,
      ),
    );
    await bar.show();
    expect(find.text("2/5 memories preserved"), findsOneWidget);
    expect(bar.progress, 2 / 5);

    await bar.fire(BackupPreviewClearedEvent());
    expect(bar.progress, 2 / 5);
    sync.complete();
    await bar.fire(BackupPreviewClearedEvent());
    bar.expectLogo();
    await tester.pumpWidget(const SizedBox.shrink());
    await bar.show();
    bar.expectLogo();

    await tester.pumpWidget(const SizedBox.shrink());
    await bar.status(SyncStatus.completedBackup, count: (5, 5));
    await bar.show();
    bar.expectLogo();
  });
}

class _Bar {
  _Bar(this.tester);
  final WidgetTester tester;
  final indicator = find.byType(BackupStatusIndicator);
  final logo = find.byWidgetPredicate(
    (widget) =>
        widget is SvgPicture &&
        widget.bytesLoader == const SvgAssetLoader("assets/ente-branding.svg"),
  );
  double? get progress =>
      tester.widget<BackupStatusIndicator>(indicator).progress;

  Future<void> show({bool disableAnimations = true}) => tester.pumpWidget(
    MaterialApp(
      theme: darkThemeData,
      localizationsDelegates: StringsLocalizations.localizationsDelegates,
      supportedLocales: StringsLocalizations.supportedLocales,
      locale: const Locale("en"),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: const Scaffold(
        body: SizedBox(width: 320, child: StatusBarWidget()),
      ),
    ),
  );

  void expectLogo() {
    expect(logo, findsOneWidget);
    expect(indicator, findsNothing);
  }

  Future<void> status(
    SyncStatus status, {
    (int?, int?)? count,
    (int, int)? progress,
  }) => fire(
    SyncStatusUpdate(
      status,
      completed: count?.$1,
      total: count?.$2,
      backupProgress: progress == null
          ? null
          : (completed: progress.$1, total: progress.$2),
    ),
  );

  Future<void> fire(Object event) async {
    Bus.instance.fire(event);
    await tester.pump();
    await tester.pump();
  }
}
