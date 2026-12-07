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
| Android and iOS projects with matching flavours | next |
| Routing, dependency injection, feature layers | planned |
| Auth, services catalogue, booking flow | planned |
| Offline-first storage and sync | planned |
| English / German localisation, accessibility pass | planned |

## Run it

Requires Flutter 3.50 or newer.

```sh
flutter pub get
flutter test
```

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
  main.dart            entry point: reads AppConfig, starts the app
  app/
    app.dart           root widget, flavour banner
    config/            AppConfig and Flavor
    theme/             light and dark themes
  features/
    home/presentation  placeholder landing screen
test/                  mirrors lib/
config/                one JSON file per environment
```

Features are grouped feature-first; each one will get `domain`, `data` and
`presentation` layers as it is built.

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
- **CI pins the Flutter version and enforces the lockfile**, so a green build
  means the same thing on every machine.

## Licence

[MIT](LICENSE)
