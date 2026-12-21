import '../../domain/entities/catalogue_snapshot.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../datasources/catalogue_data_source.dart';
import '../local/catalogue_cache.dart';
import '../models/service_dto.dart';

class CatalogueRepositoryImpl implements CatalogueRepository {
  const CatalogueRepositoryImpl(
    this._dataSource,
    this._cache, {
    this._now = DateTime.now,
  });

  final CatalogueDataSource _dataSource;

  /// The backend's last answer to "which services?", for the time without
  /// a connection.
  final CatalogueCache _cache;

  /// The clock. A parameter so tests can fix the current time.
  final DateTime Function() _now;

  @override
  Future<CatalogueSnapshot> getServices() async {
    try {
      final List<Map<String, Object?>> payload;
      try {
        payload = await _dataSource.fetchServices();
      } on Exception {
        // Not reachable. The copy on the device is the next best answer;
        // without one this is the failure it always was.
        final copy = await _cache.read();
        if (copy == null) rethrow;
        return _snapshot(copy.services, savedAt: copy.savedAt.toLocal());
      }
      final snapshot = _snapshot(payload);
      // Kept only after it could be read, so a bad answer never replaces a
      // good copy.
      await _cache.write((savedAt: _now(), services: payload));
      return snapshot;
    } on FormatException catch (error) {
      throw CatalogueException('Malformed catalogue response', cause: error);
    } on Exception catch (error) {
      throw CatalogueException('Could not load the catalogue', cause: error);
    }
  }

  static CatalogueSnapshot _snapshot(
    List<Map<String, Object?>> payload, {
    DateTime? savedAt,
  }) => CatalogueSnapshot([
    for (final json in payload) ServiceDto.fromJson(json).toEntity(),
  ], savedAt: savedAt);
}
