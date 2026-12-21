part of 'service_details_cubit.dart';

sealed class ServiceDetailsState extends Equatable {
  const ServiceDetailsState();

  @override
  List<Object?> get props => [];
}

final class ServiceDetailsLoading extends ServiceDetailsState {
  const ServiceDetailsLoading();
}

final class ServiceDetailsLoaded extends ServiceDetailsState {
  const ServiceDetailsLoaded(this.service, {this.savedAt});

  final Service service;

  /// Set when the backend could not be reached: [service] then comes from
  /// the copy kept on the device, and this is when the backend was last
  /// asked.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [service, savedAt];
}

/// The id is unknown or the service can no longer be booked. A link can
/// outlive the service it points to, so this is a normal state, not an error.
final class ServiceDetailsNotFound extends ServiceDetailsState {
  const ServiceDetailsNotFound();
}

final class ServiceDetailsFailure extends ServiceDetailsState {
  const ServiceDetailsFailure();
}
