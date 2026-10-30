import 'package:ente_auth/models/code.dart';
import 'package:ente_auth/src/rust/third_party/ente_frb_lib/auth.dart' as auth;
import 'package:logging/logging.dart';

const kGoogleAuthExportPrefix = 'otpauth-migration://offline?data=';

bool isGoogleAuthExportQr(String qrCodeData) {
  return qrCodeData.startsWith(kGoogleAuthExportPrefix);
}

class GoogleAuthMigration {
  final List<Code> codes;
  final int batchId;
  final int batchSize;
  final int batchIndex;

  const GoogleAuthMigration({
    required this.codes,
    required this.batchId,
    required this.batchSize,
    required this.batchIndex,
  });

  bool get hasValidBatchMetadata =>
      batchSize > 0 && batchIndex >= 0 && batchIndex < batchSize;
}

GoogleAuthMigration parseGoogleAuthMigration(String qrCodeData) {
  try {
    final migration = auth.parseGoogleAuthMigration(uri: qrCodeData);
    return GoogleAuthMigration(
      codes: migration.otpauthUris.map(Code.fromOTPAuthUrl).toList(),
      batchId: migration.batchId,
      batchSize: migration.batchSize,
      batchIndex: migration.batchIndex,
    );
  } catch (e, s) {
    Logger(
      "GoogleAuthImport",
    ).severe("Error while parsing Google Auth QR code", e, s);
    throw Exception('Failed to parse Google Auth QR code \n ${e.toString()}');
  }
}
