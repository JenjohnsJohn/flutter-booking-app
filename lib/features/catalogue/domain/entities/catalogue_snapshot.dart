import 'package:equatable/equatable.dart';

import 'service.dart';

/// The services and how current they are.
class CatalogueSnapshot extends Equatable {
  const CatalogueSnapshot(this.services, {this.savedAt});

  final List<Service> services;

  /// Null when [services] is what the backend says now.
  ///
  /// Otherwise the backend could not be reached and [services] is the copy
  /// kept on the device: what the backend said at this moment (in the
  /// device's time zone).
  final DateTime? savedAt;

  @override
  List<Object?> get props => [services, savedAt];
}

/// The answer to "which service has this id?" and how current it is.
class ServiceLookup extends Equatable {
  const ServiceLookup(this.service, {this.savedAt});

  /// Null when no bookable service has the id.
  final Service? service;

  /// Null when this is what the backend says now; otherwise the moment the
  /// backend was last reached, and the answer comes from the copy kept on
  /// the device since.
  final DateTime? savedAt;

  @override
  List<Object?> get props => [service, savedAt];
}
