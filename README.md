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
| Auth, catalogue search and paging, booking flow | planned |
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
  main.dart            composition root: config, dependencies, runApp
  app/                 root widget, AppConfig and Flavor, themes
    router/            route locations and the go_router configuration
  core/
    di/                service locator (get_it)
  features/
    catalogue/
      domain/          Service entity, repository contract, use cases
      data/            DTO, data source, repository implementation
      presentation/    cubits and pages for the catalogue and service details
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

The catalogue currently reads from an in-memory data source with the same
shape the API will return; replacing it is one line in the service locator.

## Navigation

| Location | Screen |
| --- | --- |
| `/` | Services catalogue |
| `/services/:serviceId` | Details of one service |
| anything else | "Page not found" with a way back to the catalogue |

Locations are built in [`app_routes.dart`](lib/app/router/app_routes.dart) and
wired to pages in [`app_router.dart`](lib/app/router/app_router.dart). A link
to a service that no longer exists opens the details screen in its "no longer
available" state instead of failing.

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
- **Prices are integers in the smallest currency unit.** No floating-point
  rounding in calculations; formatting happens at the edge.
- **CI pins the Flutter version and enforces the lockfile**, so a green build
  means the same thing on every machine.

## Licence

[MIT](LICENSE)
