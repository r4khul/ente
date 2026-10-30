import 'package:ente_auth/ui/settings/data/import/google_auth_import.dart';
import 'package:ente_auth/ui/settings/data/import/google_auth_migration_tracker.dart';
import 'package:ente_auth/utils/gallery_import_util.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('completes a single-batch Google Authenticator migration', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 1, batchIndex: 0)),
      isNotNull,
    );
  });

  test('completes an export without batch metadata', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      tracker.add(_testMigration(batchId: 0, batchSize: 0, batchIndex: 0)),
      isNotNull,
    );
  });

  test('waits for every Google Authenticator migration batch', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 3, batchIndex: 2)),
      isNull,
    );
    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 3, batchIndex: 0)),
      isNull,
    );
    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 3, batchIndex: 1)),
      isNotNull,
    );
  });

  test('accepts multi-batch exports with a zero batch id', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      tracker.add(_testMigration(batchId: 0, batchSize: 2, batchIndex: 0)),
      isNull,
    );
    expect(
      tracker.add(_testMigration(batchId: 0, batchSize: 2, batchIndex: 1)),
      isNotNull,
    );
  });

  test('does not count duplicate or unrelated migration batches', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 2, batchIndex: 0)),
      isNull,
    );
    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 2, batchIndex: 0)),
      isNull,
    );
    expect(
      () =>
          tracker.add(_testMigration(batchId: 7, batchSize: 2, batchIndex: 1)),
      throwsFormatException,
    );
    expect(
      tracker.add(_testMigration(batchId: 42, batchSize: 2, batchIndex: 1)),
      isNotNull,
    );
  });

  test('rejects invalid migration batch metadata', () {
    final tracker = GoogleAuthMigrationTracker();

    expect(
      () =>
          tracker.add(_testMigration(batchId: 42, batchSize: 2, batchIndex: 2)),
      throwsFormatException,
    );
  });

  test('classifies standard OTP QR payloads from images', () {
    const qrCode =
        'otpauth://totp/GitHub:testdata@ente.io?secret=JBSWY3DPEHPK3PXP&issuer=GitHub';

    final result = parseQrImportPayload(qrCode);

    expect(result.googleAuthCodes, isNull);
    expect(result.code?.issuer, 'GitHub');
    expect(result.code?.account, 'testdata@ente.io');
  });
}

GoogleAuthMigration _testMigration({
  required int batchId,
  required int batchSize,
  required int batchIndex,
}) {
  return GoogleAuthMigration(
    codes: const [],
    batchId: batchId,
    batchSize: batchSize,
    batchIndex: batchIndex,
  );
}
