import '../../domain/entities/service.dart';

/// Wire format of a service. Kept apart from the [Service] entity so a
/// backend change is absorbed here and does not ripple into the domain.
class ServiceDto {
  const ServiceDto({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.priceCents,
    required this.isActive,
  });

  /// Throws a [FormatException] when a required field is missing or has the
  /// wrong type.
  factory ServiceDto.fromJson(Map<String, Object?> json) {
    return switch (json) {
      {
        'id': final String id,
        'name': final String name,
        'duration_minutes': final int durationMinutes,
        'price_cents': final int priceCents,
      } =>
        ServiceDto(
          id: id,
          name: name,
          durationMinutes: durationMinutes,
          priceCents: priceCents,
          isActive: json['is_active'] as bool? ?? true,
        ),
      _ => throw FormatException('Unexpected service payload: $json'),
    };
  }

  final String id;
  final String name;
  final int durationMinutes;
  final int priceCents;
  final bool isActive;

  Service toEntity() => Service(
    id: id,
    name: name,
    duration: Duration(minutes: durationMinutes),
    priceCents: priceCents,
    isActive: isActive,
  );
}
