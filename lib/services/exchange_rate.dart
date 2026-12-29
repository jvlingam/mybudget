import 'money.dart';

/// Decimal multiplication with one half-up rounding per transaction.
class ExchangeRate {
  final BigInt numerator, denominator;
  ExchangeRate(this.numerator, this.denominator);

  factory ExchangeRate.parse(String input) {
    final text = Money.normalizeDecimal(input);
    if (text.length > 32 || !RegExp(r'^(?:\d+|\d*\.\d+)$').hasMatch(text)) {
      throw const FormatException(
          'Enter a positive rate without grouping separators.');
    }
    final parts = text.split('.');
    final n = BigInt.parse(parts.join());
    if (n == BigInt.zero) {
      throw const FormatException('The rate must be greater than zero.');
    }
    return ExchangeRate(
        n, BigInt.from(10).pow(parts.length == 1 ? 0 : parts.last.length));
  }

  double convert(double value, int digits, {bool inverse = false}) {
    if (!value.isFinite || value <= 0) {
      throw const FormatException('Enter a positive amount.');
    }
    final parts = value.toString().split('e');
    final decimals = parts.first.split('.');
    final exponent = digits +
        (parts.length == 2 ? int.parse(parts.last) : 0) -
        (decimals.length == 2 ? decimals.last.length : 0);
    var n = BigInt.parse(decimals.join()) * (inverse ? denominator : numerator);
    var d = inverse ? numerator : denominator;
    if (exponent >= 0) {
      n *= BigInt.from(10).pow(exponent);
    } else {
      d *= BigInt.from(10).pow(-exponent);
    }
    final units = (n + (d ~/ BigInt.two)) ~/ d;
    if (units == BigInt.zero) {
      throw const FormatException(
          'A converted amount rounds to zero. Check the rate.');
    }
    if (units.toString().length > 15) {
      throw const FormatException(
          'A converted amount is too large to store safely.');
    }
    return units.toDouble() / BigInt.from(10).pow(digits).toDouble();
  }
}
