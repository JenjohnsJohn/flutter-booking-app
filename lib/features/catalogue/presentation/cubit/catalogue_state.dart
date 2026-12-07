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
  const CatalogueLoaded(
    this.services, {
    this.query = '',
    List<Service>? matches,
  }) : matches = matches ?? services;

  /// Every service that can be booked.
  final List<Service> services;

  /// What the customer typed into the search field.
  final String query;

  /// The services that match [query]; all of them while it is empty.
  final List<Service> matches;

  @override
  List<Object?> get props => [services, query, matches];
}

final class CatalogueFailure extends CatalogueState {
  const CatalogueFailure();
}
