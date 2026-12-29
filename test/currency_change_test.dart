import 'package:flutter/services.dart';
import 'package:mybudget/main.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mybudget/models/expense.dart';
import 'package:mybudget/services/currency_change.dart';
import 'package:mybudget/services/local_storage_service.dart';
import 'package:mybudget/services/money.dart';
import 'package:mybudget/pages/currency_change_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Box<Expense> box;
  Future<void> open() async {
    box = await Hive.openBox<Expense>('expensesBox');
    await Money.initialize(const Locale('en', 'IN'), true);
    await CurrencyChange.recover();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('budget_change');
    Hive.init(dir.path);
    Hive.registerAdapter(ExpenseAdapter(), override: true);
    Hive.registerAdapter(ExpenseTypeAdapter(), override: true);
    SharedPreferences.setMockInitialValues({});
    await open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  Expense row(double amount,
          [String? code, ExpenseType type = ExpenseType.expense]) =>
      Expense(
          title: 'Sample',
          amount: amount,
          date: DateTime(2025),
          category: 'Food',
          type: type,
          notes: 'saved',
          attachmentPath: 'demo.jpg',
          currencyCode: code);
  test(
      'relabel legacy and explicit records, preserve other currencies and metadata',
      () async {
    await box.addAll([
      row(12.50),
      row(125, 'INR', ExpenseType.income),
      row(9, 'AED'),
      row(18, 'USD')
    ]);
    final plan = CurrencyChange('AED');
    expect(plan.count, 2);
    expect(plan.existing, 1);
    await plan.apply();
    await Hive.close();
    await open();
    expect(Money.active, 'AED');
    expect(Money.original, 'INR');
    expect(
        LocalStorageService.getExpenses().map((e) => e.amount), [12.5, 125, 9]);
    expect(box.get(0)!.attachmentPath, 'demo.jpg');
    expect(box.get(0)!.notes, 'saved');
    expect(box.get(1)!.type, ExpenseType.income);
    expect(box.get(3)!.currencyCode, 'USD');
    await Money.select('INR');
    expect(LocalStorageService.getExpenses(), isEmpty);
  });
  test('round each row half up, reject stale preview and repeat conversion',
      () async {
    await box
        .addAll([row(1), row(100, 'INR', ExpenseType.income), row(4, 'AED')]);
    final plan = CurrencyChange('AED', rate: '1.005');
    expect(plan.newSpending, 1.01);
    expect(plan.newIncome, 100.5);
    await box.put(0, row(2));
    await expectLater(plan.apply(), throwsStateError);
    final fresh = CurrencyChange('AED', rate: '0.05');
    await fresh.apply();
    expect(box.values.map((e) => e.amount), [0.1, 5, 4]);
    await expectLater(fresh.apply(), throwsStateError);
  });
  test('invalid rates and unsupported precision leave data alone', () async {
    await box.add(row(1.25));
    for (final rate in [
      '',
      '0',
      '-1',
      'Infinity',
      '1e2',
      '0.00001',
      '99999999999999999'
    ]) {
      expect(() => CurrencyChange('AED', rate: rate), throwsFormatException);
    }
    expect(() => CurrencyChange('JPY'), throwsFormatException);
    expect(CurrencyChange('JPY', rate: '2').newSpending, 3);
    expect(CurrencyChange('KWD', rate: '0.123').newSpending, 0.154);
    expect(box.get(0)!.amount, 1.25);
    expect(Money.active, 'INR');
  });
  test('restart rolls back before commit and keeps committed amounts',
      () async {
    for (final committed in [false, true]) {
      await Hive.box('moneySettings').put('pendingCurrencyChange', {
        'target': 'AED',
        'rows': {
          0: [null, 100.0]
        }
      });
      await box.put(0, row(4, 'AED'));
      if (committed) await Money.select('AED');
      await Hive.close();
      await open();
      expect(box.get(0)!.amount, committed ? 4 : 100);
      expect(box.get(0)!.currencyCode, committed ? 'AED' : null);
      expect(Hive.box('moneySettings').containsKey('pendingCurrencyChange'),
          isFalse);
    }
  });
  testWidgets('rate preview and cancel do not change records', (t) async {
    await t.runAsync(() async {
      await box.add(row(100));
    });
    await t.pumpWidget(const MaterialApp(home: CurrencyChangePage('AED')));
    expect(find.text('Switch to AED'), findsOneWidget);
    await t.tap(find.text('Convert amounts'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '0.04');
    await t.ensureVisible(find.text('Review changes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Review changes'));
    await t.pumpAndSettle();
    expect(find.textContaining('4.00'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(box.get(0)!.amount, 100);
    expect(Money.active, 'INR');
  });
  testWidgets('Settings relabel updates home without re-entering transactions',
      (t) async {
    await t.runAsync(() async {
      await Hive.close();
      box = await Hive.openBox<Expense>('expensesBox', bytes: Uint8List(0));
      await Hive.openBox('moneySettings', bytes: Uint8List(0));
      await Money.initialize(const Locale('en', 'IN'), true);
      await CategoryService.initialize();
      await box.add(row(123)..date = DateTime.now());
    });
    await t.pumpWidget(const MyApp());
    await t.pumpAndSettle();
    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Currency'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'AED');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, 'AED'));
    await t.pumpAndSettle();
    await t.tap(find.text('Change currency only'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Review changes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Review changes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Update records'));
    await t.pumpAndSettle();
    expect(find.text('Selected: AED'), findsOneWidget);
    await t.tap(find.text('Home'));
    await t.pumpAndSettle();
    expect(find.textContaining('AED 123.00'), findsWidgets);
    expect(box.get(0)!.currencyCode, 'AED');
  });
  testWidgets('Home separates current month income, spending and net in AED',
      (t) async {
    final now = DateTime.now();
    await t.runAsync(() async {
      // Flutter's square test glyphs are much wider than the Android font.
      final fonts = Directory(
          '${Platform.environment["FLUTTER_ROOT"]}/bin/cache/artifacts/material_fonts');
      final loader = FontLoader('Roboto');
      for (final weight in ['regular', 'medium', 'bold']) {
        final bytes =
            await File('${fonts.path}/roboto-$weight.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      await CategoryService.initialize();
      await Money.select('AED');
      await box.addAll([
        row(1000, 'AED', ExpenseType.income)..date = now,
        row(550, 'AED')..date = now,
        row(42, 'AED')..date = DateTime(now.year, now.month - 1),
        row(85, 'INR')..date = now,
      ]);
    });
    await t.pumpWidget(const MyApp());
    await t.pumpAndSettle();
    void checkTiles({required bool stacked}) {
      expect(find.text('AED'), findsNWidgets(3));
      Rect? previous;
      for (final pair
          in {'Income': 1000.0, 'Expenses': 550.0, 'Net': 450.0}.entries) {
        final label = t.getRect(find.text(pair.key));
        final number = Money.format(pair.value).replaceFirst('AED', '').trim();
        final amount = t.getRect(find.text(number));
        expect(amount.top, greaterThan(label.bottom));
        expect(amount.center.dx, closeTo(label.center.dx, 1));
        if (previous != null) {
          if (stacked) {
            expect(label.top, greaterThan(previous.bottom));
          } else {
            expect(amount.top, previous.top);
            expect(amount.left, greaterThan(previous.right));
          }
        }
        previous = amount;
      }
      expect(t.takeException(), isNull);
    }

    t.view.devicePixelRatio = 1;

    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    t.view.physicalSize = const Size(360, 720);
    await t.pumpAndSettle();
    checkTiles(stacked: false);
    t.view.physicalSize = const Size(320, 680);
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    checkTiles(stacked: true);
  });
}
