# Android backup policy

WASEL stores personal contact records and related media locally and provides its own password-protected AES-256-GCM backup flow. Android's automatic cloud backup and device-to-device extraction are therefore disabled for the application data to avoid creating an additional platform-managed copy outside that explicit encrypted-backup flow.

The Android manifest sets `android:allowBackup="false"` and `android:fullBackupContent="false"` for legacy backup behavior. On Android 12 and newer, `@xml/data_extraction_rules` explicitly excludes the app's root, files, databases, preferences, and external app-specific files from both cloud backup and device transfer.

This is a defense-in-depth policy, not a substitute for device testing. Validate on supported Android API levels and OEM devices, including upgrade/install behavior and the app's explicit backup/restore UX. Users must keep a separate copy of their password-protected WASEL backups; disabling Android backup means OS-managed restoration is not available.
