# MyBudget developer guide

[Project home](../README.md) · [Android publishing](ANDROID_PUBLISH.md) · [Roadmap](../ROADMAP.md)

This guide describes the **1.1.0+4 Android development tree**. MyBudget is a Flutter ledger for manual income and expense entry, local reporting and local restore points. Android is the published platform. The [roadmap](../ROADMAP.md) separates planned capabilities such as budgets from the current implementation.

## Start here

Use PowerShell from the project root. On a new machine install Flutter with Dart, Android Studio, Android SDK platform 36, command-line tools, platform tools and a compatible JDK. The reference checkout uses Flutter 3.35.1 and Dart 3.9.0. The Dart constraint alone does not guarantee compatibility with older Flutter widget APIs.

```powershell
Set-Location C:\localrepo\mybudget
flutter --version
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter devices
```

Resolve SDK or license errors reported by Doctor before running Android. The current Gradle script reads four non-null signing values during project configuration, even for debug builds. See [signing setup](ANDROID_PUBLISH.md#3-configure-signing). A developer without upload credentials can use a separate local development keystore in that configuration for local work only. Never publish with it.

Start an empty Android virtual device in Android Studio Device Manager. Run `flutter run -d emulator-5554`, substituting its actual ID. The debug app shares the production package ID. If a Play installation already exists, use another emulator to avoid a signature conflict or loss of local records. The data directory belongs to that installation.

## Runtime and navigation

```mermaid
flowchart TD
  A[main] --> B[Hive adapters and boxes]
  B --> C[CategoryService and Money initialization]
  C --> D[MyApp]
  D --> H[Home]
  D --> R[Analytics]
  D --> S[Settings]
  H --> F[Form and details]
  H --> X[Comparison and export]
  H --> G[Category management and About]
  S --> P[Currency picker]
  F --> L[(expensesBox)]
  L --> V[LocalStorageService currency filter]
  V --> H
  V --> R
  V --> X
```

1. [main.dart](../lib/main.dart) initializes Flutter bindings and Hive, registers both adapters, opens `expensesBox`, initializes categories and loads currency state before `runApp`.
2. `MyApp` owns the selected bottom tab, scaffold key and theme/currency notifiers. Its `ValueListenableBuilder` rebuilds the Material app for theme changes. Tabs select a page by index. Secondary routes use `Navigator` and `MaterialPageRoute`.
3. Home subscribes to currency changes and reloads its list. Other reports read snapshots when built or initialized. Hive writes alone do not refresh every widget. When adding a route, update its caller on return or subscribe and dispose listeners explicitly.
4. Settings writes the theme preference. The root starts with the system theme and the drawer creates a separate theme notifier. Test the drawer and tab independently before assuming that theme changes persist across launches.

## Source map

Each row links to the implementation. The app uses stateful widgets, static services and direct Hive object methods.

| File | Responsibility and boundaries |
| --- | --- |
| [home_page.dart](../lib/pages/home_page.dart) | Sorts active-currency records newest first. Shows all dates in the list and current calendar month income less expenses in the summary. Opens drawer destinations and handles create, edit and delete callbacks. |
| [expense_form.dart](../lib/pages/expense_form.dart) | Validates a title and positive amount. Captures type, category, date, notes and optional gallery image. A new record returns to Home for insertion. An edit updates the Hive object and saves it. |
| [expense_details.dart](../lib/pages/expense_details.dart) | Shows a saved transaction, opens edit and confirms deletion before calling the parent. Home's list delete icon deletes directly. |
| [analytics_page.dart](../lib/pages/analytics_page.dart) | Filters by type and local calendar date, groups by category and renders pie charts, legends and totals. Supports today, Monday–Sunday, this month, this year and inclusive custom dates. |
| [compare_months_page.dart](../lib/pages/compare_months_page.dart) | Uses spending only. Groups by category and year-month across selected months. Missing combinations display zero. |
| [export_page.dart](../lib/pages/export_page.dart) | Filters active-currency records by month and category, previews the selection, renders CSV or multipage PDF inside MyBudget. |
| [manage_categories.dart](../lib/pages/manage_categories.dart) | Manages custom categories. Checks references across all currencies before deletion. Default categories are built in. |
| [settings_page.dart](../lib/pages/settings_page.dart) | Theme switch, currency selection, email support and confirmed clearing of the transaction box. Clearing affects every currency. |
| [currency_picker.dart](../lib/pages/currency_picker.dart) | Offline country, code, name and symbol search. Returns a selected code or a new three-letter code to Settings. |
| [about_page.dart](../lib/pages/about_page.dart) | Product description and manually maintained display version. Update alongside the package version. |

### Shared UI

| Component | Contract |
| --- | --- |
| [category_dropdown.dart](../lib/shared_widgets/category_dropdown.dart) | Reads categories, supports inline creation and reports selection to its caller. |
| [confirmation_dialog.dart](../lib/shared_widgets/confirmation_dialog.dart) | Wait for an explicit true result before a destructive action. |
| [currency_text.dart](../lib/shared_widgets/currency_text.dart) | Delegates display to `Money.format`. The optional `currencySymbol` argument carries a code. |
| [custom_text_field.dart](../lib/shared_widgets/custom_text_field.dart) | Labeled input with caller-owned controller, icon, keyboard type and line count. |
| [date_picker_field.dart](../lib/shared_widgets/date_picker_field.dart) | Read-only date input with a picker and change callback. |
| [empty_state_widget.dart](../lib/shared_widgets/empty_state_widget.dart) | Placeholder for empty results. |
| [expense_list_item.dart](../lib/shared_widgets/expense_list_item.dart) | Reusable transaction row. Home also builds its own list tiles. |
| [loading_spinner.dart](../lib/shared_widgets/loading_spinner.dart) | Reusable progress indicator. |
| [primary_button.dart](../lib/shared_widgets/primary_button.dart) | Shared action button with optional icon and color. |
| [snackbar_helper.dart](../lib/shared_widgets/snackbar_helper.dart) | Success and error notifications using a scaffold messenger. |

## Storage and compatibility

[expense.dart](../lib/models/expense.dart) defines the Hive schema. [expense.g.dart](../lib/models/expense.g.dart) implements the adapters. `Expense` is type ID 0. `ExpenseType` is type ID 1, with income at 0 and expense at 1. Both types of transaction use the same box. A positive amount gets its economic meaning from the type.

| Hive field | Dart value | Meaning |
| --- | --- | --- |
| 0 | `String title` | User-entered label |
| 1 | `double amount` | Positive monetary value. Floating point arithmetic can introduce rounding differences. |
| 2 | `DateTime date` | Selected local date combined with time during submission |
| 3 | `String category` | Category name, with no separate ID |
| 4 | `ExpenseType type` | Income or expense |
| 5 | `String notes` | Optional text represented by an empty string when absent |
| 6 | `String? attachmentPath` | File path only. Availability depends on the underlying file. |
| 7 | `String? currencyCode` | Added in 1.0.1. Missing on legacy rows. |

[local_storage_service.dart](../lib/services/local_storage_service.dart) contains two services.

- `LocalStorageService` inserts into `expensesBox`. `getExpenses()` filters by effective code. `spending()` additionally restricts results to expenses. Use `allCurrencies: true` only for cross-currency operations such as category references. Never add amounts across currencies.
- `CategoryService` combines built-in defaults with a string list at `categoriesBox/categories`. A future category rename must account for historical records storing names directly.

**Schema changes** require new, unused field IDs and backward-compatible reads. Preserve adapter IDs and enum ordinals. For generator changes run `dart run build_runner build` from a clean working tree, review the adapter diff and test reopening an older database. Avoid deleting conflicting files without reviewing them. Retain a synthetic fixture for every shipped schema.

### Currency lifecycle

[money.dart](../lib/services/money.dart) handles preferences, precision, parsing and formatting. [currency_catalog.dart](../lib/services/currency_catalog.dart) contains offline English currency names, region mappings and region names.

1. On first initialization, read the legacy SharedPreferences `currency` symbol. Recognized symbols map to INR, USD, EUR, GBP, JPY or RUB. With no recognized symbol, existing records default to INR. A new installation uses its device region with INR as fallback.
2. Store this once in `moneySettings/original`. The effective code is `record.currencyCode ?? Money.original`. Initialization leaves existing rows unchanged. Old data cannot reveal a user's historical currency changes.
3. `moneySettings/active` selects the current view and new-entry currency. `moneySettings/custom` stores custom codes. Switching views leaves amounts untouched. To correct one record, edit its code and switch to the destination currency to find it.
4. `Money.parse` accepts positive finite values, normalizes locale digits and the locale decimal separator, and enforces currency precision. Enter amounts without grouping separators. Custom codes use two decimals. `Money.format` caches locale/code formatters and displays currency codes. Display rounding does not change stored values.

5. [CurrencyChangePage](../lib/pages/currency_change_page.dart) offers view-only switching, relabeling and a manual rate in destination units per source unit. [CurrencyChange](../lib/services/currency_change.dart) previews source rows and applies a confirmed plan with the same Hive keys. Decimal multiplication uses integer arithmetic and half-up rounding before writing back to the existing double field. Relabeling rejects precision loss.
6. A temporary journal in moneySettings/pendingCurrencyChange stores previous codes and amounts keyed by transaction ID. Startup calls CurrencyChange.recover after Money.initialize. The active destination marks a committed change. Otherwise recovery restores the original values before showing the app.

**Worked example.** A legacy USD expense of 20 and USD income of 100 in the current month give monthly net USD 80 and comparison spending USD 20. Select JPY and add an expense of 500. The JPY view shows a net of −500. Switching back to USD restores the USD view. No exchange rate is used.

## Privacy and external boundaries

On Android, [Vault](../lib/services/vault.dart) migrates the existing Hive boxes into encrypted storage and checks the result before activation. See [security and recovery](SECURITY.md) for the backup format, app lock and limitations.

- Hive field 6 holds a private receipt ID on Android after migration. Read through Receipts.read. Missing historical images are marked unavailable.
- CSV and PDF use in-app previews. No share or print actions are available. Backups are private by default. Users can explicitly export or restore encrypted files through Android document providers.
- Support links open the user's email client. Review the destination and message before sending. Do not attach private records to bug reports.
- Clearing transactions does not clear categories, currency settings or previously shared files. Use synthetic records for destructive testing.
- Review the repository [privacy text](../privacy) against actual behavior and the public policy before making store declarations.

## Build files and platform hosts

| Location | What to maintain |
| --- | --- |
| [pubspec.yaml](../pubspec.yaml) | Version, SDK constraint, packages and launcher icon configuration. The source image is [app_icon.png](../assets/icon/app_icon.png). Run `dart run flutter_launcher_icons` after changing it and inspect platform diffs. |
| [analysis_options.yaml](../analysis_options.yaml) | Analyzer and Flutter lint configuration. |
| [android](../android) | Kotlin host, manifests, launcher resources, Gradle settings and release signing. See the [publishing guide](ANDROID_PUBLISH.md). |
| [ios](../ios) and [macos](../macos) | Runner projects, property lists, icons and native build settings. Validate plugin permissions and entitlements before shipping. |
| [linux](../linux) and [windows](../windows) | Desktop runners and CMake integration. |
| [web](../web) | Web bootstrap, manifest and icons. File-based flows use `dart:io` and need a web-compatible implementation before claiming browser support. |
| [test/widget_test.dart](../test/widget_test.dart) | Hive compatibility, currency handling, search and transaction-entry tests. |

Hive and SharedPreferences handle persistence. `intl` and `month_picker_dialog` handle presentation and date selection. `fl_chart` renders charts. `csv`, `pdf` and `printing` implement local report previews. `image_picker` and `url_launcher` bridge to platform apps. A declared package alone does not imply a feature is active.

The repository ignores `*.lock`, including `pubspec.lock`. A fresh resolution may differ between machines. Preserve the tested lockfile with the release records. Treat `build/` and `.dart_tool/` as generated output.

## Verification and troubleshooting

Run `flutter test test/widget_test.dart` for the current suite. It creates temporary Hive storage, writes a synthetic legacy seven-field record and exercises the updated reader. Adapter override messages are expected in this fixture. The form test uses an in-memory transaction box. No real financial data is needed.

| Symptom | First check |
| --- | --- |
| History appears empty | Check the active code, switch back to the original currency and verify date filters before clearing anything. |
| Amount rejected | Check positive value, currency precision, decimal separator and absence of grouping marks. |
| Incorrect category totals | Check transaction type, currency filter, date range and the category stored on the record. |
| Missing receipt | Check the referenced file still exists and the app can read it. |
| Android configuration fails before compilation | Check the local signing properties and Java/SDK setup in the publishing guide. |

Automated tests do not verify production signing, on-device upgrades, actual PDF pagination, report previews or attachment survival. Run the [release acceptance checks](ANDROID_PUBLISH.md#7-test-the-upgrade) with a Play-delivered build.

