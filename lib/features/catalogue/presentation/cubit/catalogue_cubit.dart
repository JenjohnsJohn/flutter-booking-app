import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/service.dart';
import '../../domain/repositories/catalogue_repository.dart';
import '../../domain/usecases/get_bookable_services.dart';
import '../../domain/usecases/search_services.dart';

part 'catalogue_state.dart';

class CatalogueCubit extends Cubit<CatalogueState> {
  CatalogueCubit(
    this._getBookableServices, {
    this._searchServices = const SearchServices(),
  }) : super(const CatalogueLoading());

  final GetBookableServices _getBookableServices;
  final SearchServices _searchServices;

  /// Loads the catalogue. Safe to call again to retry after a failure.
  Future<void> load() async {
    emit(const CatalogueLoading());
    try {
      emit(CatalogueLoaded(await _getBookableServices()));
    } on CatalogueException {
      emit(const CatalogueFailure());
    }
  }

  /// Narrows the loaded catalogue to the services matching [query].
  ///
  /// Does nothing until the catalogue is loaded: there is nothing to search
  /// and the search field is not on screen.
  void search(String query) {
    final current = state;
    if (current is! CatalogueLoaded) return;

    emit(
      CatalogueLoaded(
        current.services,
        query: query,
        matches: _searchServices(current.services, query),
      ),
    );
  }
}
