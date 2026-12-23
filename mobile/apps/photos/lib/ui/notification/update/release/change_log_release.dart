import "package:ente_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/service_locator.dart";
import "package:photos/ui/account/email_entry_page.dart";
import "package:photos/ui/growth/referral_screen.dart";
import "package:photos/ui/notification/update/change_log_strings.dart";
import "package:photos/ui/notification/update/kit/change_log_kit.dart";
import "package:photos/ui/notification/update/release/album_screen.dart";
import "package:photos/ui/notification/update/release/backup_demo.dart";
import "package:photos/ui/notification/update/release/memories_demo.dart";
import "package:photos/ui/notification/update/release/photobook_demo.dart";
import "package:photos/ui/notification/update/release/post_quantum_demo.dart";
import "package:photos/ui/notification/update/release/video_demo.dart";
import "package:url_launcher/url_launcher.dart";

ChangeLogRelease changeLogReleaseFor(Locale locale) {
  final text = ChangeLogStrings.of(locale);
  final photobook = endpointConfig.photobookOrigin;
  return ChangeLogRelease(
    summary: text.summary,
    stories: [
      if (photobook != null)
        ChangeLogStory(
          title: text.photobook.$1,
          description: text.photobook.$2,
          tone: ChangeLogTone.violet,
          visual: const ChangeLogPhotobookDemo(),
          photos: ChangeLogPhotobookDemo.photos,
          onTakeALook: (_) =>
              launchUrl(photobook, mode: LaunchMode.externalApplication),
        ),
      ChangeLogStory(
        title: text.memories.$1,
        description: text.memories.$2,
        tone: ChangeLogTone.blue,
        visual: const ChangeLogMemoriesDemo(),
        photos: ChangeLogMemoriesDemo.photos,
        dwell: const Duration(milliseconds: 6600),
      ),
      ChangeLogStory(
        title: text.memoryVideos.$1,
        description: text.memoryVideos.$2,
        tone: ChangeLogTone.pink,
        visual: const ChangeLogVideoDemo(),
        photos: ChangeLogVideoDemo.photos,
      ),
      ChangeLogStory(
        title: text.backup.$1,
        description: text.backup.$2,
        tone: ChangeLogTone.azure,
        visual: const ChangeLogBackupDemo(),
        photos: ChangeLogBackupDemo.photos,
      ),
      ChangeLogStory(
        title: text.postQuantum.$1,
        description: text.postQuantum.$2,
        tone: ChangeLogTone.indigo,
        visual: const ChangeLogPostQuantumDemo(),
        photos: ChangeLogAlbumScreen.photos,
      ),
    ],
    notes: [
      ChangeLogNote(
        title: text.captureDates.$1,
        description: text.captureDates.$2,
        icon: HugeIcons.strokeRoundedCalendar03,
      ),
      ChangeLogNote(
        title: text.details.$1,
        description: text.details.$2,
        icon: HugeIcons.strokeRoundedInformationCircle,
      ),
      ChangeLogNote(
        title: text.placeMap.$1,
        description: text.placeMap.$2,
        icon: HugeIcons.strokeRoundedMapsLocation02,
      ),
      ChangeLogNote(
        title: text.battery.$1,
        description: text.battery.$2,
        icon: HugeIcons.strokeRoundedBatteryFull,
      ),
    ],
    offer: isLocalGalleryMode
        ? ChangeLogOffer(
            label: text.signUp,
            icon: HugeIcons.strokeRoundedUserAdd01,
            onTap: (context) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const EmailEntryPage(referralSource: "Offline"),
              ),
            ),
          )
        : ChangeLogOffer(
            label: text.giftStorage,
            badge: "10 GB",
            icon: HugeIcons.strokeRoundedGift,
            onTap: (context) =>
                openReferralScreen(context, showLoadingDialog: true),
          ),
  );
}
