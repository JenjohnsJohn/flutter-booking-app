import 'package:equatable/equatable.dart';

/// The cancellations that are still on the device after an attempt to send
/// them, and what they wait for.
class UnsentCancellations extends Equatable {
  /// [backendBusy] is taken only while something waits: with a [count] of
  /// zero there is nothing a busy backend could be holding back.
  const UnsentCancellations(this.count, {bool backendBusy = false})
    : assert(count >= 0, 'count cannot be negative'),
      backendBusy = backendBusy && count > 0;

  /// Nothing waits.
  static const UnsentCancellations none = UnsentCancellations(0);

  /// How many cancellations wait. Their bookings are cancelled for the
  /// customer already.
  final int count;

  /// What they wait for: true when the backend asked to be left alone for
  /// a while, false when it could not be reached or the request failed.
  /// Always false while [count] is zero.
  ///
  /// The same distinction as [BookingsSnapshot.backendBusy], for the same
  /// reason: "no connection" sends the customer to their Wi-Fi settings, a
  /// busy server only asks them to wait.
  final bool backendBusy;

  @override
  List<Object?> get props => [count, backendBusy];
}
