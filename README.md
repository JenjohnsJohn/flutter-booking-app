# Flutter Booking App

[![CI](https://github.com/JenjohnsJohn/flutter-booking-app/actions/workflows/ci.yml/badge.svg)](https://github.com/JenjohnsJohn/flutter-booking-app/actions/workflows/ci.yml)

A service-booking app written from scratch as a production-style Flutter reference:
Clean Architecture, Bloc, offline-first, English/German, tested and built in CI.

It is a work in progress and is built in small, finished increments. The
status table below is kept honest: only ticked items are in the repository.

## Status

| Area | State |
| --- | --- |
| Dart project on Flutter 3.50 / Dart 3.14 with `material_ui` | done |
| Environment config for dev / staging / prod | done |
| Light and dark theme | done |
| CI: format, analyze, test | done |
| Clean Architecture layers and dependency injection (catalogue feature) | done |
| Android and iOS projects with matching flavours | next |
| Routing with `go_router`: catalogue, service details, deep links, unknown locations | done |
| Auth redirect and bottom navigation | planned |
| Catalogue search by name | done |
| Free times of a service for the next seven days | done |
| Booking a time: pick, confirm, handle a time that was just taken | done |
| My bookings: upcoming appointments, cancel up to two hours ahead | done |
| Moving a booking to another time, in one request | done |
| Auth, server-side search and paging | planned |
| Cancelling without a connection: kept in an outbox, sent later | done |
| Unsent cancellations survive a restart (outbox in a file) | done |
| Unsent cancellations are sent when the app comes back to the foreground; the note follows the outbox | done |
| "Try again" on the note about unsent cancellations; a cancellation that was given up brings its booking back without a reload | done |
| A note says why a booking is back when its cancellation was given up (on load, pull and "Try again") | done |
| The note is not lost when the list could not be loaded at that moment: it comes with the next list from the backend | done |
| Cancelling a booking while others wait: the number afterwards is the outbox's, and a booking whose cancellation was given up in that attempt is listed again | done |
| A backend that says when to come back (`Retry-After`) is left alone until then, 15 minutes at most | done |
| That pause holds for every request: loading shows the saved copy without asking, whichever request got the answer | done |
| "My bookings" says "The server is busy right now" above the saved copy when that is the reason, not "No connection" | done |
| A cancellation that gets the busy answer ends that attempt: the ones behind it are not sent into the pause | done |
| The two lists of free times (booking and moving) say the same above their saved copy | done |
| The note about unsent cancellations says "The server is busy right now" when that is why they wait | done |
| "Try again" on that note changes the sentence when the reason has changed, also when nothing got through | done |
| A request that does not reach the backend is not a failed attempt: a cancellation waits for as long as the phone is offline | done |
| A damaged outbox file keeps the cancellations that can still be read | done |
| My bookings without a connection: the list of the last load, marked as such | done |
| Pulling "My bookings" down loads it again; the list stays on screen meanwhile, and when that fails | done |
| "You have no upcoming bookings" can be pulled down too, anywhere on the page | done |
| Pulling the catalogue down loads it again; the services and the search stay meanwhile, and when that fails | done |
| Pulling the free times of a service down loads them again; the times stay meanwhile, and when that fails | done |
| Pulling the page that moves a booking down loads the booking and its free times again; not while the move is being sent | done |
| Catalogue and service details without a connection: the services of the last load, marked as such | done |
| Free times without a connection: the times of the last load, marked as such | done |
| English / German localisation: app strings, durations, prices, dates, times | done |
| Accessibility: tap targets, labels, contrast and large text checked by tests on every screen | done |
| Accessibility: a walk through the app with TalkBack and VoiceOver | planned |

## Run it

Requires Flutter 3.50 or newer.

```sh
flutter pub get
flutter test
```

`flutter pub get` also generates the localisation classes into
`lib/l10n/generated/`, which is not checked in.

The Android and iOS projects are not checked in yet, so until they land,
generate them locally before `flutter run`:

```sh
flutter create --platforms=android,ios --org dev.jenjohns .
flutter run --dart-define-from-file=config/dev.json
```

## Environments

Each environment is a JSON file in [`config/`](config) that is passed at build time:

```sh
flutter run --dart-define-from-file=config/staging.json
```

| Key | Purpose |
| --- | --- |
| `FLAVOR` | `dev`, `staging` or `prod` |
| `APP_NAME` | Name shown in the app bar and task switcher |
| `API_BASE_URL` | Backend the build talks to |

`AppConfig.fromEnvironment()` reads these once in `main.dart` and the result is
passed down as a plain object. The URLs in this repository are placeholders;
the files hold configuration only and never secrets.

## Project layout

```
lib/
  main.dart            composition root: config, dependencies, runApp
  app/                 root widget, AppConfig and Flavor, themes
    router/            route locations and the go_router configuration
    widgets/           widgets used by more than one feature: the note about
                       reading from the device, the note about something
                       that did not go through, the message in the middle
                       of a page, the question before a booking changes
  core/
    di/                service locator (get_it)
  l10n/                app_en.arb (template), app_de.arb, `context.l10n`
  features/
    catalogue/
      domain/          Service and CatalogueSnapshot entities, repository
                       contract, use cases
      data/            DTO, data source, repository implementation
        local/         the copy of the catalogue for the time without a
                       connection
      presentation/    cubits and pages for the catalogue and service details
    booking/
      domain/          TimeSlot, Booking, BookingsSnapshot and UpcomingBooking
                       entities, repository
                       contract, GetAvailableSlots, BookSlot,
                       GetUpcomingBookings, CancelBooking, RescheduleBooking,
                       SendUnsentCancellations, WatchUnsentCancellations
      data/            data source, repository implementation
        local/         the copies of the bookings and of the free times for
                       the time without a connection
        sync/          the outbox for cancellations made without a connection
                       and the file it is kept in; the pause a busy backend
                       asked for
      presentation/    cubits and pages for the free times, the confirmation,
                       my bookings and moving a booking; the shared list of
                       times
test/                  mirrors lib/
config/                one JSON file per environment
```

## Architecture

Code is grouped feature-first, and every feature has three layers.
Dependencies point inwards only:

```mermaid
flowchart LR
  subgraph presentation
    Page[CataloguePage] --> Cubit[CatalogueCubit]
  end
  subgraph domain
    UseCase[GetBookableServices] --> Contract[CatalogueRepository]
    Entity[Service]
  end
  subgraph data
    Impl[CatalogueRepositoryImpl] --> Source[CatalogueDataSource]
    Impl --> Dto[ServiceDto]
  end
  Cubit --> UseCase
  Impl -. implements .-> Contract
```

- **domain** is plain Dart: entities, the repository contract and use cases.
  It imports neither Flutter nor the data layer.
- **data** implements the contract. DTOs absorb the wire format, and every
  low-level error leaves the layer as a `CatalogueException`.
- **presentation** talks to use cases through a Cubit and renders sealed
  states with an exhaustive `switch`.

The catalogue and the schedule currently read from in-memory data sources
with the same shape the API will return; replacing one is a single line in
the service locator. Bookings made in the app are kept in memory as well and
are gone after a restart.

## Navigation

| Location | Screen |
| --- | --- |
| `/` | Services catalogue |
| `/services/:serviceId` | Details of one service |
| `/services/:serviceId/times` | Free times of that service |
| `/services/:serviceId/times/confirm?start=<UTC timestamp>` | Confirm a booking at that time |
| `/bookings` | The customer's upcoming bookings, with cancel and move |
| `/bookings/:bookingId/reschedule` | Move that booking to another time |
| anything else | "Page not found" with a way back to the catalogue |

Locations are built in [`app_routes.dart`](lib/app/router/app_routes.dart) and
wired to pages in [`app_router.dart`](lib/app/router/app_router.dart). A link
to a service that no longer exists opens the details screen in its "no longer
available" state instead of failing. A confirm link without a readable start
time opens the list of free times, and one to a time that has passed says so
when the customer tries to book it.

## Localisation

The app ships in English and German and follows the device language. Strings
live in [`lib/l10n/app_en.arb`](lib/l10n/app_en.arb) (the template, with a
description per message) and [`app_de.arb`](lib/l10n/app_de.arb); widgets
read them through `context.l10n`.

To add a string, add it to both ARB files and run `flutter pub get`. To add a
language, add `app_<code>.arb`.

- Durations and prices are messages with placeholders, so number and currency
  formats follow the locale: `€19.50` in English, `19,50 €` in German.
- Dates and times are messages with `DateTime` placeholders: a day heading
  reads `Tuesday, December 8, 2026` or `Dienstag, 8. Dezember 2026`, a start
  time `2:30 PM` or `14:30`.
- Service names come from the backend and are shown as delivered.
- Any other device language gets English (`preferred-supported-locales` in
  [`l10n.yaml`](l10n.yaml)).

## Accessibility

[`test/accessibility/`](test/accessibility/accessibility_test.dart) pumps
every screen in the states a customer can meet (35 of them: loaded, empty,
failed, reading a saved copy, after an action, and the two questions the app
asks before it cancels or moves a booking) and checks each one

- against the guidelines that `flutter_test` ships: tap targets of at least
  48 x 48 (Android) and 44 x 44 (iOS), a label on everything that can be
  tapped, and text contrast of at least 4.5:1 (3:1 for large text) - in
  English and German, with the light and the dark theme;
- on a 320 x 568 screen with the text twice and three times as large, where
  nothing may overflow.

The first run of the large-text check failed on nine of the 25 states
there were then: a note above a list took the room of the list, and a
message in the middle of a page was cut off. What changed:

- What a page says above a list (the note about a saved copy, the booking
  that is being moved, a problem) is now the head of the list and scrolls
  away with it. The search field of the catalogue stays in place.
- A message in the middle of a page is one widget, `PageMessage`, and
  scrolls when it is taller than its space. It replaced five private copies.
- Because a problem with a move is said at the top of that list, the list
  goes back to the top when one comes up.
- The icon above such a message only repeats the sentence and is hidden
  from screen readers.

The two confirmation dialogs joined the test later, and both failed the
large-text check: the dialog was cut off at the bottom, the question before
a cancellation by 240 pixels in German. They are now one function,
`askToConfirm`: question and detail scroll when they are taller than the
screen, the two buttons stay in place. A case in the test opens its dialog
with a tap and fails when no dialog came up, so a tap that missed cannot
pass as a dialog that was checked.

The check with the text three times as large came last (the largest
accessibility size of iOS is about that; Android goes to twice), and two
things failed it:

- The catalogue could not be laid out at all. The price stood beside the
  name of a service, as the trailing part of a `ListTile`, and at that size
  it was as wide as the row. A price wider than two fifths of the row now
  goes under the duration, measured with the font the customer has; in the
  usual font it stays where it was. At twice the size it goes under as
  well, where it used to leave the name a few letters a line.
- The question before a cancellation overflowed again, in German, by 44
  pixels: this time it was the two buttons, one above the other with
  wrapped labels. They may take two fifths of the screen now and scroll
  beyond that, in their own part of the dialog, so the question above them
  keeps its room.

"My bookings" is also checked with the two problems a cancellation can
have, and with the notes for a busy server.

As before, the heading of a day in the list of times is marked as a heading,
and notes and problems are live regions, so a screen reader says them once
when they appear.

Not covered by these tests: the order in which a screen reader walks through
a page, and whether a label makes sense to somebody who only hears it. That
needs a person with TalkBack and VoiceOver and has not been done yet.

## Decisions so far

- **`material_ui` instead of `package:flutter/material.dart`.** The SDK copy is
  deprecated as of Flutter 3.50, so new code starts on the standalone package.
- **Config through `--dart-define-from-file`, not a `main_<flavor>.dart` per
  environment.** One entry point, and the values are compile-time constants.
  An unknown `FLAVOR` throws at start-up instead of falling back to a default.
- **`AppConfig` is passed to the root widget as a parameter.** Widget tests pump
  the app with any flavour without touching compile-time defines.
- **Non-production builds carry a banner with the flavour name**, so a tester
  can always tell which backend the build on their phone talks to.
- **Business rules live in use cases.** "Only active services, sorted by name"
  is in `GetBookableServices`, not in a widget or a repository, so every
  screen applies it the same way and it is tested without Flutter.
- **`get_it` is read only at the composition root.** Classes receive their
  dependencies through constructors, which keeps them testable with plain
  mocks and makes the object graph visible in one file.
- **Pages do not import the router.** A page reports what the customer did
  through a callback (`onServiceSelected`, `onBackToCatalogue`) and
  `app_router.dart` decides where that leads. Pages are tested with a plain
  `MaterialApp`, and navigation is tested once, through the real router.
- **The details screen loads by id, not from an object passed along.** The
  same code path serves a tap in the catalogue and a deep link, so a link
  cannot show something a tap would not.
- **Search filters the loaded list on the device, without a debounce.** The
  catalogue of one business is a short list that is already in memory, so
  every keystroke can be answered at once and works offline. The matching
  rule is a use case (`SearchServices`), and the state keeps the full list
  next to the matches, so "nothing matches" and "nothing to book" stay two
  different screens. Debouncing and cancelling stale requests belong to
  server-side search and arrive with it.
- **The search field owns its text.** The cubit hears about changes but never
  writes back into the field, so a rebuild cannot move the cursor.
- **What counts as a bookable time is a use case.** `GetAvailableSlots`
  offers a slot when it is free, starts at least 30 minutes from now and
  lies within the next seven days. It passes that range to the repository
  and applies it again to the answer, so the screen shows the same times
  whether or not a backend filters exactly.
- **The clock is a parameter.** `GetAvailableSlots` takes `now` as a function
  that defaults to `DateTime.now`, so its tests run against a fixed Tuesday
  morning instead of the day the build happens to run.
- **Start times are converted to the device's time zone at the data
  boundary.** The repository parses the ISO 8601 string and calls
  `toLocal()`, so every layer above it works with local times and a
  backend that answers in UTC needs no change in the app.
- **"No longer available" is its own outcome, not an error.** When a booking
  is refused because the time was taken, retrying cannot help, so the
  repository raises `SlotUnavailableException` and the screen offers
  "Choose another time". Every other failure keeps the chosen time on screen
  with "Try again". The app never decides on its own that a time is still
  free: two customers can confirm at once, and only the backend sees both.
- **The notice period is checked again on confirm.** The list of free times
  can be minutes old when the customer taps "Book this time", so `BookSlot`
  applies the 30-minute rule once more before a request goes out.
- **A second tap cannot book twice.** `ConfirmBookingCubit` ignores `confirm`
  while a request is running and after it succeeded, and the page replaces
  the button with a progress indicator in the meantime.
- **The chosen time travels in the location, as a UTC timestamp.** The
  confirmation screen is restorable and linkable like every other screen, and
  the link means the same instant on a device in another time zone.
- **The list of free times reloads when the customer comes back to it.** The
  router awaits the confirmation screen and then asks the cubit to load
  again, so a time that was just booked or just taken is not offered twice.
- **"My bookings" is a use case that joins two repositories.**
  `GetUpcomingBookings` keeps the bookings that have not started, sorts them
  soonest first and adds each service's name from the catalogue, retired
  services included, because a service that can no longer be booked may
  still have bookings. The names are an extra: when the catalogue cannot be
  loaded the list still appears, with a neutral label instead of the name.
- **The cancellation rule lives in one place.** `CancelBooking` refuses a
  booking that starts in less than two hours before any request goes out,
  with the same clock-as-parameter pattern as the other use cases. "Too
  late" is its own exception and its own message, because trying again
  cannot help; any other failure says so and leaves the list as it was.
- **Cancelling twice is not an error.** The data source treats a booking
  that is already gone as cancelled, so a request that is repeated after a
  lost response does no harm.
- **A cancellation is for the booking as the list has it now.** A pull on
  "My bookings" can still be out when "Cancel" is tapped, and its answer
  then arrives under the question "Cancel this booking?". The question
  stays, with the day and time of the row that was tapped. "Cancel
  booking" then cancels the booking with that id as the list has it at
  that moment: one that was moved on another device is judged by the
  start it has now, so the two-hour rule cannot be passed, or failed,
  with a time the booking no longer has. One that left the list is gone
  already; nothing is sent for it and no cancellation is kept for later.
  The cubit looks the booking up, because the row that was tapped may not
  be on screen any more.
- **One cancellation at a time, shown where it happens.** The state carries
  the id of the booking that is being cancelled: its row shows a progress
  indicator, every button is locked, and the cubit ignores a second
  request. Cancelling asks first, in a dialog that repeats service, day and
  time.
- **A cancellation does not need a connection; making or moving a booking
  does.** Cancelling is the one request nobody else can get in the way of,
  and the backend accepts it twice, so it is safe to keep on the device and
  send later. It goes into an outbox
  ([`write_outbox`](https://github.com/JenjohnsJohn/write_outbox), a small
  package written for this app and published on
  [pub.dev](https://pub.dev/packages/write_outbox)) before the request is
  tried; when the request fails, the booking still leaves the list and a
  note says that the cancellation will be sent. A new or moved booking can
  be refused because the time was taken meanwhile, and telling the customer
  "booked" before the backend agreed would be a promise the app cannot keep.
- **The backend stays the source of truth for the list.** "My bookings"
  first sends what is waiting, then loads, then leaves out the bookings
  whose cancellation is still waiting. Nothing is merged or guessed on the
  device.
- **A cancellation that cannot be delivered comes back.** After 20 failed
  attempts, spread out by exponential backoff, it is given up and the
  booking is listed again: visible and cancellable once more is better than
  hidden while the business still expects the customer. A request that did
  not reach the backend is not one of the 20, see "Offline is not a failed
  attempt" below. The attempt that gives up says which booking it was:
  `CancellationOutbox.flush` answers with the ids, and
  `sendUnsentCancellations` hands them on in `UnsentCancellations.gaveUp`.
  "My bookings" reads it when it loads, on a pull and on "Try again": the
  ids that are in the new list go into `MyBookingsLoaded.notCancelled`,
  and a note above the list says that a cancellation could not be sent
  and that the booking can be cancelled once more. A booking the backend
  no longer lists is not named. The note leaves when the customer cancels
  a booking or the list loads again. The answer is given once, and the
  list that should show the booking may not come: the request fails, the
  copy on the device is shown instead, or a pull is dropped because
  something else happened meanwhile. The cubit keeps such ids until a
  list from the backend has been looked at with them, so the note comes
  with the booking, whenever that is. Two flushes still drop the answer:
  the one inside a cancellation and the one when the app comes back to
  the foreground. There the booking comes back without the note.
- **Coming back to the app sends what waited, and the note follows the
  outbox, not the screen.** Until now cancellations were sent only when "My
  bookings" was opened, and the screen counted them itself. Now `main` gives
  the root widget a callback for "the app is in the foreground again"
  (`AppLifecycleListener`), which sends what is due; the customer who went
  to switch the Wi-Fi on comes back to the same screen and need not reload
  it. The cubit of "My bookings" no longer has to be the one that sent
  them: it listens to the number of waiting cancellations, which the
  repository takes from the outbox's `changes` stream, and the note goes
  away when the last one was delivered. While a booking is being cancelled
  the cubit does not show what that stream says, because every
  cancellation sits in the outbox for a moment before its request returns,
  and the note would flash. It keeps the newest number, though. A
  cancellation sends the ones that waited before it in the same attempt,
  and one of them may get through or be given up there; "the number from
  before, plus this one" is then one too many, and stayed so until the
  outbox changed again. When the cancellation has answered, a number the
  outbox told meanwhile is shown if it is lower than that sum, and the
  bookings are asked for once more, as after any number that went down: a
  cancellation that was given up has its booking in the list again. A
  higher number is not used; it is from the moment this cancellation sat
  in the outbox itself. One thing is left out on purpose: only the number
  follows the stream, so a cancellation that was given up brings its
  booking back with the next load, as before.
- **Coming back skips the waiting time, at most once a minute.** A
  cancellation that failed waits a little longer after every failure, which
  is right while nobody knows whether the backend can be reached. A customer
  who comes back to the app has often just switched the connection on, so
  that flush asks the outbox to try at once (`flush(retryNow: true)`,
  write_outbox 0.6.0). An early attempt counts towards the 20 like any
  other, though: someone switching between apps on a train without a signal
  would use them up within minutes and see the booking come back. So the
  waiting time is skipped once a minute at most; another return within
  that minute sends only what is due. Opening "My bookings" does not skip
  it, that happens too often to be a sign of a new connection.
- **Offline is not a failed attempt.** The entry above protected the 20
  attempts from a customer on a train; a phone that stays offline for
  long enough used them up all the same, one ordinary flush at a time, and
  the booking came back although nobody had ever asked the backend. The data
  source now has a name for "the request did not get as far as the
  backend", `BackendUnreachable`, and the sender answers the outbox with
  `SendResult.unreachable` (write_outbox 0.8.0). Such a request is not
  counted and gets no waiting time, the flush ends there instead of
  trying every other cancellation into the same dead connection, and the
  next flush starts with the same one. What still counts is a request that
  got an answer (a busy backend) or failed in a way nobody can name: those
  are the cases where trying for ever would hide a booking for good. The
  once-a-minute limit stays for them. The repository needs no change,
  for the screens an unreachable backend is "no connection" as before.
  The sample data source is always reachable; the tests are not.
- **A busy backend is left alone for as long as it asks, and no longer
  than 15 minutes.** A backend that answers 429 or 503 with `Retry-After`
  has said when the next request is welcome. The data source reports that
  as `BackendBusy` with the time, and the sender passes it to the outbox
  (`SendResult.retryAfter`, write_outbox 0.7.0), which keeps it with the
  cancellation, so it also holds after a restart. Until the time is over
  nothing is sent at all: not the other cancellations that wait, and not on
  coming back to the app or on "Try again" either, the two places that
  otherwise skip a waiting time. The customer being back is a reason to
  think the phone has a connection again; it says nothing about a backend
  that has asked for a pause. Such a flush is not counted as the early
  attempt of that minute. The time is cut at 15 minutes: the business keeps
  the appointment free until the cancellation arrives, so "come back
  tomorrow" is not followed. The attempt counts towards the 20 like any
  failed one. The sample data source is never busy; the tests are.
  One gap was left until the tests ran the screen's cubit on the real
  repository and outbox (`test/features/booking/integration/`): the pause
  was looked at when an attempt began, so a cancellation that got the busy
  answer was followed by the next one in the same attempt, a moment after
  the backend had asked to be left alone. Cancelling a booking while
  another cancellation waited did exactly that. Now the sender looks
  again before each request and ends the attempt the way it does for a
  backend that cannot be reached: the cancellations behind lose no
  attempt and get no waiting time of their own.
  One thing is still open, and a test in that folder states it
  (`send_while_three_wait_test.dart`): when the app comes back to the
  foreground with several cancellations waiting and one behind the first
  gets the busy answer, the screen is told only how many wait. The
  number was the same before that answer as after it, so the note goes
  on saying "as soon as you are online again" until "Try again" or a
  pull on the list asks.
- **The pause belongs to the backend, not to the request that got the
  answer.** At first only the cancellations kept it, so a backend that had
  just sent a cancellation away was asked for the bookings a moment later.
  Now there is one `BackendPause`, shared by the outbox and the
  repository. A busy answer to any request starts it, and until it is over
  the repository sends nothing: loading the bookings or the free times
  returns the saved copy, marked with its time like without a connection,
  and "Try again" on that note makes no request either. Without a copy the
  load fails as it does without a connection. Making and moving a booking
  fail the same way, without a request; they are never repeated by the
  app, so nothing is queued. The repository raises the `BackendBusy` it
  would have got, with the time that is left, which keeps one code path
  for "busy" and "asked not to ask". The pause lives in memory: after a
  restart the first load asks once, and the cancellations still wait,
  because the outbox keeps their time in its file.
- **A busy server is not called a missing connection.** The note above a
  saved copy began with "No connection." whatever the reason, so a
  customer with full signal was sent looking for a problem on their side.
  The repository knows which of the two it was, and now says so:
  `BookingsSnapshot.backendBusy` goes with `savedAt` through the use case
  and the cubit, and "My bookings" reads "The server is busy right now.
  These are your bookings as of ..." instead. It is one boolean next to
  the time, not a reason type: there are two reasons, and the screen only
  picks a sentence. The button stays "Try again" and stays enabled; the
  repository decides whether a request goes out, and a note that counted
  down the pause would promise more than a 15-minute cut can keep. The
  two lists of free times do the same: `SlotsSnapshot.backendBusy` reaches
  `AvailableSlotsLoaded` and, as `slotsBackendBusy`, the state of the
  screen that moves a booking, and `SavedSlotsNote` reads "The server is
  busy right now. These times were free on ...". The second half of the
  sentence stays, because it is true for both reasons: a time in a copy
  may be taken by now.
- **Unsent cancellations say what they wait for.** The note read "will be
  sent as soon as you are online again" for a cancellation that a busy
  server had sent away, to a customer who was online. `cancel` now has a
  third outcome, `waitingForBackend`, next to `confirmed` and
  `waitingForConnection`: the repository looks at the pause after the
  flush, so it does not matter whether this cancellation got the busy
  answer or was not sent at all because the pause was already running.
  The state keeps it as `unsentBackendBusy`, apart from `backendBusy`,
  which belongs to a saved copy: a cancellation can meet a busy server
  while the list on screen is a fresh one. The note then reads
  "Cancelled. The server is busy right now; this will be sent as soon as
  it has time again." The newest answer counts for all that wait, since
  they are sent together; loading and the quiet reload set it from the
  answer to the bookings request.
- **Sending the waiting cancellations answers with the reason, not only
  the number.** A "Try again" on the note that got nothing through kept
  the sentence it had: `sendUnsentCancellations` returned a number, and a
  number does not say why. It now returns `UnsentCancellations`, the count
  and `backendBusy`, read from the pause after the flush like the outcome
  of `cancel`. So the customer who cancelled offline, came back online and
  tapped "Try again" at a busy server reads "the server is busy" instead
  of "as soon as you are online again", and the other way round. The
  outbox's `FlushReport` was the other candidate and is not passed up: it
  says what happened to the requests of this flush, and a flush that
  sends nothing because the pause is running has nothing to report, while
  the pause knows. When the attempt got something through, the bookings
  are loaded again and that answer, the newer one, decides. A value with
  a count of zero is never "busy", so the state cannot say that nothing
  waits for a busy server. Not done: the sentence does not change by
  itself when the pause runs out, or when the app sends the cancellations
  on coming back to the foreground and the number stays the same.
- **"Try again" on the note about unsent cancellations, and the list
  follows when one leaves the outbox.** A customer who sees "will be sent
  as soon as you are online again" and knows they are online had nothing to
  press. The note now has the button the other notes have. It sends what
  waits and skips the waiting time like coming back to the app does, under
  the same limit of once a minute, because a tap uses up an attempt like
  any other; the "Try again" of a failed load and of the saved-copy note do
  the same. The list stays on screen and every button is locked for the
  moment, so nothing can be started whose result the answer would undo.
  When the list is a saved copy, only the note about that has the button:
  loading sends the cancellations first anyway, and two buttons with the
  same label would leave the customer guessing. The second half closes what
  the entry above left out. A cancellation leaves the outbox because it was
  sent or because it was given up, and the number cannot tell which. So
  whenever the number goes down, after a tap or while the screen is just
  open, the bookings are loaded again without a progress indicator: a
  booking whose cancellation was given up is back at once, and a saved copy
  is replaced by the real list when the connection has returned. An answer
  that arrives after the customer started something else is dropped.
- **Pulling the list down loads it again, and the list stays.** A list
  that is up to date had nothing to load it again with: "Try again" is
  only there on a saved copy or a failed load, and it empties the screen
  for a progress indicator. A pull does what loading does (the waiting
  cancellations first, also the ones not due yet, then the bookings) with
  the list on screen, and the indicator stays until the answer is there.
  When the request fails nothing changes: the list on screen is better
  than a page that says it could not load. The same rule as for the quiet
  reload holds: an answer that arrives after the customer started
  something else is dropped, and while a cancellation runs a pull shows
  no indicator at all, because nothing would be loaded. The page that
  says "You have no upcoming bookings" can be pulled as well: that is
  where a customer waits for a booking someone else made for them.
  `PageMessage` takes an `onRefresh` for it and then fills the page, so
  the pull works above and below the sentence and not only on it; the
  sentence stays where it was, and a long one still scrolls. The page
  that says the load failed is not pulled: it has "Try again". The
  catalogue is pulled the same way (`CatalogueCubit.refresh`): the
  services stay, the search field does not move, and the new services
  are narrowed by what is in the field when the answer arrives, which
  may be more than was there when the pull began. "No services match"
  and "No services are available right now" can be pulled too. Its
  answer is dropped only when the catalogue was loaded another way
  meanwhile; typing does not drop it. The free times of a service are
  pulled too (`AvailableSlotsCubit.refresh`), where it matters most: a
  time that someone else took goes, one that became free arrives.
  `SlotList` takes an `onRefresh` and then moves under a finger also
  when its times do not fill the page or there are none. A pull on
  current times can come back with the saved copy and its note, when
  the connection went meanwhile. The page that moves a booking is
  pulled as well (`RescheduleBookingCubit.refresh`): the booking is
  read again with its times, so a booking that was cancelled meanwhile
  gets the page that says so, and a note about a move that did not go
  through leaves with the old list. While the move is being sent a
  pull shows no indicator and loads nothing, and an answer that
  arrives after a move began is dropped: the list must not unlock
  under a request that is still out. `SlotList` takes `canRefresh`
  for that; leaving `onRefresh` out during the move would build
  another list, and the customer would be back at its top. A time can
  be tapped while a pull is still out, and its answer then arrives
  under the question "Move the booking to this time?". The question
  stays and keeps the time that was tapped, also when that time has
  left the list: "Move booking" sends it, and the backend says whether
  it is still free, since the list may be a copy.
- **An unsent cancellation survives a restart.** The outbox is kept in a
  file in the app's support directory (one JSON line per cancellation,
  written to a temporary file and renamed, so a crash leaves the old list
  or the new one). `main` opens it before the first frame and hands it to
  the service locator; tests leave it out and get a store in memory. A file
  is enough for a handful of entries, and it keeps a database out of the
  app until bookings themselves are stored on the device.
- **"My bookings" opens without a connection.** Every answer to "which
  bookings?" is kept on the device, and when the backend cannot be reached
  the repository returns that copy with the time of the load. A missing
  connection is a failure only if the bookings were never loaded. The
  screen says "No connection. These are your bookings as of ..." in the
  same neutral colour as the note about unsent cancellations, with a retry
  button; it never shows old data as if it were current.
- **The copy does not contradict what the customer just did.** A booking
  made or moved on this device is written through to the copy, and a
  cancelled one is taken out the moment it is cancelled, sent or not. The
  time shown stays that of the last full load.
- **Still no database, and a different directory.** The plan said a
  database would come with this step. The copy turned out to be one small
  list that is only read and replaced as a whole, so it is one JSON file
  behind a two-method interface (`BookingsCache`); a database earns its
  place when the catalogue and the free times are stored and have to be
  queried. The file lives in the cache directory, not next to the outbox:
  the backend can send the bookings again, so the system may clear them
  when storage runs short, while a cancellation the customer was promised
  must stay. A copy that cannot be read counts as no copy, and a failed
  write is ignored - the copy must never be the reason a screen fails.
  A backend answer that cannot be understood does not replace a good copy.
- **The catalogue opens without a connection, built the same way.** Every
  answer to "which services?" is kept in a second JSON file in the cache
  directory, behind its own two-method interface (`CatalogueCache`), in
  wire format. When the backend cannot be reached the repository returns
  that copy as a `CatalogueSnapshot` with the time of the load; a missing
  connection is a failure only if the catalogue was never loaded. The
  catalogue screen says "No connection. These are the services as of ..."
  above the search field, with a retry button, and the service screen says
  the same about price and duration. Search keeps working on the copy, and
  "My bookings" gets its service names from it.
- **The copy passes through the same code as a fresh answer.** It is parsed
  by the same DTO and filtered and sorted by the same use case, so a
  retired service is hidden offline as well. The snapshot carries `savedAt`
  from the repository through the use cases to the state, and each layer
  only hands it on.
- **A service that is missing from the copy is not called "no longer
  available".** A link can point to a service that was added after the
  last load. Without a connection the app cannot tell that apart from a
  retired one, so the service screen shows "could not be loaded" with a
  retry instead of a statement it cannot back.
- **Two files instead of a database, for now.** The earlier note expected
  a database once the catalogue is stored. It is still one short list that
  is read and replaced as a whole and filtered in memory, so a second file
  is enough. The free times are the first data that would be queried by
  service and by day, and the question comes up again there.
- **The free times open without a connection, and say that they may be
  wrong.** The answer to "which times?" is kept per service in a third JSON
  file (`SlotsCache`), in wire format. Without a connection the repository
  returns the copy of that service as a `SlotsSnapshot` with the time of the
  load, and both lists of times - booking and moving - say "No connection.
  These times were free on ...; some may be taken by now." Unlike a price, a
  free time goes stale by other people's actions, so the note says more than
  a date. A time can still be tapped: the connection may be back a moment
  later, and whether a time is free is decided by the backend when the
  booking is made, with or without a copy.
- **The use case does not know it is reading a copy.** `GetAvailableSlots`
  applies the lead time and the seven-day window to whatever the repository
  returns, so times that have passed since the load drop out of a copy
  without any code for it.
- **The customer's own booking is taken in the copy.** A time booked on
  this device, or the time a booking was moved to, is marked as taken in the
  copy of that service. The time a moved booking gave up stays taken there:
  whether it is free again is for the backend to say.
- **Still no database.** One file holds the times of every service, keyed
  by service id; a write reads it, replaces one service and writes it back,
  and writes wait for each other. That is a week of hourly times for a
  handful of services. Queries by day would be the reason to change it, and
  the screens do not ask for any.
- **One note for everything that comes from the device.** The four "No
  connection" notes and the one about unsent cancellations started as five
  copies of the same box. They are one widget now, `OfflineNote`, in
  `lib/app/widgets/` because both features use it. It takes the finished
  sentence and, if the page can ask the backend again, a callback; a page
  passes `null` to keep the button in place but locked while another request
  runs. The note is a live region, so a screen reader says it once when it
  appears, and its tests cover a 320-wide screen with text at twice the
  size.
- **A problem does not look like a note by its colour alone.** "It is too
  late to cancel" and "that time was just taken" were two private copies of
  a red box, one in each page. They are one widget now, `ProblemNote`, next
  to `OfflineNote`. It has an icon in front of the sentence, so somebody
  who does not see the difference between the two container colours can
  still tell that something went wrong from something that is merely
  saved. The icon is not announced; the sentence is, once, as a live
  region.
- **A damaged outbox file must not lock the customer out, and costs only
  the lines that are damaged.** At first a file that could not be read was
  moved aside whole and a new one started, so one half-written line took
  every unsent cancellation with it. Now the start asks the store to
  recover (`FileOutboxStore.recover()`, write_outbox 0.8.0): the file as
  it was is copied aside, the cancellations that can be read stay and are
  sent, and `main` writes one line to the log with the numbers. The
  cancellations in the lost lines are gone, so their bookings are listed
  again and can be cancelled once more; the alternative would be a list of
  bookings that never loads. A file that is in order is not touched.
  Without a usable directory the app falls back to memory for that run.
- **The sample backend never hands out a booking id twice,** not even
  across restarts: the ids carry a part that changes with every start.
  Otherwise a cancellation kept from the last run could match a booking
  made in this one. A real backend gives that guarantee anyway; a stand-in
  has to give it too once something on the device outlives the process.
- **Moving a booking is one request, not "cancel, then book".** The
  repository has a `reschedule` of its own, and the data source moves the
  booking in one step or not at all. With two requests the customer could
  lose the old time and then find the new one taken; this way a failed move
  always leaves the booking as it was. The booking keeps its id.
- **Moving follows the cancellation rule.** `RescheduleBooking` refuses a
  booking that starts in less than two hours, with the same constant as
  `CancelBooking`, so "move it to next week" is not a way around the
  cancellation notice. The new time needs the same 30 minutes of lead time
  as a fresh booking. Both checks run before any request goes out.
- **The reschedule location carries only the booking id.** The screen loads
  the booking and the free times of its service itself, so it works as a
  link (from a reminder, say) and never shows a time that travelled in a
  URL and went stale. A booking that was cancelled, has started or never
  existed gets one message and a way to "My bookings".
- **"Move" hands on the id of the booking, nothing else.** The page of
  "My bookings" reported the whole booking of the row, and the router took
  its id. The row can hold a time the booking no longer has (moved on
  another device, the list not loaded since), so the callback is now a
  `ValueChanged<String>`: a start that may be out of date cannot be read by
  whoever opens the next screen. The screen that moves the booking loads it
  by that id, as it does for a link.
- **Each way a move can fail has its own outcome.** A time that was just
  taken leaves the list and the customer picks another; "too late" explains
  the rule; a booking that is gone ends the screen; anything else keeps the
  list for another try. The list of times is one widget shared with the
  booking flow, and it is locked while a move is running.
- **Prices are integers in the smallest currency unit.** No floating-point
  rounding in calculations; formatting happens at the edge.
- **Generated localisation code is not checked in.** `flutter pub get`
  writes it, so the ARB files stay the single source and no pull request
  carries generated diffs. A test compares the keys of both ARB files,
  because gen-l10n only warns about a missing translation and would ship
  the English text.
- **English is the fallback language, set explicitly.** Flutter falls back to
  the first supported locale and the generated list is alphabetical, which
  would have given German to every other language. A test with a French
  device locale covers it.
- **CI pins the Flutter version and enforces the lockfile**, so a green build
  means the same thing on every machine.
- **The outbox package is taken as it is released, and only what the app
  needs of it is used.** The app is on write_outbox 0.10.1 (from 0.8.0).
  What it takes from the newer versions are the fixes: the outbox reads the
  file of unsent cancellations only once every save and removal handed to
  it is done. What it leaves unused is listed here so that nobody looks for
  it: a time budget for a flush (there is no background task), a flush of
  one booking's lane (no "try again" next to a row), `removeAll` (no
  sign-out) and `SendResult.discardLane` (one cancellation per lane). The
  tests of the app ran unchanged against the new version.

## Licence

[MIT](LICENSE)
