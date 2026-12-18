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
/// - A file that cannot be read as an outbox is moved aside (same name plus
///   `.damaged`) and a new one is started. The cancellations in it are lost:
///   their bookings are listed again and can be cancelled once more, which
///   is better than a list of bookings that never loads. The old file is
///   kept for a look at what went wrong.
/// - Without a usable directory the cancellations are kept in memory for
///   this run, as before.
Future<OutboxStore> openCancellationStore(
  Future<Directory> Function() supportDirectory,
) async {
  try {
    final directory = await supportDirectory();
    final file = File('${directory.path}/outbox/cancellations.jsonl');
    try {
      return await _opened(file);
    } on FormatException {
      await file.rename('${file.path}.damaged');
      return await _opened(file);
    }
  } on Exception {
    // No directory (a platform without one, a plugin that is not there) or
    // a file system that refuses.
    return InMemoryOutboxStore();
  }
}

/// A store on [file] that has read it once, so a damaged file shows here
/// and not in the middle of a cancellation.
Future<OutboxStore> _opened(File file) async {
  final store = FileOutboxStore(file);
  await store.loadAll();
  return store;
}
