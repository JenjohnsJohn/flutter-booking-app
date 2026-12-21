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
    this.savedAt,
  }) : matches = matches ?? services;

  /// Every service that can be booked.
  final List<Service> services;

  /// What the customer typed into the search field.
  final String query;

  /// The services that match [query]; all of them while it is empty.
  final List<Service> matches;

  /// Set when the backend could not be reached: [services] is then the
  /// copy kept on the device, and this is when the backend was last asked.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [services, query, matches, savedAt];
}

final class CatalogueFailure extends CatalogueState {
  const CatalogueFailure();
}
