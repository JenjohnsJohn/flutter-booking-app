import 'dart:convert';
import 'dart:io';

/// The times of one service as the backend last sent them, and when that
/// was.
typedef CachedSlots = ({DateTime savedAt, List<Map<String, Object?>> slots});

/// A copy of the schedule on the device, one per service, for the time
/// without a connection.
///
/// It holds the backend's answers in wire format, so there is one place that
/// turns a payload into time slots (the repository) whether it comes from
/// the backend or from here. The copy of a service is always replaced as a
/// whole.
///
/// The copy is a convenience. Neither method throws: a copy that cannot be
/// written or read is a copy that is not there.
abstract interface class SlotsCache {
  /// The copy for the service with [serviceId], or null when there is none
  /// that can be used.
  Future<CachedSlots?> read(String serviceId);

  /// Replaces the copy for the service with [serviceId].
  Future<void> write(String serviceId, CachedSlots copy);
}

/// Keeps the copies for as long as the app runs. For tests, and for a
/// device without a usable directory.
class InMemorySlotsCache implements SlotsCache {
  final Map<String, CachedSlots> _copies = {};

  @override
  Future<CachedSlots?> read(String serviceId) async => _copies[serviceId];

  @override
  Future<void> write(String serviceId, CachedSlots copy) async =>
      _copies[serviceId] = copy;
}

/// Keeps the copies in [file] as one JSON document, by service id.
///
/// A business has a handful of services and a week of times for each, so
/// one small file holds them all and needs no database. The file is written
/// under another name and then renamed, so a crash in between leaves the
/// old file or the new one.
///
/// Use one object per file: a write reads the file, changes one service and
/// writes it back, and writes through one object wait for each other.
class FileSlotsCache implements SlotsCache {
  FileSlotsCache(this.file);

  final File file;

  static const String _savedAt = 'saved_at';
  static const String _slots = 'slots';

  /// The write that is running, so the next one starts from its result.
  Future<void> _lastWrite = Future.value();

  @override
  Future<CachedSlots?> read(String serviceId) async {
    try {
      if ((await _readAll())[serviceId] case {
        _savedAt: final String savedAt,
        _slots: final List<Object?> slots,
      }) {
        return (
          savedAt: DateTime.parse(savedAt),
          slots: [
            for (final slot in slots) (slot as Map).cast<String, Object?>(),
          ],
        );
      }
      return null;
    } on Object {
      // Not a copy of ours. Also catches the cast above: a damaged copy is
      // as good as none, and the next write replaces it.
      return null;
    }
  }

  @override
  Future<void> write(String serviceId, CachedSlots copy) =>
      _lastWrite = _lastWrite.then((_) => _write(serviceId, copy));

  Future<void> _write(String serviceId, CachedSlots copy) async {
    try {
      final all = await _readAll();
      all[serviceId] = {
        _savedAt: copy.savedAt.toUtc().toIso8601String(),
        _slots: copy.slots,
      };
      await file.parent.create(recursive: true);
      final next = File('${file.path}.next');
      await next.writeAsString(jsonEncode(all), flush: true);
      await next.rename(file.path);
    } on Exception {
      // Full or read-only storage. The app works without the copy.
    }
  }

  /// Every copy in the file, by service id. Empty when there is no file or
  /// it is not one of ours; the copies of other services in a readable file
  /// are kept as they are.
  Future<Map<String, Object?>> _readAll() async {
    try {
      if (jsonDecode(await file.readAsString())
          case final Map<String, Object?> all) {
        return all;
      }
    } on Exception {
      // No file yet, or a damaged one.
    }
    return {};
  }
}

/// Opens the copy of the schedule: a file below the directory that
/// [cacheDirectory] returns.
///
/// The directory is asked for through a function, so this file does not
/// depend on a plugin; `main` passes `getApplicationCacheDirectory`. The
/// backend can send the schedule again, so it belongs where the system may
/// clear it when storage runs short.
///
/// Never throws: without a usable directory the copies live in memory for
/// this run.
Future<SlotsCache> openSlotsCache(
  Future<Directory> Function() cacheDirectory,
) async {
  try {
    final directory = await cacheDirectory();
    return FileSlotsCache(File('${directory.path}/slots.json'));
  } on Exception {
    return InMemorySlotsCache();
  }
}
