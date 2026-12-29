import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/models/expense.dart';
import 'package:mybudget/services/local_storage_service.dart';
import 'package:mybudget/services/money.dart';
import 'package:mybudget/shared_widgets/primary_button.dart';
import 'package:mybudget/pages/currency_picker.dart';

class LegacyAdapter extends ExpenseAdapter {
  @override
  void write(BinaryWriter writer, Expense e) {
    final fields = [
      e.title,
      e.amount,
      e.date,
      e.category,
      e.type,
      e.notes,
      e.attachmentPath
    ];
    writer.writeByte(7);
    for (var i = 0; i < fields.length; i++) {
      writer.writeByte(i);
      writer.write(fields[i]);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mybudget_test');
    Hive.init(dir.path);
    Hive.registerAdapter(ExpenseTypeAdapter(), override: true);
    Hive.registerAdapter<Expense>(ExpenseAdapter(), override: true);
    SharedPreferences.setMockInitialValues({});
    await CategoryService.initialize();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Upgrade, switch, restart and compare only spending', () async {
    SharedPreferences.setMockInitialValues({'currency': r'$'});
    Hive.registerAdapter<Expense>(LegacyAdapter(), override: true);
    final box = await Hive.openBox<Expense>('expensesBox');
    for (final type in ExpenseType.values) {
      await box.add(Expense(
          title: 'old',
          amount: 42.5,
          date: DateTime(2025),
          category: 'Other',
          type: type));
    }
    await box.close();
    Hive.registerAdapter<Expense>(ExpenseAdapter(), override: true);
    await Hive.openBox<Expense>('expensesBox');
    await Money.initialize(const Locale('en', 'IN'), true);
    expect(Money.active, 'USD');
    expect(LocalStorageService.spending().single.amount, 42.5);
    await Money.select('ABC');
    expect(LocalStorageService.getExpenses(), isEmpty);
    await LocalStorageService.addExpense(Expense(
        title: 'new',
        amount: 10,
        date: DateTime(2026),
        category: 'Other',
        type: ExpenseType.expense,
        currencyCode: 'ABC'));
    await Hive.close();
    await Hive.openBox<Expense>('expensesBox');
    await Money.initialize(const Locale('en', 'IN'), true);
    expect(Money.active, 'ABC');
    expect(Money.custom, contains('ABC'));
    expect(LocalStorageService.getExpenses().single.currencyCode, 'ABC');
    await Money.select('USD');
    expect(LocalStorageService.getExpenses(), hasLength(2));
    expect(LocalStorageService.spending().single.amount, 42.5);
  });

  test('Regional defaults, precision and decimal input', () async {
    await Money.initialize(const Locale('de', 'DE'), false);
    expect(Money.active, 'EUR');
    expect(Money.parse('12,35', 'EUR'), 12.35);
    expect(Money.parse('12,351', 'EUR'), isNull);
    expect(Money.parse('NaN', 'EUR'), isNull);
    expect(Money.format(12.345, 'KWD'), contains('12,345'));
    expect(Money.format(100, 'JPY'), isNot(contains(',00')));
    Money.locale = 'en_IN';
    expect(Money.format(123456.78, 'INR'), contains('1,23,456.78'));
  });

  testWidgets('Search a country or add a custom code', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CurrencyPicker('INR')));
    await tester.enterText(find.byType(TextField), 'Sri Lanka');
    await tester.pumpAndSettle();
    expect(find.text('LKR'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Add XYZ'), findsOneWidget);
  });

  testWidgets('Add expense in the regional currency', (tester) async {
    await tester.runAsync(() async {
      await Hive.openBox<Expense>('expensesBox', bytes: Uint8List(0));
      await Money.initialize(const Locale('en', 'AU'), false);
    });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Test Expense');
    await tester.enterText(
        find.widgetWithText(TextField, 'Amount (AUD)'), '42.5');
    await tester.ensureVisible(find.byType(PrimaryButton));
    await tester.tap(find.byType(PrimaryButton));
    await tester.pumpAndSettle();
    expect(LocalStorageService.getExpenses(), hasLength(1));
    expect(find.textContaining('Test Expense'), findsOneWidget);
    expect(find.textContaining('42.50'), findsWidgets);
    expect(LocalStorageService.getExpenses().single.currencyCode, 'AUD');
  });
  for (final income in [true, false]) {
    testWidgets('Convert a foreign amount on entry (income $income)',
        (tester) async {
      await tester.runAsync(() async {
        await Hive.openBox<Expense>('expensesBox', bytes: Uint8List(0));
        await Money.initialize(const Locale('en', 'IN'), false);
      });
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byIcon(Icons.add));
      if (income) await tap(find.text('Income'));
      await tester.enterText(find.byType(TextField).first, 'Travel');
      final field = find.widgetWithText(TextField, 'Amount (INR)');
      await tester.enterText(field, '10');
      Future<void> open() async {
        await tap(find.text('Convert to INR'));
        await tester.enterText(find.byType(TextField), 'AED');
        await tester.pumpAndSettle();
        await tap(find.widgetWithText(ListTile, 'AED'));
      }

      await open();
      await tester.enterText(find.byType(TextField).last, '0');
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Use amount'))
              .onPressed,
          isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, '10');
      await open();
      if (income) await tap(find.text('Enter AED per 1 INR'));
      await tester.enterText(
          find.byType(TextField).last, income ? '0.04' : '25');
      await tester.pumpAndSettle();
      expect(find.text('INR 250.00'), findsOneWidget);
      await tap(find.text('Use amount'));
      expect(LocalStorageService.getExpenses(), isEmpty);
      expect(tester.widget<TextField>(field).controller!.text, '250.00');
      await tap(find.byType(PrimaryButton));
      final e = LocalStorageService.getExpenses().single;
      expect(e.amount, 250);
      expect(e.currencyCode, 'INR');
      expect(e.type, income ? ExpenseType.income : ExpenseType.expense);
    });
  }
}
