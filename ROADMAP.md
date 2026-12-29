# MyBudget development roadmap

## Product commitments

- Keep transactions, receipts, settings and analysis on the device. Core features work offline without registration, telemetry or a developer backend.
- Keep data local by default. Only allow financial data to leave as a password-encrypted backup explicitly saved to user-selected storage. No report sharing, automatic uploads, telemetry or background sync.
- Keep local restore points private. Verify backups before replacement. Explain that local copies are lost on uninstall and external copies require the original password.
- Audit platform automatic backups and third-party SDK network activity before making privacy claims. Never use real financial data in tests.

## Release sequence

| Version | Scope | Acceptance criteria |
| --- | --- | --- |
| 1.0.1 | Offline currency search, custom codes, formatting and report corrections | Upgrade a populated v1.0.0 database, restart, switch currencies and verify totals, exports and original amounts |
| 1.0.2 | Currency relabeling and manual conversion | Verify mixed currencies, precision, previews, interrupted updates and exports on a populated 1.0.1 upgrade |
| 1.1.0 | Local database and receipt encryption, app lock, encrypted local and user-selected file backups | Test interrupted migrations, wrong passwords, corrupted backups and same-device and replacement-phone restore |
| 1.2.0 | Direct account synchronization deferred | Requires an approved user-account backend, explicit consent, account isolation and a tested recovery design |
| 1.3.0 | Dashboard, monthly and category budgets, local alerts | Distinguish net income from remaining budget and test month boundaries |
| 1.4.0 | Accounts, transfers and recurring payments | Exclude transfers from spending and prevent duplicate occurrences |
| 1.5.0 | Savings goals and regional languages | Test progress, localized input, accessibility and right-to-left layouts |
| 1.6.0 | Offline receipt recognition and spending insights | Verify airplane-mode operation and require confirmation before recording transactions |

## 1.1.0 Android development

See [the 1.1.0 test checklist](docs/SECURITY.md). Release requires a signed upgrade rehearsal, Android lock checks and local restore testing. Confirm the final release has no internet permission and only explicit encrypted backup output. Test Google Drive and OneDrive in the Android file picker.

## 1.0.1 rollout (released)

Older records lack currency metadata. Freeze the prior saved symbol as their default code, falling back to INR for existing records. Version 1.0.2 adds optional bulk corrections with confirmation. Never infer exchange rates. Reports use the selected currency only. Check category deletion across all currencies.

Before rollout, verify the Play build number, test a signed upgrade with synthetic records on Android, check CSV and multipage PDF previews, and stage the release. Keep the existing Hive identifiers. Plan a separately tested migration from double amounts to fixed precision before adding account transfers.
