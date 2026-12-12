import 'dart:async';
import 'dart:io';

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import 'package:ente_pure_utils/ente_pure_utils.dart';
import "package:ente_strings/ente_strings.dart";
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import "package:intl/intl.dart";
import "package:photos/core/configuration.dart";
import 'package:photos/core/event_bus.dart';
import "package:photos/events/backup_preview_event.dart";
import 'package:photos/events/christmas_banner_event.dart';
import "package:photos/events/collection_updated_event.dart";
import "package:photos/events/files_updated_event.dart";
import 'package:photos/events/notification_event.dart';
import 'package:photos/events/sync_status_update_event.dart';
import 'package:photos/events/tab_changed_event.dart';
import 'package:photos/models/home_tab.dart';
import "package:photos/service_locator.dart";
import "package:photos/services/collections_service.dart";
import "package:photos/services/sync/large_backup_session_tracker.dart";
import 'package:photos/services/sync/sync_service.dart';
import "package:photos/src/rust/api/metadata_api.dart" as rust;
import "package:photos/theme/ente_theme.dart";
import 'package:photos/ui/account/verify_recovery_page.dart';
import 'package:photos/ui/components/home_header_widget.dart';
import "package:photos/ui/home/backup_status_indicator.dart";
import 'package:photos/ui/home/christmas/christmas_lights_banner.dart';
import 'package:photos/ui/home/christmas/christmas_utils.dart';
import 'package:photos/ui/home/header_error_widget.dart';
import "package:photos/ui/home/large_backup_screen.dart";
import "package:photos/ui/settings/backup/backup_settings_screen.dart";
import "package:photos/ui/settings/backup/backup_status_screen.dart";
import "package:photos/ui/settings/ml/ml_consent_sheet.dart";

class StatusBarWidget extends StatefulWidget {
  const StatusBarWidget({super.key});

  @override
  State<StatusBarWidget> createState() => _StatusBarWidgetState();
}

class _StatusBarWidgetState extends State<StatusBarWidget> {
  late final StreamSubscription<SyncStatusUpdate> _subscription;
  late final StreamSubscription<NotificationEvent> _notificationSubscription;
  late final StreamSubscription<ChristmasBannerEvent>
  _christmasBannerSubscription;
  late final StreamSubscription<BackupPreviewUpdate> _previewSubscription;
  late final StreamSubscription<FilesUpdatedEvent> _filesSubscription;
  Timer? _dismissStatus;
  SyncStatusUpdate? _event;
  ({BackupPreviewEvent photo, Set<int> albums})? _preview;

  bool get _showErrorBanner => _event?.status == SyncStatus.error;
  bool _showMlBanner =
      !hasGrantedMLConsent &&
      (isLocalGalleryMode || flagService.hasSyncedAccountFlags()) &&
      !localSettings.hasSeenMLEnablingBanner;
  final LargeBackupSessionTracker _largeBackupSession =
      SyncService.instance.largeBackupSessionTracker;

  @override
  void initState() {
    super.initState();
    final last = SyncService.instance.getLastSyncStatusEvent();
    if (last != null &&
        !_isCompletion(last.status) &&
        !_expired(last) &&
        (!isLocalGalleryMode ||
            last.status == SyncStatus.startedFirstGalleryImport)) {
      _event = last;
    }
    _subscription = Bus.instance.on<SyncStatusUpdate>().listen(_onStatus);
    _previewSubscription = Bus.instance.on<BackupPreviewUpdate>().listen((
      event,
    ) {
      if (event is BackupPreviewClearedEvent) {
        if (event.files case final files?) {
          final id = _preview?.photo.file.uploadedFileID;
          if (id != null && files.any((file) => file.uploadedFileID == id)) {
            setState(() => _preview = null);
          }
          return;
        }
        final expired = _expired(_event);
        if (expired || _preview != null) {
          setState(() {
            if (expired) _event = null;
            _preview = null;
          });
        }
        return;
      }
      if (event is! BackupPreviewEvent || !_showsUpload(_event?.status)) return;
      final current = _preview?.photo;
      if (_canShowPreview(event)) {
        setState(
          () => _preview = (photo: event, albums: {event.file.collectionID!}),
        );
      } else if (current != null &&
          current.file.uploadedFileID == event.file.uploadedFileID &&
          current.file.collectionID == event.file.collectionID) {
        setState(() => _preview = null);
      }
    });
    _filesSubscription = Bus.instance.on<FilesUpdatedEvent>().listen(
      _onFilesUpdated,
    );
    _notificationSubscription = Bus.instance.on<NotificationEvent>().listen((
      event,
    ) {
      if (mounted) {
        _showMlBanner =
            !hasGrantedMLConsent && !localSettings.hasSeenMLEnablingBanner;
        setState(() {});
      }
    });
    _christmasBannerSubscription = Bus.instance
        .on<ChristmasBannerEvent>()
        .listen((_) {
          if (mounted) {
            setState(() {});
          }
        });
  }

