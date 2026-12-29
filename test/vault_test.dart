import 'package:mybudget/services/local_backups.dart';
import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mybudget/models/expense.dart';
import 'package:mybudget/services/backup.dart';
import 'package:mybudget/services/local_storage_service.dart';
import 'package:mybudget/services/money.dart';
import 'package:mybudget/services/vault.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Uint8List device;
  const locale = Locale('en', 'IN');
  const secret = 'synthetic test password';
  setUp(() async {
    root = await Directory.systemTemp.createTemp('budget_security');
    device = Uint8List.fromList(Hive.generateSecureKey());
    Hive.init(root.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(ExpenseAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(ExpenseTypeAdapter());
    }
    SharedPreferences.setMockInitialValues({});
    // Stand in for Android's native KDF in widget tests only.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(security, (call) async {
      expect(call.method, 'derive');
      final key =
          await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 10, bits: 256)
              .deriveKey(
                  secretKey: SecretKey(utf8.encode(call.arguments['password'])),
                  nonce: call.arguments['salt']);
      return Uint8List.fromList(await key.extractBytes());
    });
  });
  tearDown(() async {
    await Hive.close();
    await root.delete(recursive: true);
  });
  Future<void> legacy() async {
    final box = await Hive.openBox<Expense>('expensesBox');
    final receipt = File('${root.path}/synthetic.jpg');
    await receipt.writeAsString('SAMPLE-IMAGE');
    await CategoryService.initialize();
    await CategoryService.addCategory('SAMPLE-CATEGORY');
    await Money.initialize(locale, true);
    await Money.select('AED');
    await box.put(
        42,
        Expense(
            title: 'SAMPLE-TRANSACTION',
            amount: 25.75,
            category: 'SAMPLE-CATEGORY',
            date: DateTime(2025, 12, 7),
            type: ExpenseType.income,
            notes: 'SAMPLE-NOTES',
            attachmentPath: receipt.path,
            currencyCode: 'AED'));
    await box.put(
        51,
        Expense(
            title: 'Legacy',
            amount: 3,
            category: 'Food',
            date: DateTime(2023),
            type: ExpenseType.expense,
            attachmentPath: '${root.path}/missing.jpg'));
    await Hive.close();
  }

  test('upgrade, interrupted staging, encrypted storage and reopen', () async {
    await legacy();
    await Directory('${root.path}/vault-111').create();
    await Vault.start(root, device, locale);
    expect(await File('${root.path}/expensesbox.hive').exists(), isFalse);
    final name = await File('${root.path}/active.v1').readAsString();
    await Hive.close();
    for (final f
        in Directory('${root.path}/$name').listSync().whereType<File>()) {
      expect(latin1.decode(f.readAsBytesSync()), isNot(contains('SAMPLE-')));
    }
    await Vault.start(root, device, locale);
    final box = Hive.box<Expense>('expensesBox');
    expect(box.get(42)!.notes, 'SAMPLE-NOTES');
    expect(box.get(51)!.attachmentPath, 'missing');
    expect(utf8.decode((await Receipts.read(box.get(42)!.attachmentPath!))!),
        'SAMPLE-IMAGE');
    expect(Money.active, 'AED');
    expect(Money.original, 'INR');
    expect(CategoryService.getCustomCategories(), ['SAMPLE-CATEGORY']);
    await Hive.close();
    await expectLater(
        Vault.start(root, Uint8List.fromList(Hive.generateSecureKey()), locale),
        throwsA(anything));
    await Hive.close();
    await Vault.start(root, device, locale);
    expect(Hive.box<Expense>('expensesBox').length, 2);
  });
  test(
      'authenticated backup restores to another vault with an independent device key',
      () async {
    await legacy();
    await Vault.start(root, device, locale);
    final original = await Vault.snapshot();
    final file = await Backup.encode(original, secret);
    expect(latin1.decode(file), isNot(contains('SAMPLE-')));
    await expectLater(
        Backup.decode(file, 'incorrect test password'), throwsA(anything));
    final bad = Uint8List.fromList(file);
    bad[30] ^= 1;
    await expectLater(Backup.decode(bad, secret), throwsA(anything));
    await expectLater(
        Backup.decode(file.sublist(0, 47), secret), throwsFormatException);
    expect(await Vault.snapshot(), original);
    final restored = await Backup.decode(file, secret);
    await Hive.close();
    final next = await Directory('${root.path}/replacement').create();
    final other = Uint8List.fromList(Hive.generateSecureKey());
    await Vault.start(next, other, locale);
    await Vault.install(restored);
    await Hive.close();
    await Vault.start(next, other, locale);
    expect(await Vault.snapshot(), original);
    await expectLater(
        Vault.install({...restored, 'version': 9}), throwsFormatException);
    expect(await Vault.snapshot(), original);
  });
  test('failed migration leaves the plaintext source intact for retry',
      () async {
    await legacy();
    final file = File('${root.path}/synthetic.jpg');
    await file.writeAsBytes([]);
    await expectLater(Vault.start(root, device, locale), throwsFormatException);
    expect(await File('${root.path}/active.v1').exists(), isFalse);
    expect(await File('${root.path}/expensesbox.hive').exists(), isTrue);
    await file.writeAsString('SAMPLE-IMAGE');
    await Vault.start(root, device, locale);
    expect(Hive.box<Expense>('expensesBox').length, 2);
  });

  test('failed restore commit reopens previous generation', () async {
    await legacy();
    await Vault.start(root, device, locale);
    final original = await Vault.snapshot();
    final blocker = await Directory('${root.path}/active.v1.tmp').create();
    await expectLater(Vault.install({...original, 'rows': []}),
        throwsA(isA<FileSystemException>()));
    expect(await Vault.snapshot(), original);
    await blocker.delete();
    await Hive.close();
    await Vault.start(root, device, locale);
    expect(await Vault.snapshot(), original);
  });
  test('fresh records with sub-millisecond timestamps restore before a restart',
      () async {
    await Vault.start(root, device, locale);
    final now = DateTime(2026, 1, 1, 12, 0, 0, 432, 123);
    await LocalStorageService.addExpense(Expense(
        title: 'Test',
        amount: 1,
        date: now,
        category: 'Food',
        type: ExpenseType.expense));
    final backup = await Backup.encode(await Vault.snapshot(), secret);
    await Vault.install(await Backup.decode(backup, secret));
    expect(LocalStorageService.getExpenses().single.date.millisecondsSinceEpoch,
        now.millisecondsSinceEpoch);
    await Hive.close();
    final marker = File('${root.path}/active.v1');
    await marker.rename('${marker.path}.old');
    await expectLater(Vault.start(root, device, locale), throwsStateError);
  });
  test(
      'local backup manager lists only completed files and removes selected backups',
      () async {
    await Vault.start(root, device, locale);
    final directory = await Directory('${root.path}/private').create();
    final store = LocalBackups(directory);
    await File('${directory.path}/123.mbak.part').writeAsString('incomplete');
    await File('${directory.path}/other.txt').writeAsString('unrelated');
    expect(await store.list(), isEmpty);
    final source = await Vault.snapshot();
    await store.save(await Backup.encode(source, secret));
    final id = (await store.list()).single;
    expect(await Backup.decode(await store.read(id), secret), source);
    await store.delete(id);
    expect(await store.list(), isEmpty);
    expect(await directory.list().length, 2);
  });
  test('Android release retains offline safeguards and explicit backup access',
      () {
    String source(String path) => File(path).readAsStringSync();
    final main = source('android/app/src/main/AndroidManifest.xml');
    expect(main, contains('android:allowBackup="false"'));
    expect(main, contains('android:dataExtractionRules="@xml/backup_rules"'));
    final release = source('android/app/src/release/AndroidManifest.xml');
    expect(
        release, contains('android.permission.INTERNET" tools:node="remove"'));
    final native = source(
        'android/app/src/main/kotlin/com/mybudget/tracker/MainActivity.kt');
    expect(native, contains('noBackupFilesDir.absolutePath'));
    expect(native, contains('ACTION_CREATE_DOCUMENT'));
    expect(native, contains('ACTION_OPEN_DOCUMENT'));
    expect(native, isNot(contains('takePersistableUriPermission')));
    expect(native, contains('Expected an encrypted MyBudget backup'));
    final reports = source('lib/pages/export_page.dart');
    expect(reports, contains('allowPrinting: false'));
    expect(reports, contains('allowSharing: false'));
    expect(reports, isNot(contains('share_plus')));
  });
}
