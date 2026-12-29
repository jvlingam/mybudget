import 'dart:ui';
import 'package:hive/hive.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'currency_catalog.dart';

class Money {
  static const legacy = {
    '₹': 'INR',
    r'$': 'USD',
    '€': 'EUR',
    '£': 'GBP',
    '¥': 'JPY',
    '₽': 'RUB'
  };
  static late Box _settings;
  static String active = 'INR';
  static String original = 'INR';
  static String locale = 'en_IN';
  static final custom = <String>{};

  static Future<void> initialize(Locale device, bool hasHistory) async {
    final tag = device.toString();
    locale = NumberFormat.localeExists(tag)
        ? tag
        : NumberFormat.localeExists(device.languageCode)
            ? device.languageCode
            : 'en_US';
    _settings = await Hive.openBox('moneySettings');
    final old = (await SharedPreferences.getInstance()).getString('currency');
    original = _settings.get('original') ??
        legacy[old] ??
        (hasHistory ? 'INR' : regionCurrencies[device.countryCode] ?? 'INR');
    // Freeze the legacy unit before allowing changes, without rewriting old rows.
    if (!_settings.containsKey('original')) {
      await _settings.put('original', original);
    }
    active = _settings.get('active') ?? original;
    custom
      ..clear()
      ..addAll((_settings.get('custom') as List? ?? []).cast<String>());
  }

  static Future<void> select(String code) async {
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) throw ArgumentError(code);
    if (!currencyNames.containsKey(code) && !custom.contains(code)) {
      await _settings.put('custom', [...custom, code]);
      custom.add(code);
    }
    await _settings.put('active', code);
    active = code;
  }

  static int digits(String code) {
    if ('BIF CLP DJF GNF ISK JPY KMF KRW PYG RWF UGX VND VUV XAF XOF XPF'
        .split(' ')
        .contains(code)) {
      return 0;
    }
    if ('BHD IQD JOD KWD LYD OMR TND'.split(' ').contains(code)) return 3;
    return 2;
  }

  static final _formats = <String, NumberFormat>{};
  static String format(double value, [String? unit]) {
    final code = unit ?? active;
    final fmt = _formats.putIfAbsent(
        '$locale/$code',
        () => NumberFormat.currency(
            locale: locale,
            name: code,
            symbol: code,
            decimalDigits: digits(code)));
    return fmt
        .format(value)
        .replaceFirstMapped(RegExp(r'([A-Z]{3})(?=\d)'), (m) => '${m[1]} ');
  }

  static String normalizeDecimal(String input) {
    final symbols = NumberFormat.decimalPattern(locale).symbols;
    var text = input.trim();
    final zero = symbols.ZERO_DIGIT.codeUnitAt(0);
    for (var i = 0; i < 10; i++) {
      text = text.replaceAll(String.fromCharCode(zero + i), '$i');
    }
    return text.replaceAll(symbols.DECIMAL_SEP, '.');
  }

  static double? parse(String input, String code) {
    final text = normalizeDecimal(input);
    if (!RegExp(r'^(?:\d+|\d*\.\d+)$').hasMatch(text)) return null;
    if (text.contains('.') && text.split('.').last.length > digits(code)) {
      return null;
    }
    final value = double.tryParse(text);
    return value != null && value.isFinite && value > 0 ? value : null;
  }
}
