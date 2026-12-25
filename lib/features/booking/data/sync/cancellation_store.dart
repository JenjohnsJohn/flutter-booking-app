import 'dart:io';

import 'package:write_outbox/file_outbox_store.dart';
import 'package:write_outbox/write_outbox.dart';

/// Opens the store for cancellations that still have to be sent: a file
/// below the directory that [supportDirectory] returns, so they survive a
/// restart of the app.
///
/// The directory is asked for through a function, so this file does not
/// depend on a plugin; `main` passes `getApplicationSupportDirectory`. That
/// directory is private to the app and not shown to the user, and the
/// system does not clear it the way it may clear a cache directory.
///
/// The app has to start whatever state the device is in, so this never
/// throws:
///
/// - A file with lines that cannot be read keeps the cancellations that
///   can be read and goes on with those. The file as it was is copied
///   aside first (same name plus `.damaged`) for a look at what went
///   wrong, and [onDamaged] is told what was kept and what was not. The
///   cancellations in the lost lines are gone: their bookings are listed
///   again and can be cancelled once more, which is better than a list of
///   bookings that never loads.
/// - Without a usable directory, or with a file that cannot be read or
///   written at all, the cancellations are kept in memory for this run.
Future<OutboxStore> openCancellationStore(
  Future<Directory> Function() supportDirectory, {
  void Function(OutboxFileRecovery recovery)? onDamaged,
}) async {
  try {
    final directory = await supportDirectory();
    final store = FileOutboxStore(
      File('${directory.path}/outbox/cancellations.jsonl'),
    );
    // Leaves a file that can be read alone, so it is asked at every start
    // and a damaged file shows here, not in the middle of a cancellation.
    final recovery = await store.recover();
    if (recovery.wasDamaged) onDamaged?.call(recovery);
    return store;
  } on Exception {
    // No directory (a platform without one, a plugin that is not there) or
    // a file system that refuses.
    return InMemoryOutboxStore();
  }
}
