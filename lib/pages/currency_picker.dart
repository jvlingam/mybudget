import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/currency_catalog.dart';
import '../services/money.dart';

class CurrencyPicker extends StatefulWidget {
  final String current;
  const CurrencyPicker(this.current, {super.key});
  @override
  State<CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<CurrencyPicker> {
  String query = '';
  late final codes = {
    widget.current,
    Money.original,
    ...Money.custom,
    ...currencyNames.keys
  }.toList();
  late final search = {
    for (final code in codes)
      code: [
        code,
        currencyNames[code] ?? 'Custom',
        NumberFormat.simpleCurrency(name: code).currencySymbol,
        for (final entry in regionCurrencies.entries)
          if (entry.value == code) regionNames[entry.key] ?? '',
      ].join(' ').toLowerCase()
  };

  @override
  Widget build(BuildContext context) {
    final matches = codes.where((c) => search[c]!.contains(query)).toList();
    final proposed = query.toUpperCase();
    return Scaffold(
        appBar: AppBar(title: const Text('Select currency')),
        body: SafeArea(
            child: Column(children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Country, currency, code or symbol'),
                  onChanged: (value) =>
                      setState(() => query = value.trim().toLowerCase()))),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                  'Reports and history show one currency at a time. Switching back restores the previous view. No conversion is applied. Enter a new three-letter code to add a custom currency.')),
          if (RegExp(r'^[A-Z]{3}$').hasMatch(proposed) &&
              !codes.contains(proposed))
            ListTile(
                leading: const Icon(Icons.add),
                title: Text('Add $proposed (2 decimal places)'),
                onTap: () => Navigator.pop(context, proposed)),
          Expanded(
              child: ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) {
                    final code = matches[i];
                    return ListTile(
                        title: Text(code),
                        subtitle:
                            Text(currencyNames[code] ?? 'Custom currency'),
                        trailing: code == widget.current
                            ? const Icon(Icons.check)
                            : null,
                        onTap: () => Navigator.pop(context, code));
                  }))
        ])));
  }
}
