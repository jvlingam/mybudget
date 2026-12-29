import 'exchange_rate.dart';
import 'package:hive/hive.dart';
import '../models/expense.dart';
import 'local_storage_service.dart';
import 'money.dart';

class CurrencyChange {
  final String source, target;
  final Map<dynamic, Expense> _before = {}, _after = {};
  double income = 0, spending = 0, newIncome = 0, newSpending = 0;
  int existing = 0;
  int get count => _before.length;

  CurrencyChange(this.target, {String? rate}) : source = Money.active {
    if (target == source || !RegExp(r'^[A-Z]{3}$').hasMatch(target)) {
      throw ArgumentError(target);
    }
    final multiplier = rate == null ? null : ExchangeRate.parse(rate);
    final digits = Money.digits(target);
    for (final e in _box.values) {
      final currency = e.currencyCode ?? Money.original;
      if (currency == target) existing++;
      if (currency != source) continue;
      if (!e.amount.isFinite || e.amount <= 0) {
        throw const FormatException(
            'Correct invalid amounts before changing currency.');
      }
      final amount = multiplier?.convert(e.amount, digits) ?? e.amount;
      if (multiplier == null &&
          double.parse(amount.toStringAsFixed(digits)) != amount) {
        throw FormatException(
            '$target supports $digits decimal places. Use conversion to round amounts.');
      }
      _before[e.key] = _copy(e, e.currencyCode, e.amount);
      _after[e.key] = _copy(e, target, amount);
      if (e.type == ExpenseType.income) {
        income += e.amount;
        newIncome += amount;
      } else {
        spending += e.amount;
        newSpending += amount;
      }
    }
  }

  static Expense _copy(Expense e, String? code, double amount) => Expense(
      title: e.title,
      category: e.category,
      type: e.type,
      date: e.date,
      notes: e.notes,
      attachmentPath: e.attachmentPath,
      currencyCode: code,
      amount: amount);

  static Box<Expense> get _box =>
      Hive.box<Expense>(LocalStorageService.boxName);
  static Box get _settings => Hive.box('moneySettings');
  static const _pending = 'pendingCurrencyChange';
  static bool _busy = false;

  // The saved active currency is the commit marker across the two Hive boxes.
  // Restore original values after an interrupted write, never multiply twice.
  static Future<void> recover() async {
    final journal = _settings.get(_pending) as Map?;
    if (journal == null) return;
    if (Money.active != journal['target']) {
      final restore = <dynamic, Expense>{};
      (journal['rows'] as Map).forEach((key, values) {
        final row = _box.get(key);
        if (row != null) restore[key] = _copy(row, values[0], values[1]);
      });
      await _box.putAll(restore);
      await _box.flush();
    }
    await _settings.delete(_pending);
  }

  Future<void> apply() async {
    if (_busy ||
        Money.active != source ||
        _settings.containsKey(_pending) ||
        LocalStorageService.getExpenses().length != count) {
      throw StateError('Refresh currency preview');
    }
    for (final entry in _before.entries) {
      final row = _box.get(entry.key);
      if (row == null ||
          row.currencyCode != entry.value.currencyCode ||
          row.amount != entry.value.amount ||
          row.type != entry.value.type) {
        throw StateError('Records changed');
      }
      _after[entry.key] = _copy(row, target, _after[entry.key]!.amount);
    }
    _busy = true;
    try {
      await _settings.put(_pending, {
        'target': target,
        'rows':
            _before.map((key, e) => MapEntry(key, [e.currencyCode, e.amount]))
      });
      await _settings.flush();
      await _box.putAll(_after);
      await _box.flush();
      await Money.select(target);
      await _settings.flush();
      await _settings.delete(_pending);
    } catch (_) {
      await recover();
      if (Money.active != target) rethrow;
    } finally {
      _busy = false;
    }
  }
}
