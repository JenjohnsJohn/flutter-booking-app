import 'package:equatable/equatable.dart';

/// A confirmed appointment.
class Booking extends Equatable {
  const Booking({
    required this.id,
    required this.serviceId,
    required this.start,
  });

  /// The reference the backend issued; shown to the customer.
  final String id;

  final String serviceId;

  /// When the appointment begins, in the device's time zone.
  final DateTime start;

  @override
  List<Object?> get props => [id, serviceId, start];
}
