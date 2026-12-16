# WASEL

**WASEL** is an offline-first, person-centered personal archive built with Flutter. It keeps contacts and their related records together on the device.

## Current implementation

The repository currently includes:

- Contact profiles with stable IDs and multiple phone numbers.
- Contact archive and restore workflows.
- Contact tags and tag assignments.
- Contact media metadata and app-managed local media storage.
- Call-record entities, SQLite persistence and contact-level call-record presentation.
- Contact notes and a contact activity timeline.
- SQLite database backup and restore.
- Full backup orchestration for database rows and managed media.
- Password-protected full backups using AES-256-GCM and PBKDF2-HMAC-SHA256.
- Arabic/English localization foundation, RTL/LTR support, and light/dark themes.

This list describes code present in the repository. It does **not** mean every workflow has been validated on every supported physical device or is ready for public release.

## Architecture and product principles

- **Offline first:** core records are stored locally in SQLite.
- **Person centered:** related records use stable contact IDs; phone numbers are not person identifiers.
- **Privacy first:** permissions should be requested at the point of use and explained.
- **Honest platform capability:** call-log access and any recording-related capability depend on Android/iOS policies, OS versions, device manufacturers, permissions and applicable law. The app must not bypass platform protections or privacy indicators.
- **Recoverable data:** backup and restore paths validate input and aim to avoid partial restores.
- **Layered design:** presentation, domain contracts and data implementations are kept separate; Provider and constructor injection are the preferred composition patterns.

See [the architecture overview](docs/architecture/overview.md) for dependency boundaries and data principles.

## Repository layout

```
lib/
  app/                         # Application composition and navigation
  core/
    backup/                    # Encrypted and full-backup orchestration
    database/                  # SQLite database and database backup
    localization/
    settings/
    theme/
  features/
    call_records/               # Call-record model, repository and UI
    contacts/                   # Contacts, phones, tags and media
    dashboard/
    notes/
    settings/                   # Backup and restore UI
    timeline/
android/                        # Native Android runner and Gradle build
test/                           # Unit, repository, backup and widget tests
docs/                           # Architecture and project documentation
```

## Development setup

1. Install Flutter and Dart. CI currently pins Flutter **3.24.5** and Java **17** for Android builds.
2. Install dependencies:

   ```bash
   flutter pub get
   ```

3. Run analysis and automated tests:

   ```bash
   flutter analyze
   flutter test --reporter expanded
   ```

4. Build a debug Android APK:

   ```bash
   flutter build apk --debug
   ```

## Android platform and CI

- Android native project files are present under `android/`.
- Initial Android application ID: `com.wasel.app`. Confirm this before the first Google Play publication; changing it after publication creates a different app identity.
- The **Android platform bootstrap and build** workflow builds a debug APK and uploads `wasel-android-debug-apk` as a 14-day Actions artifact.
- When all upload-signing secrets are configured, the workflow also builds a signed release Android App Bundle (AAB) and uploads `wasel-android-release-aab`.
- Release signing uses these GitHub Actions secrets: `WASEL_UPLOAD_KEYSTORE_BASE64`, `WASEL_UPLOAD_STORE_PASSWORD`, `WASEL_UPLOAD_KEY_ALIAS`, and `WASEL_UPLOAD_KEY_PASSWORD`. Never commit the keystore or signing credentials.
- Android's platform-managed backup/device-transfer is disabled for private app data; WASEL's explicit password-protected backup remains the supported backup path. See [Android backup policy](docs/android-backup-policy.md).

A successful CI build does not prove installation or correct behavior on physical devices. Before public release, complete the [Android release validation checklist](docs/android-release-validation.md), including physical-device smoke tests, permission review, signing configuration, Play policy/Data safety review, Arabic RTL/English LTR QA, and upgrade testing.

## Backup format and recovery

- Standard backup contains a database export and managed media files.
- Encrypted backup protects its files and manifest with authenticated AES-256-GCM encryption.
- The current encrypted envelope uses PBKDF2-HMAC-SHA256 with 210,000 iterations.
- The passphrase is not stored in the backup. If it is lost, the encrypted backup cannot be recovered.
- Keep an additional copy of important backups in a secure location. Do not store the only backup on the same device.

## Known validation boundaries

Before a public release, validate at minimum:

- Backup and restore with large media libraries, low free storage, interrupted operations and older backup fixtures.
- Android permission behavior and actual call-log availability on supported devices.
- Media picker, file-provider, scoped-storage and app-lifecycle behavior on physical devices.
- RTL/LTR layout, accessibility, localization completeness and small-screen behavior.
- Database migration and restore behavior against representative real-world datasets.
- Release builds, signing, privacy disclosures and store policy compliance.

Cloud synchronization, server-side accounts and cross-device sync are not claimed as implemented by this repository.

## Security

Never commit API keys, signing keys, personal records, backup passphrases, encryption keys or production credentials. Do not log personal records, phone numbers, media paths or encryption material.
