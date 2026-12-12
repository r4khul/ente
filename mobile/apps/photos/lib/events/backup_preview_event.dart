import "dart:typed_data";

import "package:photos/events/event.dart";
import "package:photos/models/file/file.dart";

sealed class BackupPreviewUpdate extends Event {}

class BackupPreviewClearedEvent extends BackupPreviewUpdate {
  final List<EnteFile>? files;

  BackupPreviewClearedEvent([this.files]);
}

class BackupPreviewEvent extends BackupPreviewUpdate {
  final EnteFile file;
  final Uint8List? thumbnail;

  BackupPreviewEvent(this.file, {this.thumbnail});
}
