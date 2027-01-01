import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/booking.dart';
import '../../domain/entities/upcoming_booking.dart';
import '../../domain/repositories/booking_repository.dart';
import '../../domain/usecases/cancel_booking.dart';
import '../../domain/usecases/get_upcoming_bookings.dart';
import '../../domain/usecases/send_unsent_cancellations.dart';
import '../../domain/usecases/watch_unsent_cancellations.dart';

part 'my_bookings_state.dart';

class MyBookingsCubit extends Cubit<MyBookingsState> {
  MyBookingsCubit(
    this._getUpcomingBookings,
    this._cancelBooking,
    this._sendUnsentCancellations,
    WatchUnsentCancellations watchUnsentCancellations,
  ) : super(const MyBookingsLoading()) {
    _unsent = watchUnsentCancellations().listen(_onUnsentChanged);
  }

  final GetUpcomingBookings _getUpcomingBookings;
  final CancelBooking _cancelBooking;
  final SendUnsentCancellations _sendUnsentCancellations;
  late final StreamSubscription<int> _unsent;

  /// Keeps [MyBookingsLoaded.unsentCancellations] right when cancellations
  /// are sent while the list is on screen, for example because the app
  /// came back to the foreground.
  ///
  /// While the list loads, a booking is being cancelled or [sendUnsent]
  /// runs, the number is left alone: they set it themselves when they
  /// finish, and a cancellation that goes through at once would otherwise
  /// show "1 not sent yet" for a moment.
  ///
  /// A number that went down is followed by [_reloadQuietly]: the
  /// cancellation was sent or given up, and only the backend knows which.
  void _onUnsentChanged(int count) {
    final current = state;
    if (current is! MyBookingsLoaded ||
        current.cancellingId != null ||
        current.isSendingUnsent ||
        current.unsentCancellations == count) {
      return;
    }
    final shown = MyBookingsLoaded(
      current.bookings,
      unsentCancellations: count,
      unsentBackendBusy: count > 0 && current.unsentBackendBusy,
      savedAt: current.savedAt,
      backendBusy: current.backendBusy,
      cancelProblem: current.cancelProblem,
      notCancelled: current.notCancelled,
    );
    emit(shown);
    if (count < current.unsentCancellations) unawaited(_reloadQuietly(shown));
  }

  /// Loads the bookings again without the progress indicator, after the
  /// number of waiting cancellations went down while [shown] was on
  /// screen.
  ///
  /// A cancellation leaves the outbox in two ways. It was sent: then the
  /// list is right already, and the reload only costs a request. Or it was
  /// given up: then its booking exists again and has to come back, which
  /// the number alone cannot do. A reload also replaces a saved copy with
  /// the real list when the connection is back.
  ///
  /// The result is dropped when anything else happened meanwhile: a
  /// cancellation that started while the request was out would be undone
  /// by a list from before it. When the reload fails the list stays.
  Future<void> _reloadQuietly(MyBookingsLoaded shown) async {
    try {
      final upcoming = await _getUpcomingBookings();
      if (isClosed || !identical(state, shown)) return;
      emit(
        MyBookingsLoaded(
          upcoming.bookings,
          unsentCancellations: shown.unsentCancellations,
          unsentBackendBusy:
              shown.unsentCancellations > 0 && upcoming.backendBusy,
          savedAt: upcoming.savedAt,
          backendBusy: upcoming.backendBusy,
          cancelProblem: shown.cancelProblem,
          notCancelled: _listed(shown.notCancelled, upcoming.bookings),
        ),
      );
    } on BookingException {
      // What is on screen is still the best there is.
    }
  }

  /// The [ids] that have a booking in [bookings], for
  /// [MyBookingsLoaded.notCancelled].
  ///
  /// A cancellation that was given up brings its booking back only when
  /// the backend still lists it. One that has started meanwhile, or was
  /// cancelled some other way, is not in the list, and a note about it
  /// would point at nothing.
  static Set<String> _listed(Set<String> ids, List<UpcomingBooking> bookings) {
    if (ids.isEmpty) return const {};
    return {
      for (final upcoming in bookings)
        if (ids.contains(upcoming.booking.id)) upcoming.booking.id,
    };
  }

  @override
  Future<void> close() async {
    await _unsent.cancel();
    return super.close();
  }

