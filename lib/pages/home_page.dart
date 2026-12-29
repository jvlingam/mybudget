import '../services/money.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';
import '../services/local_storage_service.dart';
import 'compare_months_page.dart';
import 'about_page.dart';
import 'expense_form.dart';
import 'export_page.dart';
import 'expense_details.dart';
import 'analytics_page.dart';
import 'settings_page.dart';
import 'manage_categories.dart';

class HomePage extends StatefulWidget {
  final ValueNotifier<String> currencyNotifier;
  final GlobalKey<ScaffoldState> scaffoldKey;

  const HomePage({
    super.key,
    required this.currencyNotifier,
    required this.scaffoldKey,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Expense> _expenses = [];
  double _monthlyIncome = 0, _monthlyExpenses = 0;
  DateTime _month = DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.currencyNotifier.addListener(_loadExpenses);
    _loadExpenses();
  }

  @override
  void dispose() {
    widget.currencyNotifier.removeListener(_loadExpenses);
    super.dispose();
  }

  void _loadExpenses() {
    final expenses = LocalStorageService.getExpenses();

    // Sort expenses by date descending
    expenses.sort((a, b) => b.date.compareTo(a.date));

    final now = DateTime.now();
    final currentMonthExpenses = expenses
        .where((e) => e.date.year == now.year && e.date.month == now.month);

    double monthlyIncome = currentMonthExpenses
        .where((e) => e.type == ExpenseType.income)
        .fold(0.0, (sum, e) => sum + e.amount);

    double monthlyExpense = currentMonthExpenses
        .where((e) => e.type == ExpenseType.expense)
        .fold(0.0, (sum, e) => sum + e.amount);

    setState(() {
      _expenses = expenses;
      _month = now;
      _monthlyIncome = monthlyIncome;
      _monthlyExpenses = monthlyExpense;
    });
  }

  Future<void> _addOrEditExpense({Expense? existingExpense}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExpenseFormPage(
          existingExpense: existingExpense,
          currencyNotifier: widget.currencyNotifier,
        ),
      ),
    );

    if (result != null && result is Expense) {
      if (existingExpense != null) {
        existingExpense
          ..title = result.title
          ..amount = result.amount
          ..category = result.category
          ..date = result.date;
        await existingExpense.save();
      } else {
        await LocalStorageService.addExpense(result);
      }
      if (mounted) _loadExpenses();
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    await expense.delete();
    if (mounted) _loadExpenses();
  }

