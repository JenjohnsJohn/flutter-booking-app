/// The time a busy backend has asked to be left alone (see `BackendBusy`).
///
/// One object for every kind of request to the booking backend. "Come back
/// in two minutes" is an answer about the backend, not about the request
/// that happened to get it: a backend that has sent the cancellations away
/// has not asked for the bookings and the free times to be fetched instead.
///
/// Kept in memory and gone with a restart. The cancellations, the only
/// requests that are sent without the customer asking, keep their waiting
/// time in the outbox as well.
class BackendPause {
  BackendPause({this._now = DateTime.now});

  /// The longest time a busy backend is left alone, whatever it asked for.
  ///
  /// The business keeps the time free for the customer until a
  /// cancellation arrives, so a backend that says "come back tomorrow" is
  /// asked again after this time all the same.
  static const Duration longest = Duration(minutes: 15);

  final DateTime Function() _now;
  DateTime? _until;

  /// Starts the pause the backend asked for and returns how long it is:
  /// [asked], but [longest] at most and never less than nothing.
  ///
  /// The backend's newest answer counts. A shorter time replaces a longer
  /// one that is still running.
  Duration start(Duration asked) {
    final wait = asked > longest
        ? longest
        : (asked.isNegative ? Duration.zero : asked);
    _until = _now().add(wait);
    return wait;
  }

  /// How much of the pause is left, or null when the backend may be asked.
  Duration? get remaining {
    final until = _until;
    if (until == null) return null;
    final now = _now();
    // Further away than the longest pause: the clock was set back. It must
    // not keep the app away for longer than the backend asked.
    if (now.isBefore(until) && until.difference(now) <= longest) {
      return until.difference(now);
    }
    _until = null;
    return null;
  }
}
