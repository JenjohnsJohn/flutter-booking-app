import '../../domain/entities/service.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../datasources/catalogue_data_source.dart';
import '../models/service_dto.dart';

class CatalogueRepositoryImpl implements CatalogueRepository {
  const CatalogueRepositoryImpl(this._dataSource);

  final CatalogueDataSource _dataSource;

  @override
  Future<List<Service>> getServices() async {
    try {
      final payload = await _dataSource.fetchServices();
      return [for (final json in payload) ServiceDto.fromJson(json).toEntity()];
    } on FormatException catch (error) {
      throw CatalogueException('Malformed catalogue response', cause: error);
    } on Exception catch (error) {
      throw CatalogueException('Could not load the catalogue', cause: error);
    }
  }
}
