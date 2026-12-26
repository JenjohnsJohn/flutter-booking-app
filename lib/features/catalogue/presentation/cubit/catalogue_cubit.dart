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
  ///
  /// Without a connection the services are the ones kept on the device,
  /// and [CatalogueLoaded.savedAt] is set.
  Future<void> load() async {
    emit(const CatalogueLoading());
    try {
      final snapshot = await _getBookableServices();
      emit(CatalogueLoaded(snapshot.services, savedAt: snapshot.savedAt));
    } on CatalogueException {
      emit(const CatalogueFailure());
    }
  }

  /// Loads the catalogue again while it stays on screen, for a pull on
  /// the list. No progress indicator in place of the list: the page shows
  /// its own until the future completes.
  ///
  /// What the customer typed into the search field is kept, also what
  /// they typed while the request was out: the new services are narrowed
  /// by the search as it is then.
  ///
  /// When the request fails the services on screen stay, they are still
  /// the best there is. The result is dropped when [load] or another
  /// [refresh] replaced the services meanwhile.
  ///
  /// Does nothing until the catalogue is loaded.
  Future<void> refresh() async {
    final shown = state;
    if (shown is! CatalogueLoaded) return;
    try {
      final snapshot = await _getBookableServices();
      final current = state;
      if (isClosed ||
          current is! CatalogueLoaded ||
          !identical(current.services, shown.services)) {
        return;
      }
      emit(
        CatalogueLoaded(
          snapshot.services,
          query: current.query,
          matches: _searchServices(snapshot.services, current.query),
          savedAt: snapshot.savedAt,
        ),
      );
    } on CatalogueException {
      // What is on screen is still the best there is.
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
        savedAt: current.savedAt,
      ),
    );
  }
}
