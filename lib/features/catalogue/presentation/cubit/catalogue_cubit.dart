import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/service.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../../domain/usecases/get_bookable_services.dart';

part 'catalogue_state.dart';

class CatalogueCubit extends Cubit<CatalogueState> {
  CatalogueCubit(this._getBookableServices) : super(const CatalogueLoading());

  final GetBookableServices _getBookableServices;

  /// Loads the catalogue. Safe to call again to retry after a failure.
  Future<void> load() async {
    emit(const CatalogueLoading());
    try {
      emit(CatalogueLoaded(await _getBookableServices()));
    } on CatalogueException {
      emit(const CatalogueFailure());
    }
  }
}
