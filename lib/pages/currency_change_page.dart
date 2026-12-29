import 'package:flutter/material.dart';
import '../services/currency_change.dart';
import '../services/money.dart';

enum _Choice { view, relabel, convert }

class CurrencyChangePage extends StatefulWidget {
  const CurrencyChangePage(this.target, {super.key});
  final String target;
  @override
  State<CurrencyChangePage> createState() => _CurrencyChangePageState();
}

class _CurrencyChangePageState extends State<CurrencyChangePage> {
  final source = Money.active;
  String get target => widget.target;
  _Choice choice = _Choice.view;
  String rate = '';
  bool busy = false;
  String? error;

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    CurrencyChange? plan;
    if (choice != _Choice.view) {
      try {
        plan = CurrencyChange(target,
            rate: choice == _Choice.convert ? rate : null);
      } on FormatException catch (e) {
        setState(() => error = e.message);
        return;
      }
      final p = plan;
      String total(double old, double next) =>
          '${Money.format(old, source)} → ${Money.format(next, target)}';
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                title: Text('Update ${p.count} transactions?'),
                scrollable: true,
                content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(choice == _Choice.convert
                          ? '1 $source = ${rate.trim()} $target'
                          : 'Keep every amount unchanged.'),
                      const SizedBox(height: 16),
                      const Text('Income'),
                      Text(total(p.income, p.newIncome)),
                      const SizedBox(height: 12),
                      const Text('Expenses'),
                      Text(total(p.spending, p.newSpending)),
                      const SizedBox(height: 16),
                      if (p.existing > 0)
                        Text(
                            '${p.existing} existing $target entries will remain unchanged and appear alongside these records.\n'),
                      Text(
                          'This changes all $source records across all dates. Switching back will not undo it.'),
                    ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Update records')),
                ],
              ));
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (plan == null) {
        await Money.select(target);
      } else {
        await plan.apply();
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error =
              'Could not complete the change. Restart MyBudget and check your records.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget option(_Choice value, String title, String description) =>
        RadioListTile<_Choice>(
            contentPadding: EdgeInsets.zero,
            value: value,
            title: Text(title),
            subtitle: Text(description));
    return PopScope(
        canPop: !busy,
        child: Scaffold(
            appBar: AppBar(title: Text('$source → $target')),
            body: SafeArea(
                child: RadioGroup<_Choice>(
                    groupValue: choice,
                    onChanged: (next) {
                      if (busy || next == null) return;
                      setState(() {
                        choice = next;
                        error = null;
                      });
                    },
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
                      Text('What should happen to your $source records?',
                          style: Theme.of(context).textTheme.titleLarge),
                      option(_Choice.view, 'Switch view only',
                          'Show $target and use it for new entries. Keep existing records in their original currencies.'),
                      option(_Choice.relabel, 'Change currency only',
                          'Use this if amounts were already in $target. For example, 100 $source becomes 100 $target.'),
                      option(_Choice.convert, 'Convert amounts',
                          'Apply one rate to every $source income and expense, including past dates.'),
                      if (choice == _Choice.convert) ...[
                        const SizedBox(height: 12),
                        TextField(
                            enabled: !busy,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                                labelText: '$target per 1 $source',
                                prefixText: '1 $source = ',
                                suffixText: target,
                                border: const OutlineInputBorder()),
                            onChanged: (value) => setState(() {
                                  rate = value;
                                  error = null;
                                })),
                        const SizedBox(height: 8),
                        Text(
                            'Enter your own rate. Each amount is rounded to ${Money.digits(target)} decimal places. No live or historical rates are fetched.'),
                      ],
                      if (choice != _Choice.view)
                        const Padding(
                            padding: EdgeInsets.only(top: 16),
                            child: Text(
                                'Create a local backup in Settings before changing the original amounts.')),
                      if (error != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(error!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error))),
                      const SizedBox(height: 20),
                      FilledButton(
                          onPressed: busy ? null : submit,
                          child: Text(busy
                              ? 'Saving…'
                              : choice == _Choice.view
                                  ? 'Switch to $target'
                                  : 'Review changes')),
                    ])))));
  }
}

