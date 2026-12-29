import 'package:flutter/material.dart';
import '../services/exchange_rate.dart';
import '../services/money.dart';

class CurrencyConverter extends StatefulWidget {
  final String source, target, initialAmount;
  const CurrencyConverter(
      {super.key,
      required this.source,
      required this.target,
      required this.initialAmount});
  @override
  State<CurrencyConverter> createState() => _CurrencyConverterState();
}

class _CurrencyConverterState extends State<CurrencyConverter> {
  late String amount = widget.initialAmount;
  final rate = TextEditingController();
  bool inverse = false;

  @override
  void dispose() {
    rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.source;
    final to = widget.target;
    final base = inverse ? to : from;
    final quote = inverse ? from : to;
    final value = Money.parse(amount, from);
    double? result;
    String? rateError;
    if (rate.text.isNotEmpty && value != null) {
      try {
        result = ExchangeRate.parse(rate.text)
            .convert(value, Money.digits(to), inverse: inverse);
      } on FormatException catch (e) {
        rateError = e.message;
      }
    }
    const keyboard = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
        appBar: AppBar(title: const Text('Currency converter')),
        body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('$from → $to', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 20),
          TextFormField(
              initialValue: widget.initialAmount,
              keyboardType: keyboard,
              decoration: InputDecoration(
                  labelText: 'Amount ($from)',
                  border: const OutlineInputBorder(),
                  errorMaxLines: 3,
                  errorText: amount.isNotEmpty && value == null
                      ? 'Use a positive amount with up to ${Money.digits(from)} decimal places.'
                      : null),
              onChanged: (input) => setState(() => amount = input)),
          const SizedBox(height: 20),
          TextField(
              controller: rate,
              keyboardType: keyboard,
              decoration: InputDecoration(
                  labelText: '$quote per 1 $base',
                  prefixText: '1 $base = ',
                  suffixText: quote,
                  border: const OutlineInputBorder(),
                  errorMaxLines: 3,
                  errorText: rateError),
              onChanged: (_) => setState(() {})),
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  icon: const Icon(Icons.swap_horiz),
                  label: Text('Enter $base per 1 $quote'),
                  onPressed: () => setState(() {
                        inverse = !inverse;
                        rate.clear();
                      }))),
          const Text(
              'Enter your own exchange rate. This calculator works offline.'),
          const SizedBox(height: 20),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Converted amount'),
                        Text(
                            result == null ? '$to —' : Money.format(result, to),
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 8),
                        const Text(
                            'Only the converted amount goes into this entry. Save the entry to record it.'),
                      ]))),
          const SizedBox(height: 16),
          FilledButton(
              onPressed:
                  result == null ? null : () => Navigator.pop(context, result),
              child: const Text('Use amount')),
        ])));
  }
}
