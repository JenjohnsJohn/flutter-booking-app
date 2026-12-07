import 'package:equatable/equatable.dart';

/// A bookable service, for example a haircut or a car wash.
class Service extends Equatable {
  const Service({
    required this.id,
    required this.name,
    required this.duration,
    required this.priceCents,
    this.isActive = true,
  });

  final String id;
  final String name;
  final Duration duration;

  /// Price in the smallest currency unit, so no rounding happens in maths.
  final int priceCents;

  /// Inactive services stay in the backend for old bookings but cannot be
  /// booked any more.
  final bool isActive;

  @override
  List<Object?> get props => [id, name, duration, priceCents, isActive];
}
