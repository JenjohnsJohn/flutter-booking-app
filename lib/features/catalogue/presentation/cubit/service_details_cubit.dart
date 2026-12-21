import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/catalogue_snapshot.dart';
import '../../domain/entities/service.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../../domain/usecases/get_service_by_id.dart';

part 'service_details_state.dart';

class ServiceDetailsCubit extends Cubit<ServiceDetailsState> {
  ServiceDetailsCubit(this._getServiceById)
    : super(const ServiceDetailsLoading());

  final GetServiceById _getServiceById;

  /// Loads the service with [id]. Safe to call again to retry after a failure.
  ///
  /// Without a connection the service is the one kept on the device, and
  /// [ServiceDetailsLoaded.savedAt] is set.
  Future<void> load(String id) async {
    emit(const ServiceDetailsLoading());
    try {
      final ServiceLookup(:service, :savedAt) = await _getServiceById(id);
      emit(switch (service) {
        final service? => ServiceDetailsLoaded(service, savedAt: savedAt),
        null when savedAt == null => const ServiceDetailsNotFound(),
        // Not in the copy on the device. The service may have been added
        // since, so "no longer available" would be a guess.
        null => const ServiceDetailsFailure(),
      });
    } on CatalogueException {
      emit(const ServiceDetailsFailure());
    }
  }
}