  void _onFilesUpdated(FilesUpdatedEvent event) {
    final preview = _preview;
    if (preview == null) return;
    final photo = preview.photo;
    final removed = switch (event.type) {
      EventType.hide ||
      EventType.archived ||
      EventType.deletedFromEverywhere => true,
      EventType.deletedFromRemote =>
        event.source == "deleteFromRemoteOnly" ||
            event.source == "mlStaleFileCleanup" ||
            (event is CollectionUpdatedEvent &&
                event.collectionID == photo.file.collectionID),
      _ => false,
    };
    final invalidated = event.updatedFiles.any((file) {
      if (file.uploadedFileID == null) {
        return event.type == EventType.deletedFromEverywhere &&
            file.localID != null &&
            file.localID == photo.file.localID;
      }
      if (file.uploadedFileID != photo.file.uploadedFileID) return false;
      if (event.type == EventType.addedOrUpdated && file.collectionID != null) {
        preview.albums.add(file.collectionID!);
      } else if (event.type == EventType.deletedFromRemote &&
          event is CollectionUpdatedEvent) {
        preview.albums.remove(event.collectionID);
      }
      return !_canShowPreview(
        photo,
        visibility: file.magicMetadata.visibility,
        removed: removed,
      );
    });
    if (invalidated ||
        !preview.albums.every((id) => _canShowPreview(photo, album: id))) {
      setState(() => _preview = null);
    }
  }

  bool _canShowPreview(
    BackupPreviewEvent event, {
    int? album,
    int? visibility,
    bool removed = false,
  }) {
    final file = event.file;
    final collectionID = album ?? file.collectionID;
    if (event.thumbnail == null || collectionID == null) return false;
    final collection = CollectionsService.instance.getCollectionByID(
      collectionID,
    );
    return collection != null &&
        rust.canPreviewBackup(
          currentUserId: Configuration.instance.getUserID(),
          fileOwnerId: file.ownerID,
          fileVisibility: visibility ?? file.magicMetadata.visibility,
          fileRemoved: removed,
          collectionDeleted: collection.isDeleted,
          collectionHidden: collection.isHidden(),
          collectionArchived: collection.isArchived(),
        );
  }

  static bool _isCompletion(SyncStatus status) =>
      status == SyncStatus.completedFirstGalleryImport ||
      status == SyncStatus.completedBackup;

  static bool _expired(SyncStatusUpdate? event) =>
      event != null &&
      (_showsUpload(event.status) ||
          event.status == SyncStatus.applyingRemoteDiff) &&
      !event.isRemoteSyncActive;

  static bool _showsUpload(SyncStatus? status) =>
      status == SyncStatus.preparingForUpload ||
      status == SyncStatus.inProgress;

  void _onStatus(SyncStatusUpdate event) {
    _dismissStatus?.cancel();
    final emptyBackup =
        event.status == SyncStatus.completedBackup &&
        !event.wasStopped &&
        (event.completed ?? 0) <= 0;
    setState(() {
      _event = emptyBackup ? null : event;
      if (!_showsUpload(event.status) ||
          (event.status == SyncStatus.preparingForUpload &&
              event.backupProgress == null)) {
        _preview = null;
      }
    });
    if (_event != null && _isCompletion(event.status)) {
      _dismissStatus = Timer(
        const Duration(seconds: 2),
        () => setState(() => _event = null),
      );
    }
  }

