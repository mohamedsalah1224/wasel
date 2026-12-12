# WASEL

**WASEL** is an offline-first personal archive that organizes people, call records, media, documents, notes and location context in one place.

> Foundation status: initial Flutter application shell. Persistence, contact management, media capture, call-record import/integration and cloud backup are planned phases—not implemented yet.

## Product principles

- **Privacy first:** user-controlled local data and explicit permissions.
- **Offline first:** core workflows should remain useful without a network connection.
- **Person-centered:** records belong to a stable person profile, not directly to a phone number.
- **Honest device capability:** call-recording availability depends on Android version, manufacturer and applicable law. WASEL will not hide recording indicators or bypass platform protections.
- **Recoverable data:** backups, integrity checks and restore flows must be designed together.

## Foundation stack

- Flutter / Dart
- Provider for app-level settings and state
- Material 3 design system
- Arabic (RTL) and English (LTR) localization foundation
- Light and dark themes
- GoRouter dependency reserved for feature navigation

## Repository structure

```
lib/
  app/                 # Application composition
  core/
    localization/      # Locale support and translated strings
    settings/          # App preferences
    theme/             # Brand tokens and Material themes
  features/
    dashboard/
      presentation/    # Initial dashboard shell
test/                  # Automated widget tests
```

## Getting started

1. Install the Flutter SDK (Dart 3.3 or newer).
2. Fetch packages:

   ```bash
   flutter pub get
   ```

3. Run static analysis and tests:

   ```bash
   flutter analyze
   flutter test
   ```

4. Launch on a connected device or emulator:

   ```bash
   flutter run
   ```

## Planned delivery phases

1. Foundation and design system
2. Contacts and person profiles
3. Media, documents and GPS metadata
4. Lawful call-record discovery/import and supported integrations
5. Encrypted backup, synchronization and restore
6. Security, accessibility, performance and release readiness

## Security note

Never commit API keys, signing keys, personal records, backup encryption keys or production credentials. Use local environment configuration and platform secure storage for secrets.
