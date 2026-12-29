import '../services/money.dart';
import 'package:printing/printing.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:csv/csv.dart';
import 'package:month_picker_dialog/month_picker_dialog.dart';

import '../models/expense.dart';
import '../services/local_storage_service.dart';
import '../shared_widgets/primary_button.dart';
import '../shared_widgets/empty_state_widget.dart';

class ExportPage extends StatefulWidget {
  const ExportPage({super.key});

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  List<Expense> _allExpenses = [];
  List<Expense> _filteredExpenses = [];
  List<String> _allCategories = ['All'];

  String? _selectedCategory;
  DateTime? _selectedMonth;

  @override
  void initState() {
    super.initState();
    _allExpenses = LocalStorageService.getExpenses();
    _filteredExpenses = _allExpenses;
    _loadCategories();
  }

  void _loadCategories() {
    final dynamicCategories = CategoryService.getCategories();
    setState(() {
      _allCategories = ['All', ...dynamicCategories];
    });
  }

  void _applyFilters() {
    setState(() {
      _filteredExpenses = _allExpenses.where((e) {
        bool matchMonth = true;
        bool matchCategory = true;

        if (_selectedMonth != null) {
          matchMonth = e.date.year == _selectedMonth!.year &&
              e.date.month == _selectedMonth!.month;
        }

        if (_selectedCategory != null && _selectedCategory!.isNotEmpty) {
          matchCategory = e.category == _selectedCategory;
        }

        return matchMonth && matchCategory;
      }).toList();
    });
  }

  void _clearFilters() {
    setState(() {
      _selectedCategory = null;
      _selectedMonth = null;
      _filteredExpenses = _allExpenses;
    });
    _applyFilters(); // Reapply after clearing
  }

  Future<void> _exportCSV() async {
    final rows = [
      ['Title', 'Amount', 'Currency', 'Type', 'Date', 'Category'],
      ..._filteredExpenses.map((e) => [
            e.title,
            e.amount.toString(),
            Money.active,
            e.type.name,
            DateFormat.yMd().format(e.date),
            e.category,
          ]),
    ];

    final csv = const ListToCsvConverter().convert(rows);
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('CSV preview')),
                body: SafeArea(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Text(csv,
                                style: const TextStyle(
                                    fontFamily: 'monospace'))))))));
  }

  Future<void> _exportPDF() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Text('Expense Report', style: pw.TextStyle(fontSize: 24)),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: [
              'Title',
              'Amount',
              'Currency',
              'Type',
              'Date',
              'Category'
            ],
            data: _filteredExpenses.map((e) {
              return [
                e.title,
                e.amount.toString(),
                Money.active,
                e.type.name,
                DateFormat.yMd().format(e.date),
                e.category
              ];
            }).toList(),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    if (!mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('PDF preview')),
                body: PdfPreview(
                    build: (_) => bytes,
                    allowPrinting: false,
                    allowSharing: false,
                    canChangeOrientation: false,
                    canChangePageFormat: false,
                    canDebug: false,
                    useActions: false))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Local reports'),
        centerTitle: true,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt_off),
            tooltip: 'Clear Filters',
            onPressed: _clearFilters,
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Month Filter
            ListTile(
              title: Text(
                _selectedMonth == null
                    ? 'Select Month'
                    : DateFormat.yMMM().format(_selectedMonth!),
              ),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showMonthPicker(
                  context: context,
                  initialDate: _selectedMonth ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _selectedMonth = picked);
                  _applyFilters();
                }
              },
            ),

            const SizedBox(height: 12),

            // Category Dropdown (shared widget)

            DropdownButtonFormField<String>(
              initialValue: _selectedCategory ?? 'All',
              decoration: const InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(Icons.category),
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              ),
              items: _allCategories.map((cat) {
                return DropdownMenuItem(
                  value: cat,
                  child: Text(cat),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _selectedCategory = val == 'All' ? null : val;
                  _applyFilters();
                });
              },
            ),

            const SizedBox(height: 24),

            // Export Buttons (shared PrimaryButton)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                PrimaryButton(
                  text: 'View CSV',
                  icon: Icons.file_copy,
                  onPressed: _filteredExpenses.isEmpty
                      ? null
                      : () async {
                          await _exportCSV();
                        },
                ),
                PrimaryButton(
                  text: 'View PDF',
                  icon: Icons.picture_as_pdf,
                  onPressed: _filteredExpenses.isEmpty
                      ? null
                      : () async {
                          await _exportPDF();
                        },
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Expense Count
            Text(
              'Filtered Expenses: ${_filteredExpenses.length}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            // Filtered List
            Expanded(
              child: _filteredExpenses.isEmpty
                  ? const EmptyStateWidget(message: 'No expenses found.')
                  : ListView.builder(
                      itemCount: _filteredExpenses.length,
                      itemBuilder: (_, i) {
                        final e = _filteredExpenses[i];
                        return ListTile(
                          title: Text('${e.title} (${e.category})'),
                          subtitle: Text(
                            '${Money.format(e.amount)} • ${DateFormat.yMMMd().format(e.date)}',
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
