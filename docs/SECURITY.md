# MyBudget 1.1.0 Android storage and recovery

This is a development build. Use only synthetic records in QA. The existing non-Android storage flow has not been migrated.

## On this phone

Android Keystore protects a random 32-byte Hive key using AES-GCM. The wrapped key lives in noBackupFilesDir. Android backup is disabled and extraction rules exclude private app data. Verify behavior on actual devices before making store claims.

Existing Hive adapter IDs and box names remain unchanged. The Android data directory contains a marker called active.v1 pointing to an encrypted generation. The app copies the old data, closes and reopens the new boxes, compares rows, currency settings, custom categories and receipt bytes, then atomically replaces the marker. An interrupted staging operation leaves the prior generation or legacy source available. Missing markers with encrypted files and no legacy database stop startup. A failed cleanup is retried at startup. File removal does not guarantee secure erasure on flash storage.

HiveAesCipher protects values. Hive record keys, lengths and file metadata can remain visible. The key check detects a mismatched database key. It does not authenticate every local record. Screen lock gates the Android interface with the device credential. The device key is separate from screen lock. Anyone who knows the device credential can unlock MyBudget. Android screenshots and task previews are restricted. A removed screen lock may need to be configured again.

Receipts use an encrypted lazy Hive box. Missing legacy files display an unavailable message. Newly picked private cache copies are removed after storage, and accessible historical picker copies after migration. Gallery originals remain under user control. Unreferenced encrypted receipt entries are pruned at startup. CSV and PDF are generated for local viewing only. Copies shared with other apps by earlier releases cannot be recalled.

## Encrypted backup

Settings → Security & backups saves encrypted restore points inside Android noBackupFilesDir. Manage local backups lets users verify, restore or delete local copies. Losing the phone, uninstalling or clearing storage also loses every local backup. Keep your password safe.

## Optional user-selected storage

**Save full budget backup** creates a new encrypted snapshot of all currencies, transactions, categories, currency settings, notes and available receipt files. **Copy a local backup file** verifies the existing password and exports the selected encrypted snapshot unchanged. **Restore from storage** opens one file, checks its password and integrity, and requests confirmation before replacing local data. Device credentials, app lock, local restore history and theme stay on the original device.

MyBudget uses Android ACTION_CREATE_DOCUMENT and ACTION_OPEN_DOCUMENT. Users choose the provider, account and folder each time. Google Drive, OneDrive and other providers depend on their installed clients and document support. MyBudget stores no provider tokens or persistent URI grants. File names, sizes and timestamps can be visible to the provider. Writing a file does not guarantee remote sync. Verify availability in the provider before uninstalling or changing phones. Provider-managed copies must be deleted separately. There is no background sync or automatic remote backup.

The v1 .mbak file uses a five-byte MBAK/version header, 16 random salt bytes, a 12-byte nonce, ciphertext and a 16-byte authentication tag. PBKDF2-HMAC-SHA256 with 600,000 iterations derives a 256-bit key from the password. AES-GCM authenticates the header and encrypted payload. The app requests at least 12 characters. Choose a long unique password. Backup files contain transactions, notes, receipt images, custom categories and currency preferences. Theme and device lock preferences stay local.

The current in-memory implementation limits output to 24 MiB and raw receipt data to 15 MiB. It rejects oversized exports instead of silently omitting receipts. A wrong password or failed verification must leave existing data unchanged. Make a local backup before replacing records. Restore replaces all currencies together after preview and confirmation.

## Before Play submission

- Test a signed upgrade from a populated 1.0.2 installation with attachments, missing picker files, legacy records, custom currencies, notes and interrupted currency correction. Preserve the original install and use synthetic fixtures.
- Interrupt staging with process death or low storage. Reopen, verify original data and confirm no partial generation becomes active. Confirm cleanup of legacy files and picker caches.
- Enable and disable app lock, cancel authentication, switch apps, rotate, restart, change the device credential and try Android file and image pickers. Verify accessibility and task previews.
- Save a private restore point, restart the app, cancel and retry restore. Verify deletion. Verify local actions do not open a picker. Separately test export, cancellation, offline provider errors and replacement-phone restore with Drive and OneDrive. Test correct, wrong and international passwords, truncated files, tampering, invalid records and over-limit files. Compare restored data and images after restart. Check older Android 24/25 fallback performance.
- Review encryption implementation, platform backup exclusions, privacy policy and Play Data safety disclosures. Test larger datasets before expanding the backup size limits.

For an isolated Android debug install set the PowerShell environment variable MYBUDGET_QA to 1 before building with flutter build apk --debug. The QA application ID ends in .qa. The release build keeps com.mybudget.tracker. Use the normal lib/main.dart entry point.

References include [Android Keystore](https://developer.android.com/privacy-and-security/keystore), [Android cryptography guidance](https://developer.android.com/privacy-and-security/cryptography) and [OWASP password storage guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html).
