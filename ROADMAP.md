# MyBudget development roadmap

## Product commitments

- Keep transactions, receipts, settings and analysis on the device. Core features work offline without registration, telemetry or a developer backend.
- Only transfer data when the user explicitly exports it or enables backups to a destination they own. Show the account, destination, schedule and last result. Allow disconnect and cancellation.
- Encrypt backups locally before upload. A user-held recovery secret must work on a replacement phone. Explain the consequences of losing it. Verify restores before replacing local data.
- Audit platform automatic backups and third-party SDK network activity before making privacy claims. Never use real financial data in tests.

## Release sequence

| Version | Scope | Acceptance criteria |
| --- | --- | --- |
| 1.0.1 | Offline currency search, custom codes, formatting and report corrections | Upgrade a populated v1.0.0 database, restart, switch currencies and verify totals, exports and original amounts |
| 1.1.0 | Local database and receipt encryption, app lock, encrypted file backups | Test interrupted migrations, wrong passwords, corrupted backups and restore on another device |
| 1.2.0 | Optional personal Google Drive backups | Explicit sign-in only for backup, scheduled retries, retention, disconnect and recovery without a MyBudget server |
| 1.3.0 | Dashboard, monthly and category budgets, local alerts | Distinguish net income from remaining budget and test month boundaries |
| 1.4.0 | Accounts, transfers and recurring payments | Exclude transfers from spending and prevent duplicate occurrences |
| 1.5.0 | Savings goals and regional languages | Test progress, localized input, accessibility and right-to-left layouts |
| 1.6.0 | Offline receipt recognition and spending insights | Verify airplane-mode operation and require confirmation before recording transactions |

## 1.0.1 rollout

Older records lack currency metadata. Freeze the prior saved symbol as their default code, falling back to INR for existing records. Individual corrections are manual. Never infer exchange rates. Reports use the selected currency only. Check category deletion across all currencies.

Before rollout, verify the Play build number, test a signed upgrade with synthetic records on Android, check CSV and multipage PDF sharing, and stage the release. Keep the existing Hive identifiers. Plan a separately tested migration from double amounts to fixed precision before adding account transfers.
