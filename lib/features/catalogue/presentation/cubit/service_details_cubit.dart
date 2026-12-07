import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/service.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../../domain/usecases/get_service_by_id.dart';

part 'service_details_state.dart';

class ServiceDetailsCubit extends Cubit<ServiceDetailsState> {
  ServiceDetailsCubit(this._getServiceById)
    : super(const ServiceDetailsLoading());

  final GetServiceById _getServiceById;

  /// Loads the service with [id]. Safe to call again to retry after a failure.
  Future<void> load(String id) async {
    emit(const ServiceDetailsLoading());
    try {
      final service = await _getServiceById(id);
      emit(
        service == null
            ? const ServiceDetailsNotFound()
            : ServiceDetailsLoaded(service),
      );
    } on CatalogueException {
      emit(const ServiceDetailsFailure());
    }
  }
}
