part of 'confirm_booking_cubit.dart';

sealed class ConfirmBookingState extends Equatable {
  const ConfirmBookingState();

  @override
  List<Object?> get props => [];
}

/// The customer sees the chosen time and has not confirmed yet.
final class ConfirmBookingReady extends ConfirmBookingState {
  const ConfirmBookingReady();
}

final class ConfirmBookingSubmitting extends ConfirmBookingState {
  const ConfirmBookingSubmitting();
}

final class ConfirmBookingConfirmed extends ConfirmBookingState {
  const ConfirmBookingConfirmed(this.booking);

  final Booking booking;

  @override
  List<Object?> get props => [booking];
}

/// The time cannot be booked any more. Unlike [ConfirmBookingFailure] there
/// is nothing to retry: the customer has to choose another time.
final class ConfirmBookingSlotUnavailable extends ConfirmBookingState {
  const ConfirmBookingSlotUnavailable();
}

/// The booking could not be made, for example because the device is
/// offline. The same time can be tried again.
final class ConfirmBookingFailure extends ConfirmBookingState {
  const ConfirmBookingFailure();
}
