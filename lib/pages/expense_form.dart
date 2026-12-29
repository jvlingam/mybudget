import '../services/vault.dart';
import '../shared_widgets/receipt_image.dart';
import 'currency_converter.dart';
import 'currency_picker.dart';
import '../services/money.dart';
import '../services/currency_catalog.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../models/expense.dart';
import '../services/local_storage_service.dart';
import '../shared_widgets/custom_text_field.dart';
import '../shared_widgets/date_picker_field.dart';
import '../shared_widgets/category_dropdown.dart';
import '../shared_widgets/primary_button.dart';
import '../shared_widgets/snackbar_helper.dart';

class ExpenseFormPage extends StatefulWidget {
  final Expense? existingExpense;
  final ValueNotifier<String>? currencyNotifier;

  const ExpenseFormPage({
    super.key,
    this.existingExpense,
    this.currencyNotifier,
  });

  @override
  State<ExpenseFormPage> createState() => _ExpenseFormPageState();
}

class _ExpenseFormPageState extends State<ExpenseFormPage> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  String? _attachment;

  DateTime _selectedDate = DateTime.now();
  String? _selectedCategory;
  String _selectedType = ExpenseType.expense.name;

  late String currency;
  @override
  void initState() {
    super.initState();
    currency = Money.active;
    if (widget.existingExpense != null) {
      final e = widget.existingExpense!;
      _titleController.text = e.title;
      _amountController.text =
          e.amount.toString().replaceFirst(RegExp(r'\.0$'), '');
      _selectedDate = e.date;
      _selectedCategory = e.category;
      _selectedType = e.type.name;
      _notesController.text = e.notes;
      if (e.attachmentPath != null && e.attachmentPath!.isNotEmpty) {
        _attachment = e.attachmentPath;
      }
    } else {
      // Load from Hive category box
      final categories = CategoryService.getCategories();

      if (categories.isNotEmpty) {
        _selectedCategory = categories.first;
      } else {
        _selectedCategory = 'Other'; // fallback
      }
    }
  }

  Future<void> _convert() async {
    FocusScope.of(context).unfocus();
    final source = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => CurrencyPicker(currency, forConversion: true)));
    if (!mounted || source == null) return;
    final result = await Navigator.push<double>(
        context,
        MaterialPageRoute(
            builder: (_) => CurrencyConverter(
                source: source,
                target: currency,
                initialAmount: _amountController.text)));
    if (!mounted || result == null) return;
    _amountController.text = result.toStringAsFixed(Money.digits(currency));
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final amount = Money.parse(_amountController.text, currency);

    if (title.isEmpty || amount == null) {
      SnackbarHelper.showError(context,
          'Enter a title and positive $currency amount with up to ${Money.digits(currency)} decimal places');
      return;
    }

    final now = DateTime.now();
    final fullDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      now.hour,
      now.minute,
      now.second,
    );

    if (widget.existingExpense != null) {
      final e = widget.existingExpense!;
      e
        ..currencyCode = currency
        ..title = title
        ..amount = amount
        ..date = fullDateTime
        ..category = _selectedCategory ?? 'Other'
        ..type = _selectedType == ExpenseType.income.name
            ? ExpenseType.income
            : ExpenseType.expense
        ..notes = _notesController.text.trim()
        ..attachmentPath = _attachment;

      await e.save();
      if (!mounted) return;
      Navigator.pop(context, e);
    } else {
      final newExpense = Expense(
        currencyCode: currency,
        title: title,
        amount: amount,
        date: _selectedDate,
        category: _selectedCategory ?? 'Other',
        type: _selectedType == ExpenseType.income.name
            ? ExpenseType.income
            : ExpenseType.expense,
        notes: _notesController.text.trim(),
        attachmentPath: _attachment,
      );

      Navigator.pop(context, newExpense);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingExpense != null;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Expense' : 'Add Expense'),
        centerTitle: true,
        elevation: 1,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Income / Expense Toggle
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            setState(
                                () => _selectedType = ExpenseType.income.name);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                _selectedType == ExpenseType.income.name
                                    ? Colors.green
                                    : Colors.grey[200],
                            foregroundColor:
                                _selectedType == ExpenseType.income.name
                                    ? Colors.white
                                    : Colors.black,
                          ),
                          child: const Text('Income'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            setState(
                                () => _selectedType = ExpenseType.expense.name);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                _selectedType == ExpenseType.expense.name
                                    ? Colors.red
                                    : Colors.grey[200],
                            foregroundColor:
                                _selectedType == ExpenseType.expense.name
                                    ? Colors.white
                                    : Colors.black,
                          ),
                          child: const Text('Expense'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Form Fields
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      CustomTextField(
                        controller: _titleController,
                        label: 'Title',
                        icon: Icons.title,
                      ),
                      const SizedBox(height: 12),
                      CategoryDropdown(
                        selectedCategory: _selectedCategory ?? 'Other',
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedCategory = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      DatePickerField(
                        selectedDate: _selectedDate,
                        onDateSelected: (date) =>
                            setState(() => _selectedDate = date),
                      ),
                      const SizedBox(height: 12),
                      CustomTextField(
                        controller: _amountController,
                        label: 'Amount ($currency)',
                        icon: Icons.payments_outlined,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                      ),
                      Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            icon: const Icon(Icons.currency_exchange),
                            label: Text('Convert to $currency'),
                            onPressed: _convert,
                          )),
                      if (isEditing)
                        DropdownButtonFormField<String>(
                            initialValue: currency,
                            decoration: const InputDecoration(
                                labelText: 'Correct currency (no conversion)'),
                            items: {
                              Money.active,
                              ...Money.custom,
                              ...currencyNames.keys
                            }
                                .map((c) =>
                                    DropdownMenuItem(value: c, child: Text(c)))
                                .toList(),
                            onChanged: (value) =>
                                setState(() => currency = value!)),
                      if (currency != Money.active)
                        Text(
                            'After saving, find this entry under $currency in Settings → Currency.'),
                      const SizedBox(height: 12),
                      CustomTextField(
                        controller: _notesController,
                        label: 'Notes',
                        icon: Icons.note_alt_outlined,
                        keyboardType: TextInputType.multiline,
                        maxLines: 4,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Attachment & Submit
              if (_attachment != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ReceiptImage(_attachment!, height: 150),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.attach_file),
                      label: Text(_attachment != null
                          ? 'Change Attachment'
                          : 'Add Attachment'),
                      onPressed: () async {
                        final picker = ImagePicker();
                        final pickedFile =
                            await picker.pickImage(source: ImageSource.gallery);
                        if (pickedFile == null || !mounted) return;
                        try {
                          final id = Platform.isAndroid
                              ? await Receipts.save(
                                  await pickedFile.readAsBytes())
                              : pickedFile.path;
                          await Receipts.removePickerCopy(pickedFile.path);
                          if (mounted) setState(() => _attachment = id);
                        } catch (_) {
                          if (context.mounted) {
                            SnackbarHelper.showError(
                                context, 'Could not save receipt.');
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PrimaryButton(
                      text: isEditing ? 'Update Expense' : 'Add Expense',
                      onPressed: _submit,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
