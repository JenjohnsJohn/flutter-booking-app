import 'dart:convert';
import 'dart:io';

/// The services as the backend last sent them, and when that was.
typedef CachedCatalogue = ({
  DateTime savedAt,
  List<Map<String, Object?>> services,
});

/// A copy of the catalogue on the device, for the time without a
/// connection.
///
/// It holds the backend's answer in wire format and is always replaced as a
/// whole, so there is one place that turns a payload into services (the
/// repository) whether it comes from the backend or from here.
///
/// The copy is a convenience. Neither method throws: a copy that cannot be
/// written or read is a copy that is not there.
abstract interface class CatalogueCache {
  /// The copy, or null when there is none that can be used.
  Future<CachedCatalogue?> read();

  /// Replaces the copy.
  Future<void> write(CachedCatalogue copy);
}

/// Keeps the copy for as long as the app runs. For tests, and for a device
/// without a usable directory.
class InMemoryCatalogueCache implements CatalogueCache {
  CachedCatalogue? _copy;

  @override
  Future<CachedCatalogue?> read() async => _copy;

  @override
  Future<void> write(CachedCatalogue copy) async => _copy = copy;
}

/// Keeps the copy in [file] as one JSON document.
///
/// The catalogue of one business is a short list that is only ever read and
/// replaced together, so it needs no database. The file is written under
/// another name and then renamed, so a crash in between leaves the old copy
/// or the new one.
class FileCatalogueCache implements CatalogueCache {
  const FileCatalogueCache(this.file);

  final File file;

  static const String _savedAt = 'saved_at';
  static const String _services = 'services';

  @override
  Future<CachedCatalogue?> read() async {
    try {
      if (jsonDecode(await file.readAsString()) case {
        _savedAt: final String savedAt,
        _services: final List<Object?> services,
      }) {
        return (
          savedAt: DateTime.parse(savedAt),
          services: [
            for (final service in services)
              (service as Map).cast<String, Object?>(),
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
  Future<void> write(CachedCatalogue copy) async {
    try {
      await file.parent.create(recursive: true);
      final next = File('${file.path}.next');
      await next.writeAsString(
        jsonEncode({
          _savedAt: copy.savedAt.toUtc().toIso8601String(),
          _services: copy.services,
        }),
        flush: true,
      );
      await next.rename(file.path);
    } on Exception {
      // Full or read-only storage. The app works without the copy.
    }
  }
}

/// Opens the copy of the catalogue: a file below the directory that
/// [cacheDirectory] returns.
///
/// The directory is asked for through a function, so this file does not
/// depend on a plugin; `main` passes `getApplicationCacheDirectory`. The
/// backend can send the catalogue again, so it belongs where the system may
/// clear it when storage runs short.
///
/// Never throws: without a usable directory the copy lives in memory for
/// this run.
Future<CatalogueCache> openCatalogueCache(
  Future<Directory> Function() cacheDirectory,
) async {
  try {
    final directory = await cacheDirectory();
    return FileCatalogueCache(File('${directory.path}/catalogue.json'));
  } on Exception {
    return InMemoryCatalogueCache();
  }
}
