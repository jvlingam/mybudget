import 'dart:io';
import 'security_page.dart';
import 'currency_change_page.dart';
import '../services/money.dart';
import 'currency_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/local_storage_service.dart';
import '../shared_widgets/confirmation_dialog.dart';
import '../shared_widgets/snackbar_helper.dart';

class SettingsPage extends StatefulWidget {
  final ValueNotifier<ThemeMode> themeNotifier;
  final ValueNotifier<String> currencyNotifier;

  const SettingsPage({
    super.key,
    required this.themeNotifier,
    required this.currencyNotifier,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _isDarkMode = false;
  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isDarkMode = prefs.getBool('isDarkMode') ?? false;
    });
  }

  Future<void> _saveTheme(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', isDark);
    if (!mounted) return;
    widget.themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
    setState(() => _isDarkMode = isDark);
  }

  Future<void> _clearAllData() async {
    final confirmed = await showConfirmationDialog(
      context,
      title: 'Clear All Data',
      content:
          'Are you sure you want to delete all expenses? This action is irreversible.',
      confirmText: 'Clear',
      cancelText: 'Cancel',
    );

    if (confirmed == true) {
      await LocalStorageService.clearAllExpenses();
      if (!mounted) return;
      SnackbarHelper.showSuccess(context, 'All expenses cleared');
    }
  }

  Future<void> _openCurrencySelector() async {
    final code = await Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => CurrencyPicker(Money.active)));
    if (code == null || code == Money.active) return;
    if (!mounted) return;
    final notifier = widget.currencyNotifier;
    if (LocalStorageService.getExpenses().isEmpty) {
      await Money.select(code);
    } else {
      final changed = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => CurrencyChangePage(code)));
      if (changed != true) return;
    }
    notifier.value = code;
    if (mounted) setState(() {});
  }

  Future<void> _sendEmail({required String subject, String? body}) async {
    final String encodedSubject = Uri.encodeComponent(subject);
    final String encodedBody = Uri.encodeComponent(body ?? '');

    final Uri emailUri = Uri.parse(
      'mailto:jvlingam@gmail.com?subject=$encodedSubject&body=$encodedBody',
    );

    final launched =
        await launchUrl(emailUri, mode: LaunchMode.externalApplication);
    if (mounted && !launched) {
      SnackbarHelper.showError(
        context,
        'No email app found. Please install Gmail or another email client.',
      );
    }
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.grey,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
        elevation: 1,
      ),
      body: ListView(
        children: [
          // Appearance section
          _buildSectionHeader("Appearance"),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: const Text("Dark Mode"),
            trailing: Switch(
              value: _isDarkMode,
              onChanged: _saveTheme,
            ),
          ),
          const Divider(height: 1),

          // Preferences section
          _buildSectionHeader("Preferences"),
          ListTile(
            leading: Icon(Icons.payments_outlined),
            title: const Text("Currency"),
            subtitle: Text('Selected: ${Money.active}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openCurrencySelector,
          ),
          const Divider(height: 1),

          if (Platform.isAndroid)
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Security & backups'),
              subtitle: const Text('App lock and encrypted files'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SecurityPage())),
            ),
          // Support section
          _buildSectionHeader("Support"),
          ListTile(
            leading: const Icon(Icons.email),
            title: const Text("Contact Us"),
            onTap: () => _sendEmail(
              subject: 'Contact Request - MyBudget Tracker App',
            ),
          ),
          const Divider(height: 1),

          ListTile(
            leading: const Icon(Icons.feedback),
            title: const Text("Submit Feedback"),
            onTap: () => _sendEmail(
              subject: 'User Feedback - MyBudget Tracker App',
            ),
          ),
          const Divider(height: 1),

          ListTile(
            leading: const Icon(Icons.bug_report),
            title: const Text("Report a Bug"),
            onTap: () => _sendEmail(
              subject: 'Bug Report - MyBudget Tracker App',
              body:
                  'Please describe the issue you faced:\n\nSteps to reproduce:\n1. \n2. \n\nExpected result:\n\nActual result:\n',
            ),
          ),
          const Divider(height: 1),

          // Danger zone section
          _buildSectionHeader("Danger Zone"),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text(
              "Clear All Expenses",
              style: TextStyle(color: Colors.red),
            ),
            onTap: _clearAllData,
          ),
        ],
      ),
    );
  }
}
