import 'package:booking_app/app/router/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds the details location for a service id', () {
    expect(
      AppRoutes.serviceDetails('svc-wash-basic'),
      '/services/svc-wash-basic',
    );
  });

  test('encodes ids so they stay a single path segment', () {
    expect(AppRoutes.serviceDetails('a/b c'), '/services/a%2Fb%20c');
  });

  test('builds the free-times location below the service', () {
    expect(
      AppRoutes.availableSlots('svc-wash-basic'),
      '/services/svc-wash-basic/times',
    );
  });
}
