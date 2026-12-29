# Publish MyBudget to Google Play

[Project home](../README.md) · [Developer guide](CODEBASE.md) · [Live listing](https://play.google.com/store/apps/details?id=com.mybudget.tracker)

Use this runbook for an **update to the existing Android app**. Commands use Windows PowerShell. Steps 1–5 are local preparation. Step 6 distributes to testers. Step 9 can reach real users. Review the audience before confirming either rollout.

| Setting | Expected value |
| --- | --- |
| Play app | MyBudget |
| Application ID and namespace | `com.mybudget.tracker` |
| Version in this checkout | `1.1.0+4`, subject to availability in Play Console |
| Release format | Signed Android App Bundle (`.aab`) |
| Signing configuration | [android/app/build.gradle.kts](../android/app/build.gradle.kts) |
| Release destination | Internal testing first, then production using the same tested bundle |

## 1. Check the existing listing

1. Sign in to [Play Console](https://play.google.com/console/) with the developer account that owns MyBudget. Select the app and verify the package ID. Do not create another listing.
2. Confirm you have permission to manage testing tracks and production releases. Check the dashboard, policy status and Publishing overview for outstanding requirements or unrelated pending changes.
3. In App bundle explorer or Latest releases and bundles, record the highest uploaded version code across production and testing. Include drafts and inactive artifacts in your check. Record the current production version and countries.
4. Open **App integrity → App signing**. Confirm the signing arrangement. With Play App Signing, record the SHA-256 fingerprint of the **upload key certificate** separately from the **app signing key certificate**. The former verifies the bundle you submit. Google signs the installed APKs with the latter. See [Android app signing](https://developer.android.com/studio/publish/app-signing).
5. If the signing setup differs, pause and confirm how the last successful release was signed. Do not create a replacement key as a shortcut.

## 2. Prepare the workstation

Install Flutter, Android Studio, the Android SDK, platform tools, command-line tools, and JDK 17. Keep a record of the actual Flutter and Java versions. This checkout uses Android Gradle Plugin 8.9.1, Kotlin 2.1.0 and Gradle 8.12. Java source compatibility 11 in the build script is separate from the JDK running Gradle. See [Android JDK configuration](https://developer.android.com/build/jdks).

```powershell
Set-Location C:\localrepo\mybudget
git status --short
git rev-parse HEAD
flutter --version
flutter doctor -v
flutter devices
Get-Command keytool, jarsigner
```

- Resolve Android toolchain errors. If licenses are pending, run `flutter doctor --android-licenses` and review each prompt.
- If the JDK commands are missing, add the JDK's `bin` directory to the current session's PATH. Use the JDK path printed by Doctor. Verify both commands again.
- Install Android SDK Platform 36 and required build tools through Android Studio SDK Manager for the reference Flutter installation. The project inherits compile and target SDK versions from Flutter. Flutter 3.35.1 here supplies 36 for both.
- For phone app updates, Google's [target API requirements](https://developer.android.com/google/play/requirements/target-sdk) specify API 36 at the time of this guide. Recheck the rule at release time and verify the **actual bundle** in Play Console. Also review [16 KB page-size compatibility](https://developer.android.com/guide/practices/page-sizes) for native libraries, including Flutter and plugins.

## 3. Configure signing

Use the existing upload keystore from the owner's secure storage. Keep it outside the repository and back it up securely. The project already loads `android/key.properties`. Do not paste credentials into chat, screenshots, command arguments, issue reports or Git.

1. Check whether local configuration exists without displaying it.

```powershell
Test-Path -LiteralPath .\android\key.properties
git check-ignore -v android/key.properties
git ls-files -- android/key.properties '*.jks' '*.keystore'
```

The first command should return True on a configured machine. The second should show an ignore rule. The last should print no tracked signing files. If credentials were previously committed, stop and assess exposure with the owner.

2. On a new workstation only, create `android/key.properties` locally using a private editor. If it already exists, preserve it. Replace every example value with the corresponding existing value. Use forward slashes in absolute Windows paths and omit quotation marks.

```properties
storeFile=C:/PrivateKeys/mybudget-upload.jks
storePassword=REPLACE_WITH_EXISTING_STORE_PASSWORD
keyAlias=REPLACE_WITH_EXISTING_UPLOAD_ALIAS
keyPassword=REPLACE_WITH_EXISTING_KEY_PASSWORD
```

3. Check the local certificate. Enter the actual path and alias when prompted. Let `keytool` request the password interactively.

```powershell
$keystore = Read-Host 'Existing upload keystore path'
$aliasName = Read-Host 'Upload alias'
keytool -list -v -keystore "$keystore" -alias "$aliasName"
```

4. Confirm the entry is a private key entry. Compare its SHA-256 fingerprint with the **upload** certificate from step 1. Stop on a mismatch. If the upload key is lost and Play App Signing is enabled, follow Google's [upload key reset instructions](https://developer.android.com/studio/publish/app-signing#reset_upload_key). Wait for registration before uploading.

The current Gradle script casts the signing properties to non-null strings at configuration time. Missing values can break even a debug build. `storeFile` is resolved by the app module, so an absolute path avoids ambiguity. The [Android ignore file](../android/.gitignore) protects common signing filenames. It cannot protect secrets copied elsewhere.

## 4. Set the version and verify the source

1. In [pubspec.yaml](../pubspec.yaml), set `version: 1.1.0+4` only if 4 is greater than the highest code already uploaded. For example, if 7 is the highest, use `1.1.0+8`. The portion before `+` is Android's user-visible version name. The integer after it is the version code.
2. Match the visible version in [about_page.dart](../lib/pages/about_page.dart). Keep `applicationId` unchanged. Review the [manifest](../android/app/src/main/AndroidManifest.xml), including `android:allowBackup="false"`, and review merged permissions contributed by plugins.
3. Review the release diff, record the exact revision and run each command. Resolve errors before proceeding.

```powershell
git diff --check
flutter pub get
flutter analyze
flutter test
git status --short
```

Review analyzer messages and record any accepted informational findings. All tests must pass. The current Git rules ignore `pubspec.lock`. Preserve the tested lockfile privately with the release records to reproduce the dependency resolution. Avoid upgrading dependencies between testing and production.

## 5. Build and verify the signed bundle

Run from the project root. If you changed signing configuration and Gradle retains stale results, run `flutter clean` followed by `flutter pub get` and repeat the checks first. Flutter documents the [Android release build process](https://docs.flutter.dev/deployment/android).

```powershell
flutter build appbundle --release
if ($LASTEXITCODE -ne 0) { throw 'Bundle build failed' }

$bundles = @(Get-ChildItem -LiteralPath .\build\app\outputs\bundle\release -Filter '*.aab' -File)
if ($bundles.Count -ne 1) { throw 'Check the output folder and identify the new bundle' }
$aab = $bundles[0].FullName
Get-Item -LiteralPath $aab | Select-Object FullName, Length, LastWriteTime
jarsigner -verify "$aab"
keytool -printcert -jarfile "$aab"
Get-FileHash -LiteralPath $aab -Algorithm SHA256
```

Confirm all of the following before uploading.

- The output path matches the fresh build printed by Flutter, typically `build\app\outputs\bundle\release\app-release.aab`.
- `jarsigner` reports `jar verified.` An unsigned result is a failure. Inspect warnings. A self-signed upload certificate can be expected when the fingerprint matches.
- The certificate in the bundle matches the upload key from step 3. The file hash is a separate checksum for identifying this exact build.
- Save the AAB, file hash, source revision, lockfile, tool versions and test results in a restricted release archive outside the repository.

An AAB cannot be installed directly using `adb install`. Use Play internal testing for the upgrade check. A locally signed APK may have a different certificate from the Play-delivered install.

## 6. Distribute to internal testers

1. Before enrolling a tester, install the current production release from Google Play on a dedicated device or Play-enabled emulator. Add only the synthetic records in step 7. Keep this installation intact.
2. In Play Console open **Test and release → Testing → Internal testing**. Configure a tester list or group, save the changes and confirm the intended Google accounts.
3. Select **Create new release**. Upload the verified AAB. Wait for processing and inspect the package, version code, target API, signing, device availability and compatibility warnings.
4. Give the release an identifiable internal name such as `1.1.0 (4) – local encryption and encrypted backups`, substituting the actual code. Add localized release notes. Review errors and warnings before starting the internal rollout.
5. Copy the tester opt-in link. Share it only with the intended testers. On the test device, use the enrolled Google account to opt in and update the installed app through Google Play. Allow time for availability.

See Google's [testing track instructions](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en) and [release preparation guide](https://support.google.com/googleplay/android-developer/answer/9859348?hl=en). Internal app sharing is a separate mechanism. Use the internal testing track for this upgrade rehearsal.

## 7. Test the upgrade

Complete the [1.1.0 security checklist](SECURITY.md) on a populated 1.0.2 installation before release. Use the regular package for a signed internal upgrade. The isolated QA APK cannot upgrade production.

**Before updating**, choose USD on the old version. Add salary income of 100 and a food expense of 20 in the current month, another food expense of 5 last month, a custom category, notes and a sample gallery image. Record counts and values. Avoid the first or last minute of a month to prevent date-boundary confusion.

**After updating in place**, complete the following checks. Never uninstall or clear storage to solve an upgrade failure on a device with valuable records.

| Check | Expected result |
| --- | --- |
| Installed package | Open About and compare the display version. Verify version code using the command below. |
| Upgrade | Three records, original amounts, categories and notes remain. Check the image is readable and USD remains selected after restart. |
| Totals | Monthly net is USD 80. Current month spending is USD 20. The previous month shows USD 5 in comparison. Salary is excluded from spending. |
| Currency | Search by country and select JPY. The USD records are hidden. Enter 500, reject fractional yen, switch back to USD and confirm the original totals. |
| Precision and custom code | Enter 1.234 KWD. Create an unused three-letter code, add an amount and restart. Confirm both views retain their own records. |
| Reports | Preview CSV and multipage PDF in-app. Verify no external sharing or printing, no internet permission in the merged release manifest and document access only for user-requested encrypted backups. |
| Offline behavior | In airplane mode, reopen and exercise entry, editing, category management and reports. Verify support emails contain no app records or attachments. |
| Fresh install | On a second clean profile, verify regional default, empty state and first entry. Test a small screen and larger text. |

```powershell
adb devices
$device = Read-Host 'Test device ID from adb devices'
adb -s "$device" shell dumpsys package com.mybudget.tracker | Select-String 'versionCode=|versionName=|targetSdk='
```

If a check fails, preserve the test data, diagnose and fix it. Build a new artifact with a higher code after an upload and repeat internal testing. Do not promote a failing artifact.

## 8. Review listing and policy declarations

- In **App content**, review [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en), [Financial features](https://support.google.com/googleplay/android-developer/answer/13849271?hl=en), app access, ads, content rating, target audience and any other requested declarations. Answer for the shipped build, including third-party SDK behavior.
- Check the live privacy URL and app access to the policy. Review the [Android privacy policy in this checkout](../privacy) and publish the approved text at the privacy URL in the store listing.
- Verify listing and screenshots. Remove any promise of backup preferences until backup is implemented. Reports do not support restoration. Review Play's pre-launch report if available.
- Prepare concise user-facing release notes. Adjust language tags to the locales configured in Console.

```text
<en-US>
• MyBudget now encrypts transactions and saved receipts on Android.
• Use your Android screen lock to protect access to the app.
• Create a password-protected backup and restore it on this or another phone from Settings → Security & backups.
• Keep your backup password safe. It cannot be recovered.
</en-US>
```

## 9. Promote to production

1. Confirm release approval, test evidence and intended countries. Check **Publishing overview** for managed publishing status and unrelated changes.
2. Open the tested release and choose **Promote release → Production** if offered. Otherwise open **Production → Create new release** and select the same version code from the artifact library. Do not rebuild or upload a second copy.
3. Verify package, version, included artifacts, excluded devices, release notes and audience. Resolve blocking errors and document warning decisions.
4. Choose a staged rollout for the update. An example sequence is 10%, 50%, then 100%. For a small user base, prioritize internal feedback because an early percentage may reach very few people.
5. Review and confirm the production rollout. In **Publishing overview**, send the intended changes for review if prompted. If managed publishing is enabled, publish the approved changes when ready. With automatic publishing, approved changes can go live automatically. Follow [Google's publishing guidance](https://support.google.com/googleplay/android-developer/answer/9859751?hl=en).
6. Verify the status in Console and check an eligible production device outside the testing track. Record the actual start time and rollout percentage.

## 10. Monitor and recover

Check Android vitals, crash and ANR reports, reviews and support messages before each increase. Increase only after the current group shows healthy operation. Treat missing records, incorrect balances, startup crashes or unintended disclosure as reasons to halt expansion immediately.

For an active staged release, go to **Production → Releases → Manage rollout → Halt rollout**. Halting stops further distribution and leaves updated devices on their installed version. Investigate with synthetic data, preserve compatibility with both database versions, then ship a corrected build with a higher code through the same test path. See [staged rollout controls](https://support.google.com/googleplay/android-developer/answer/6346149?hl=en).

### Common failures

| Problem | Action |
| --- | --- |
| Version code already used | Check all tracks, increment the build number, rebuild and retest. |
| Wrong signing key | Match the bundle signer to the registered upload certificate. Verify alias and path before considering key reset. |
| Gradle reports a null string cast | Check all four local signing values and the location of `android/key.properties`. |
| Tester cannot see an update | Check account, opt-in, release status, device eligibility and whether the installed code is already equal or higher. |
| Signature conflict on device | Use Play for the upgrade or a separate empty emulator for debug builds. Preserve the existing installation. |
| Target API or native alignment warning | Inspect the actual AAB, SDK and plugin versions, follow the linked Android guidance, rebuild and repeat QA. |

### Release record

Copy this checklist into the private release log. Never include secrets or personal transaction details.

- [ ] Source commit, version name/code, Flutter and JDK versions recorded
- [ ] Dependency lockfile, signed AAB and file checksum archived
- [ ] Upload certificate verified against Play Console
- [ ] Fresh install, upgrade, offline, currency and export checks passed
- [ ] Store listing, policy declarations and pre-launch results reviewed
- [ ] Internal tester approval and production owner recorded
- [ ] Rollout percentages, timestamps, observations and any incidents logged
- [ ] Final production version confirmed on Google Play
