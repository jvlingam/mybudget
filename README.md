# MyBudget

MyBudget is an offline Flutter app for recording income and expenses, comparing spending across months and viewing reports on this phone.

## Documentation

| Guide | Start here to… |
| --- | --- |
| [Codebase guide](docs/CODEBASE.md) | Set up a development environment, trace a transaction, understand the Hive schema or run tests. |
| [Publish an Android update](docs/ANDROID_PUBLISH.md) | Verify signing, build a release bundle, test an upgrade and roll out through Google Play. |
| [Development roadmap](ROADMAP.md) | Review privacy commitments, future features and release criteria. |

## Release Notes

### v1.1.0 (Android development build 4)

- Existing transactions, custom categories, currency preferences and accessible receipts migrate into encrypted local storage. Keep the app installed during migration. Uninstalling or clearing storage can destroy the device key.
- Open **Settings → Security & backups** to enable Android screen lock or create an encrypted .mbak file. Local copies stay private and are lost if you clear data, uninstall or lose this phone. Use **Save full budget backup** for a new encrypted file or **Copy a local backup file** to copy an existing one. Select your own account and folder in the Android picker, then confirm sync in the storage app. A lost backup password cannot be recovered.
- On a replacement phone use **Restore from storage** and the original password. Restore verifies the file and previews its contents. Confirming replaces local records across all currencies. Create a local restore point first. CSV and PDF previews stay in the app.
- Read [storage and recovery notes](docs/SECURITY.md) before testing an upgrade.

### v1.0.2 (build 3)

Home now shows monthly income, expenses and net in three tiles for the selected currency.

When adding income or expenses, tap **Convert to** below the amount. Choose the original currency, enter the amount and your own rate, and tap **Use amount**. You can enter the rate in either direction. Only the converted amount and destination currency are saved when you save the entry. No live rates are fetched.

In Settings → Currency, start with the currency shown on the old records, then select the destination. If you already switched to AED, switch the view back to INR first.

- **Switch view only** keeps currencies separate and changes the default for new entries.
- **Change currency only** corrects a label. An entry recorded as INR 100 that actually represented AED 100 becomes AED 100.
- **Convert amounts** multiplies each transaction by your rate. For example, a hypothetical 0.04 AED per INR turns INR 100 into AED 4.00. The app rounds each result to the destination precision.

Review the income and expense totals before confirming. Both bulk actions affect every date in the source currency. Existing destination entries are included in subsequent reports and remain unchanged. Create a local backup before updating. Switching back does not reverse a bulk action. For mixed histories, edit individual entries instead.

### v1.0.1 (released)

- Search currencies by country, name, code or symbol and add custom three-letter codes.
- Keep each currency's history and totals separate. Older records use the original saved currency or INR.
- Compare spending without counting income. Include currency and transaction type in CSV and PDF exports.

## v1.0.0

*Features:*
1. Add new Expense/Income
2. Export all the Expenses(it includes income as well) in PDF or CSV file
	i) Month based export or overall
	ii) Filter Category to export or All
3. Analytics to show Income/Expense in Pie Chart View with legends
 	i) Following options available to visualize the piechart
		a) Today
		b) This Week
		c) This Month
		d) This Year
		e) Custom Range
4. Settings available to enable the following:
	i) Dark Mode
	ii) Currency Selection
	iii) Support & Feedback
	iv) Clear All Expenses
5. Compare One or more than One Month(s) on the Expenses for each category.
6. Manage Categories for the Expense/Income creation.
	i) Default Categories (which are not allowed to be removed)
	ii) Custom Categories (User has the flexibility to manage as they need)
