import 'dart:convert';
import 'dart:io';

/// The bookings as the backend last sent them, and when that was.
typedef CachedBookings = ({
  DateTime savedAt,
  List<Map<String, Object?>> bookings,
});

/// A copy of the customer's bookings on the device, for the time without a
/// connection.
///
/// It holds the backend's answer in wire format and is always replaced as a
/// whole, so there is one place that turns a payload into bookings (the
/// repository) whether it comes from the backend or from here.
///
/// The copy is a convenience. Neither method throws: a copy that cannot be
/// written or read is a copy that is not there.
abstract interface class BookingsCache {
  /// The copy, or null when there is none that can be used.
  Future<CachedBookings?> read();

  /// Replaces the copy.
  Future<void> write(CachedBookings copy);
}

/// Keeps the copy for as long as the app runs. For tests, and for a device
/// without a usable directory.
class InMemoryBookingsCache implements BookingsCache {
  CachedBookings? _copy;

  @override
  Future<CachedBookings?> read() async => _copy;

  @override
  Future<void> write(CachedBookings copy) async => _copy = copy;
}

/// Keeps the copy in [file] as one JSON document.
///
/// A handful of bookings that are only ever read and replaced together need
/// no database. The file is written under another name and then renamed, so
/// a crash in between leaves the old copy or the new one.
class FileBookingsCache implements BookingsCache {
  const FileBookingsCache(this.file);

  final File file;

  static const String _savedAt = 'saved_at';
  static const String _bookings = 'bookings';

  @override
  Future<CachedBookings?> read() async {
    try {
      if (jsonDecode(await file.readAsString()) case {
        _savedAt: final String savedAt,
        _bookings: final List<Object?> bookings,
      }) {
        return (
          savedAt: DateTime.parse(savedAt),
          bookings: [
            for (final booking in bookings)
              (booking as Map).cast<String, Object?>(),
          ],
        );
      }
      return null;
    } on Object {
      // No file yet, or not one of ours. Also catches the cast above: a
      // damaged copy is as good as none, and the next write replaces it.
      return null;
    }
  }

  @override
  Future<void> write(CachedBookings copy) async {
    try {
      await file.parent.create(recursive: true);
      final next = File('${file.path}.next');
      await next.writeAsString(
        jsonEncode({
          _savedAt: copy.savedAt.toUtc().toIso8601String(),
          _bookings: copy.bookings,
        }),
        flush: true,
      );
      await next.rename(file.path);
    } on Exception {
      // Full or read-only storage. The app works without the copy.
    }
  }
}

/// Opens the copy of the bookings: a file below the directory that
/// [cacheDirectory] returns.
///
/// The directory is asked for through a function, so this file does not
/// depend on a plugin; `main` passes `getApplicationCacheDirectory`. Unlike
/// the outbox this is data the backend can send again, so it belongs where
/// the system may clear it when storage runs short.
///
/// Never throws: without a usable directory the copy lives in memory for
/// this run.
Future<BookingsCache> openBookingsCache(
  Future<Directory> Function() cacheDirectory,
) async {
  try {
    final directory = await cacheDirectory();
    return FileBookingsCache(File('${directory.path}/bookings.json'));
  } on Exception {
    return InMemoryBookingsCache();
  }
}
