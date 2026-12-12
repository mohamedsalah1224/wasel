# WASEL Architecture Overview

## Goals

WASEL is an offline-first, person-centered archive. A contact has a stable application-generated ID; phone numbers are related records and are never primary identifiers.

## Architectural boundaries

```text
lib/
  app/                         # App composition and navigation
  core/                        # Cross-feature infrastructure
    localization/
    settings/
    theme/
  features/
    contacts/
      domain/                  # Entities and repository contracts
      data/                    # Local persistence and mappers
      presentation/            # Screens and UI state
    media/
    documents/
    call_records/
    locations/
    timeline/
    backup/
```

## Dependency direction

- Presentation depends on domain contracts.
- Data implements domain repository contracts.
- Domain does not depend on Flutter widgets, SQLite, Android APIs, or cloud SDKs.
- Android-specific capabilities are isolated behind platform adapters and explicit interfaces.
- Cross-feature communication uses stable domain IDs and application-level use cases, not direct widget-to-widget calls.

## State management and dependency injection

- Provider is the default state-management approach.
- Prefer ChangeNotifier only for UI state that needs notification.
- Prefer Selector for narrow rebuild scopes.
- Dependencies are passed through constructors and composition roots; do not introduce a service locator by default.

## Data principles

- Generate UUIDs for contacts and other first-class records.
- Store multiple phone numbers as child records with their own IDs.
- Keep original phone-number input and normalized search form separately.
- Use UTC timestamps for persisted event times; localize only at presentation boundaries.
- Use transactions for operations that must update a contact and its phone numbers atomically.
- Model archive/restore separately from permanent deletion.

## Platform and privacy principles

- Request permissions only at the point of use and explain the purpose.
- Never bypass Android privacy indicators or platform restrictions.
- Call-recording availability must be detected and reported honestly per device and OS version.
- Encrypt sensitive local data and backups; design key recovery before implementing cross-device restore.
- Never log personal records, phone numbers, media paths, or encryption material.

## Delivery strategy

Independent workstreams may be developed on separate branches when their contracts are stable. Integration happens through reviewed pull requests into main; no workstream should silently change another workstream's public interfaces.
