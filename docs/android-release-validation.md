# Android release validation checklist

This checklist is the release gate for the Android application. A successful Dart test run or debug APK build is necessary, but does not establish physical-device or Google Play readiness.

## Platform identity and build

- [ ] Confirm the permanent Android application ID before the first Play Console upload. The initial generated runner uses `com.wasel.app`; changing it after publication creates a different Android application.
- [ ] Confirm the display name, launcher icon, adaptive icon and splash screen.
- [ ] Set the minimum supported Android SDK based on the actual device support policy and plugin requirements.
- [ ] Build and install a debug APK on a clean emulator and at least one physical device.
- [ ] Produce a release AAB using a private upload key stored only in protected CI secrets.
- [ ] Verify signing certificate fingerprints and retain the upload key securely outside the repository.
- [ ] Confirm version name/code and document the release increment procedure.

## Storage and document handling

- [ ] Verify app-private media storage survives process death and device restart.
- [ ] Verify import/export through Android Storage Access Framework document providers.
- [ ] Test cancellation, revoked URI access, missing source files, duplicate names and unsupported file types.
- [ ] Test low-storage behavior and interrupted copy, encryption, backup and restore operations.
- [ ] Confirm restore cleanup never deletes files outside the canonical app-managed media directory.
- [ ] Test large files and empty files on a physical device, not only in host-side unit tests.

## Lifecycle and data integrity

- [ ] Force-stop the app during media copy, deletion, encryption and restore; verify startup recovery.
- [ ] Exercise database migrations from every supported released schema version with representative fixtures.
- [ ] Verify backup compatibility across app upgrades and failed restore rollback.
- [ ] Test app backgrounding, process recreation and device reboot during long-running operations.

## Privacy and Google Play policy

- [ ] Review every Android permission generated or added to the manifest; remove permissions that are not required by implemented features.
- [ ] Request runtime permissions only at the point of use with a clear explanation.
- [ ] Do not assume call-log access or call recording is permitted; verify current Google Play policy and applicable law before implementing or declaring those capabilities.
- [ ] Complete the Data safety form, privacy policy, store listing and content rating accurately.
- [ ] Verify backup files and personal records are not written to logs or analytics.

## Release evidence

- [ ] Archive CI run links, APK/AAB hashes, test results and signing certificate fingerprints for each release.
- [ ] Complete a manual regression pass for Arabic RTL and English LTR layouts on supported screen sizes.
- [ ] Test upgrade installation over the previous release without uninstalling or clearing app data.