  void _openExportPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ExportPage()),
      );
    });
  }

  void _openDetailsPage(Expense expense) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExpenseDetailsPage(
          expense: expense,
          onDelete: () => _deleteExpense(expense),
          onUpdate: (updatedExpense) => _loadExpenses(),
          onEdit: () => _addOrEditExpense(existingExpense: expense),
        ),
      ),
    );
  }

  void _openAnalyticsPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                AnalyticsPage(currencyNotifier: widget.currencyNotifier)),
      );
    });
  }

  void _openSettingsPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SettingsPage(
            themeNotifier: ValueNotifier(ThemeMode.system),
            currencyNotifier: widget.currencyNotifier,
          ),
        ),
      );
    });
  }

  void _openAboutPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AboutPage()),
      );
    });
  }

  void _openCompareMonthsPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CompareMonthsPage()),
      );
    });
  }

  void _openManageCategoriesPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ManageCategoriesPage()),
      );
    });
  }

  Widget _monthlySummary(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final net = _monthlyIncome - _monthlyExpenses;
    final metrics = [
      ('Income', _monthlyIncome, Icons.south_west_rounded, Colors.green),
      ('Expenses', _monthlyExpenses, Icons.north_east_rounded, Colors.red),
      (
        'Net',
        net,
        Icons.account_balance_wallet_outlined,
        net < 0 ? Colors.red : Colors.blue
      ),
    ];
    final code = Money.active;
    final amounts = [
      for (final metric in metrics)
        Money.format(metric.$2).replaceFirst(code, '').trim()
    ];
    final labelStyle = theme.textTheme.labelLarge!;
    final amountStyle =
        theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.bold);
    final codeStyle = theme.textTheme.labelSmall!;
    const gap = 8.0;
    return LayoutBuilder(builder: (context, constraints) {
      final width = (constraints.maxWidth - 2 * gap) / 3;
      // Check actual localized text at the user's font scale before laying out a row.
      bool fits(String text, TextStyle style) {
        final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context))
          ..layout();
        final ok = painter.width.ceil() <= width - 16;
        painter.dispose();
        return ok;
      }

      final horizontal = width >= 94 &&
          fits(code, codeStyle) &&
          metrics.every((m) => fits(m.$1, labelStyle)) &&
          amounts.every((value) => fits(value, amountStyle));
      Widget tile(int i) {
        final (label, value, icon, palette) = metrics[i];
        final ink = dark ? palette.shade100 : palette.shade900;
        return Semantics(
          label: '$label, ${Money.format(value)}',
          excludeSemantics: true,
          child: Container(
            width: horizontal ? width : constraints.maxWidth,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
                color: Color.alphaBlend(
                    palette.withValues(alpha: dark ? 0.19 : 0.10),
                    theme.colorScheme.surface),
                borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Icon(icon, color: ink, size: 20),
              const SizedBox(height: 4),
              Text(label, style: labelStyle.copyWith(color: ink)),
              const SizedBox(height: 8),
              Text(code, style: codeStyle.copyWith(color: ink)),
              Text(amounts[i],
                  textAlign: TextAlign.center,
                  style: amountStyle.copyWith(color: ink)),
            ]),
          ),
        );
      }

      return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(DateFormat.yMMMM().format(_month),
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            Flex(
                direction: horizontal ? Axis.horizontal : Axis.vertical,
                mainAxisSize: MainAxisSize.min,
                spacing: gap,
                children: List.generate(metrics.length, tile)),
          ]));
    });
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.currencyNotifier.value;

    return Scaffold(
      appBar: AppBar(
        title: Text('MyBudget · $currency'),
        centerTitle: true,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.description_outlined),
            tooltip: 'Local reports',
            onPressed: () {
              Navigator.push(
                context, // use `context` here, NOT widget.scaffoldKey.currentContext
                MaterialPageRoute(builder: (_) => const ExportPage()),
              );
            },
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor,
              ),
              child: const Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  'MyBudget Tracker',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.home),
              title: const Text('Home'),
              onTap: () {
                Navigator.pop(context);
                // No navigation needed - already home
              },
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart),
              title: const Text('Analytics'),
              onTap: _openAnalyticsPage,
            ),
            ListTile(
              leading: const Icon(Icons.compare_arrows),
              title: const Text('Compare Months'),
              onTap: _openCompareMonthsPage,
            ),
            ListTile(
              leading: const Icon(Icons.category),
              title: const Text('Manage Categories'),
              onTap: _openManageCategoriesPage,
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Local reports'),
              onTap: _openExportPage,
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Settings'),
              onTap: _openSettingsPage,
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('About'),
              onTap: _openAboutPage,
            ),
          ],
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: _expenses.isEmpty ? 2 : _expenses.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _monthlySummary(context);
          if (_expenses.isEmpty) {
            return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No transactions yet.')));
          }
          final e = _expenses[index - 1];
          return Card(
            margin: const EdgeInsets.symmetric(vertical: 6),
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListTile(
              leading: Icon(
                e.type == ExpenseType.income
                    ? Icons.arrow_downward
                    : Icons.arrow_upward,
                color: e.type == ExpenseType.income ? Colors.green : Colors.red,
              ),
              title: Text('${e.title} (${e.category})'),
              subtitle: Text(
                '${Money.format(e.amount)} • ${DateFormat.yMMMd().format(e.date)}',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => _deleteExpense(e),
                tooltip: 'Delete Expense',
              ),
              onTap: () => _openDetailsPage(e),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditExpense(),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
        tooltip: 'Add Expense',
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}
