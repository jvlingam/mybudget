import '../services/money.dart';
// lib/shared_widgets/currency_text.dart

import 'package:flutter/material.dart';

class CurrencyText extends StatelessWidget {
  final double amount;
  final TextStyle? style;
  final String? currencySymbol;

  const CurrencyText({
    super.key,
    required this.amount,
    this.style,
    this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      Money.format(amount, currencySymbol),
      style: style,
    );
  }
}