  /// Sends cancellations that are waiting for a connection, then loads the
  /// upcoming bookings. Safe to call again after a failure.
  ///
  /// Without a connection, or while the backend is busy, the bookings are
  /// the ones kept on the device; [MyBookingsLoaded.savedAt] is set and
  /// [MyBookingsLoaded.backendBusy] says which of the two it was.
  ///
  /// A cancellation that was given up in this attempt has its booking in
  /// the list again; [MyBookingsLoaded.notCancelled] names it.
  ///
  /// [retryNow] is for a tap on "Try again": cancellations that failed a
  /// moment ago and would wait for their next turn are tried as well.
  /// Opening the screen does not pass it.
  Future<void> load({bool retryNow = false}) async {
    emit(const MyBookingsLoading());
    try {
      final unsent = await _sendUnsentCancellations(retryNow: retryNow);
      final upcoming = await _getUpcomingBookings();
      emit(
        MyBookingsLoaded(
          upcoming.bookings,
          unsentCancellations: unsent.count,
          // The bookings were asked for after the cancellations, so that
          // answer is the newer one. A busy answer to a cancellation is
          // in it too: the request for the bookings was not sent then.
          unsentBackendBusy: unsent.count > 0 && upcoming.backendBusy,
          savedAt: upcoming.savedAt,
          backendBusy: upcoming.backendBusy,
          notCancelled: _listed(unsent.gaveUp, upcoming.bookings),
        ),
      );
    } on BookingException {
      emit(const MyBookingsFailure());
    }
  }

  /// Does what [load] does while the list stays on screen, for a pull
  /// down on it: sends the waiting cancellations, also the ones that
  /// failed a moment ago, then asks for the bookings.
  ///
  /// The returned future completes when that is over, whatever came of
  /// it, so the page knows when to take its indicator away. When the
  /// request fails the list stays as it is: what is on screen is better
  /// than a page that says it could not load. A note about a
  /// cancellation that did not go through leaves with the old list, and
  /// so does the one about cancellations that were given up, unless this
  /// attempt gave one up itself.
  ///
  /// The result is dropped when anything else happened meanwhile. The
  /// number of waiting cancellations is one such thing: when it goes
  /// down, [_reloadQuietly] asks for the bookings already.
  ///
  /// Does nothing unless a list is shown, and nothing while a booking is
  /// being cancelled or [sendUnsent] runs.
  Future<void> refresh() async {
    final shown = state;
    if (shown is! MyBookingsLoaded || shown.isBusy) return;
    try {
      final unsent = await _sendUnsentCancellations(retryNow: true);
      if (isClosed || !identical(state, shown)) return;
      final upcoming = await _getUpcomingBookings();
      if (isClosed || !identical(state, shown)) return;
      emit(
        MyBookingsLoaded(
          upcoming.bookings,
          unsentCancellations: unsent.count,
          unsentBackendBusy: unsent.count > 0 && upcoming.backendBusy,
          savedAt: upcoming.savedAt,
          backendBusy: upcoming.backendBusy,
          notCancelled: _listed(unsent.gaveUp, upcoming.bookings),
        ),
      );
    } on BookingException {
      // What is on screen is still the best there is.
    }
  }