  Widget _buildStatusIndicator(BuildContext context, SyncStatusUpdate event) {
    final status = event.status;
    final strings = context.strings;
    final counts =
        event.backupProgress ??
        (completed: event.completed, total: event.total);
    final stopped = status == SyncStatus.completedBackup && event.wasStopped;
    final done = status == SyncStatus.completedBackup && !stopped;
    final showsProgress =
        status == SyncStatus.inProgress ||
        (status == SyncStatus.preparingForUpload &&
            event.backupProgress != null);
    final progress = showsProgress ? counts.completed! / counts.total! : null;
    late final format = NumberFormat();
    final caption = switch (status) {
      SyncStatus.startedFirstGalleryImport ||
      SyncStatus.completedFirstGalleryImport => strings.loadingGallery,
      SyncStatus.applyingRemoteDiff => strings.syncing,
      SyncStatus.preparingForUpload => switch (event.total ?? 0) {
        <= 0 => strings.encryptingBackup,
        1 => strings.uploadingSingleMemory,
        final total => strings.uploadingMultipleMemories(
          count: format.format(total),
        ),
      },
      SyncStatus.inProgress => strings.syncProgress(
        completed: format.format(counts.completed!),
        total: format.format(counts.total!),
      ),
      SyncStatus.paused => event.reason,
      SyncStatus.completedBackup =>
        stopped ? strings.syncStopped : strings.allMemoriesPreserved,
      SyncStatus.error => event.reason,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final status = _event?.status;
        if (status == null || _showErrorBanner) return;
        routeToPage(
          context,
          status == SyncStatus.paused
              ? const BackupSettingsScreen()
              : const BackupStatusScreen(),
          forceCustomPageRoute: true,
        ).ignore();
      },
      child: BackupStatusIndicator(
        caption: caption,
        progress: progress,
        showPauseIcon: status == SyncStatus.paused || stopped,
        done: done,
      ),
    );
  }

  @override
  void dispose() {
    _dismissStatus?.cancel();
    _previewSubscription.cancel();
    _filesSubscription.cancel();
    _subscription.cancel();
    _notificationSubscription.cancel();
    _christmasBannerSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    return Column(
      children: [
        if (isChristmasPeriod()) const ChristmasLightsBanner(),
        BackupStatusThumbnail(
          bytes: _preview?.photo.thumbnail,
          child: HomeHeaderWidget(
            centerWidget: event != null && !_showErrorBanner
                ? _buildStatusIndicator(context, event)
                : SvgPicture.asset(
                    "assets/ente-branding.svg",
                    height: 15,
                    colorFilter: ColorFilter.mode(
                      Theme.of(context).brightness == Brightness.light
                          ? Colors.black
                          : Colors.white,
                      BlendMode.srcIn,
                    ),
                  ),
          ),
        ),
        _showErrorBanner
            ? Divider(height: 8, color: getEnteColorScheme(context).strokeFaint)
            : const SizedBox.shrink(),
        if (_showErrorBanner) HeaderErrorWidget(error: event?.error),
        if (_shouldShowLargeBackupBanner) _largeBackupBanner(context),
        if (_showMlBanner && !_showErrorBanner) const _MachineLearningBanner(),
        if (_showVerificationBanner()) const _RecoveryKeyBanner(),
      ],
    );
  }

  bool get _shouldShowLargeBackupBanner =>
      Platform.isIOS && !_showErrorBanner && _largeBackupSession.isActive;

  Widget _largeBackupBanner(BuildContext context) {
    return _bannerPadding(
      BannerComponent(
        key: const ValueKey("large-backup-standby-banner"),
        leadingIcon: HugeIcons.strokeRoundedCloudUpload,
        title: context.strings.backupModeKeepAppOpen,
        subtitle: context.strings.backupModeScreenWillDim,
        state: BannerComponentState.success,
        onTap: () async {
          if (!_largeBackupSession.isActive) {
            return;
          }
          await showLargeBackupScreen(context, _largeBackupSession);
        },
      ),
    );
  }

  bool _showVerificationBanner() {
    if (_showErrorBanner ||
        _showErrorBanner ||
        flagService.recoveryKeyVerified) {
      return false;
    }
    final DateTime installTime = localSettings.getInstallDateTime();
    return DateTime.now().difference(installTime).inDays >= 3;
  }
}

class _MachineLearningBanner extends StatelessWidget {
  const _MachineLearningBanner();

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return _bannerPadding(
      BannerComponent(
        leadingIcon: HugeIcons.strokeRoundedAiBrain01,
        title: l10n.machineLearning,
        subtitle: l10n.machineLearningBannerSubtitle,
        state: BannerComponentState.success,
        trailingWidget: const Icon(Icons.arrow_forward),
        onTap: () async {
          if (await showMLConsentSheet(context)) {
            Bus.instance.fire(
              TabChangedEvent(searchTabIndex, TabChangedEventSource.mlConsent),
            );
          }
        },
      ),
    );
  }
}

class _RecoveryKeyBanner extends StatelessWidget {
  const _RecoveryKeyBanner();

  @override
  Widget build(BuildContext context) {
    return _bannerPadding(
      BannerComponent(
        leadingIcon: HugeIcons.strokeRoundedAlertCircle,
        title: context.strings.confirmYourRecoveryKey,
        state: BannerComponentState.warning,
        trailingWidget: const Icon(Icons.arrow_forward),
        onTap: () async {
          await routeToPage(
            context,
            const VerifyRecoveryPage(),
            forceCustomPageRoute: true,
          );
        },
      ),
    );
  }
}

Widget _bannerPadding(Widget child) {
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: child,
  );
}
