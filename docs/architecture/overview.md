# WASEL Architecture Overview

## Goals

WASEL is an offline-first, person-centered archive. A contact has a stable application-generated ID; phone numbers are related records and are never primary identifiers.

## Current repository boundaries

The code currently follows this structure:

```
lib/
  app/                         # App composition and navigation
  core/
    backup/                    # Database + media backup orchestration and encryption
    database/                  # SQLite connection, schema and migrations
    localization/
    settings/
    theme/
  features/
    contacts/
      domain/                  # Contact, phone, tag and media entities/contracts
      data/                    # SQLite repositories and app-managed media storage
      presentation/            # Contact, archive, tag and media UI
    call_records/
      domain/
      data/
      presentation/
    notes/
      domain/
      data/
      presentation/
    timeline/
      domain/
      data/
      presentation/
    dashboard/
    settings/                  # Backup/restore presentation
```

Media and GPS metadata are currently modeled within the contacts feature (including media metadata); separate top-level `media/`, `documents/` and `locations/` feature modules are not present. This document describes the actual repository layout rather than implying those modules already exist.

## Dependency direction

- Presentation depends on domain contracts.
- Data implements domain repository contracts.
- Domain should not depend on Flutter widgets, SQLite, Android APIs, or cloud SDKs.
- Platform-specific capabilities belong behind explicit adapters and interfaces.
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
- Use SQLite transactions for operations that must update a contact and its phone numbers atomically.
- Model archive/restore separately from permanent deletion.
- Treat filesystem operations and database operations as a coordinated workflow; clean up newly created media if a restore fails.

## Backup and recovery

- Standard full backup coordinates the database export and managed media files.
- Encrypted full backup encrypts each payload and the manifest with authenticated AES-256-GCM.
- The current encrypted file envelope uses PBKDF2-HMAC-SHA256 with 210,000 iterations.
- Never store a backup passphrase in the backup itself. The user must retain it independently.
- Restore must validate the encrypted manifest and media/database correspondence before committing database changes.
- Large-file streaming, interrupted-operation recovery and low-storage behavior remain validation/engineering work; do not claim these as complete until implemented and tested.

## Platform and privacy principles

- Request permissions only at the point of use and explain the purpose.
- Never bypass Android privacy indicators or platform restrictions.
- Call-log availability depends on OS version, manufacturer, permissions and applicable policy; report capability honestly.
- Never log personal records, phone numbers, media paths or encryption material.
- Do not claim cloud synchronization or cross-device sync as implemented unless the corresponding service and tests exist.

## Delivery strategy

Independent workstreams may be developed on separate branches when their contracts are stable. Integrate through reviewed pull requests into main. CI analysis and automated tests are necessary gates, but they do not replace physical-device validation, migration fixtures, storage-pressure tests or release checks.

The current repository does not include native Flutter runner directories (for example, `android/` or `ios/`). Platform scaffolding, application identifiers, permission declarations, signing configuration and platform-specific build validation remain prerequisites before device or store release. The current CI workflow does not produce APK or IPA artifacts.