  /// Tries to send the waiting cancellations now, for a tap on "Try again"
  /// in the note about them. The list stays on screen meanwhile, with
  /// [MyBookingsLoaded.isSendingUnsent] set.
  ///
  /// The waiting time after a failed attempt is skipped, as when the app
  /// comes back to the foreground, and with the same limit.
  ///
  /// When fewer are waiting afterwards the bookings are loaded again, for
  /// the reason given at [_reloadQuietly]. When nothing got through, the
  /// flag is taken back and [MyBookingsLoaded.unsentBackendBusy] says what
  /// this attempt found: the note may change from "as soon as you are
  /// online again" to "the server is busy", or back.
  ///
  /// A cancellation that is given up in this attempt is one fewer waiting
  /// as well, so its booking comes back with that reload and
  /// [MyBookingsLoaded.notCancelled] names it. When the reload fails the
  /// booking is not in the list and nothing is said about it; the next
  /// list that loads shows it without a note.
  ///
  /// Does nothing when nothing is waiting, while a booking is being
  /// cancelled, or while an earlier call is still running.
  Future<void> sendUnsent() async {
    final current = state;
    if (current is! MyBookingsLoaded ||
        current.unsentCancellations == 0 ||
        current.cancellingId != null ||
        current.isSendingUnsent) {
      return;
    }
    final sending = MyBookingsLoaded(
      current.bookings,
      unsentCancellations: current.unsentCancellations,
      unsentBackendBusy: current.unsentBackendBusy,
      savedAt: current.savedAt,
      backendBusy: current.backendBusy,
      cancelProblem: current.cancelProblem,
      notCancelled: current.notCancelled,
      isSendingUnsent: true,
    );
    emit(sending);
    final unsent = await _sendUnsentCancellations(retryNow: true);
    // A reload from the note above the list has taken over.
    if (isClosed || !identical(state, sending)) return;

    var bookings = current.bookings;
    var savedAt = current.savedAt;
    var backendBusy = current.backendBusy;
    // Why the rest still waits, from this attempt. A reload asks the
    // backend once more after it, so its answer is the newer one.
    var unsentBackendBusy = unsent.backendBusy;
    if (unsent.count < current.unsentCancellations) {
      try {
        final upcoming = await _getUpcomingBookings();
        if (isClosed || !identical(state, sending)) return;
        bookings = upcoming.bookings;
        savedAt = upcoming.savedAt;
        backendBusy = upcoming.backendBusy;
        unsentBackendBusy = upcoming.backendBusy;
      } on BookingException {
        if (isClosed || !identical(state, sending)) return;
      }
    }
    emit(
      MyBookingsLoaded(
        bookings,
        unsentCancellations: unsent.count,
        unsentBackendBusy: unsent.count > 0 && unsentBackendBusy,
        savedAt: savedAt,
        backendBusy: backendBusy,
        cancelProblem: current.cancelProblem,
        // The ones from before stay, as the note about a cancellation
        // that did not go through does.
        notCancelled: _listed({
          ...current.notCancelled,
          ...unsent.gaveUp,
        }, bookings),
      ),
    );
  }

  /// Cancels [booking] and takes it off the list.
  ///
  /// Without a connection the booking leaves the list all the same and is
  /// counted in [MyBookingsLoaded.unsentCancellations] until it was sent.
  /// The same when the backend is busy; then
  /// [MyBookingsLoaded.unsentBackendBusy] is set.
  ///
  /// The booking is cancelled as the list has it now, found by the id of
  /// [booking]. The customer is asked first, and the list can change
  /// under that question: a booking that was moved meanwhile is judged by
  /// the start it has now, not by the one on the row that was tapped.
  /// One that left the list is gone already, and nothing is sent for it.
  ///
  /// Does nothing while another cancellation is running or [sendUnsent]
  /// is. When it fails the list stays as it is and the state says why.
  Future<void> cancel(Booking booking) async {
    final current = state;
    if (current is! MyBookingsLoaded ||
        current.cancellingId != null ||
        current.isSendingUnsent) {
      return;
    }
    final listed = [
      for (final upcoming in current.bookings)
        if (upcoming.booking.id == booking.id) upcoming.booking,
    ].firstOrNull;
    if (listed == null) return;

    final bookings = current.bookings;
    final unsent = current.unsentCancellations;
    final unsentBusy = current.unsentBackendBusy;
    final savedAt = current.savedAt;
    final backendBusy = current.backendBusy;
    emit(
      MyBookingsLoaded(
        bookings,
        unsentCancellations: unsent,
        unsentBackendBusy: unsentBusy,
        savedAt: savedAt,
        backendBusy: backendBusy,
        cancellingId: listed.id,
      ),
    );
    try {
      final outcome = await _cancelBooking(listed);
      emit(
        MyBookingsLoaded(
          [
            for (final upcoming in bookings)
              if (upcoming.booking.id != listed.id) upcoming,
          ],
          unsentCancellations: outcome == .confirmed ? unsent : unsent + 1,
          // The newest answer counts for all that wait: they are sent
          // together. A confirmed one leaves the others as they were.
          unsentBackendBusy: switch (outcome) {
            .confirmed => unsentBusy,
            .waitingForConnection => false,
            .waitingForBackend => true,
          },
          savedAt: savedAt,
          backendBusy: backendBusy,
        ),
      );
    } on CancellationTooLateException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          unsentBackendBusy: unsentBusy,
          savedAt: savedAt,
          backendBusy: backendBusy,
          cancelProblem: .tooLate,
        ),
      );
    } on BookingException {
      emit(
        MyBookingsLoaded(
          bookings,
          unsentCancellations: unsent,
          unsentBackendBusy: unsentBusy,
          savedAt: savedAt,
          backendBusy: backendBusy,
          cancelProblem: .failed,
        ),
      );
    }
  }
}
