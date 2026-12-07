part of 'catalogue_cubit.dart';

sealed class CatalogueState extends Equatable {
  const CatalogueState();

  @override
  List<Object?> get props => [];
}

final class CatalogueLoading extends CatalogueState {
  const CatalogueLoading();
}

final class CatalogueLoaded extends CatalogueState {
  const CatalogueLoaded(this.services);

  final List<Service> services;

  @override
  List<Object?> get props => [services];
}

final class CatalogueFailure extends CatalogueState {
  const CatalogueFailure();
}
