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
  double _monthlyBalance = 0.0;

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
      _monthlyBalance = monthlyIncome - monthlyExpense;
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
      _loadExpenses();
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    await expense.delete();
    _loadExpenses();
  }

  void _openExportPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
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
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AboutPage()),
      );
    });
  }

  void _openCompareMonthsPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CompareMonthsPage()),
      );
    });
  }

  void _openManageCategoriesPage() {
    Navigator.pop(context); // Close drawer
    Future.delayed(const Duration(milliseconds: 250), () {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ManageCategoriesPage()),
      );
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
            icon: const Icon(Icons.download),
            tooltip: 'Export Data',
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
              leading: const Icon(Icons.download),
              title: const Text('Export Data'),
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
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Monthly net',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      Money.format(_monthlyBalance),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: _monthlyBalance >= 0 ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _expenses.isEmpty
                  ? const Center(
                      child: Text(
                        'No expenses added yet.',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _expenses.length,
                      itemBuilder: (_, i) {
                        final e = _expenses[i];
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
                              color: e.type == ExpenseType.income
                                  ? Colors.green
                                  : Colors.red,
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
            ),
          ],
        ),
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
