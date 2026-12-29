import '../services/local_backups.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../services/backup.dart';
import '../services/vault.dart';

enum _Action { local, manage, export, copy, restore }

class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  bool? locked;
  String? message;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    lock('locked');
  }

  Future<void> lock(String method) async {
    try {
      final value = await security.invokeMethod<bool>(method);
      if (mounted) {
        setState(() {
          locked = value;
          message = null;
        });
      }
    } on PlatformException {
      if (mounted) {
        setState(() =>
            message = 'Set up a device screen lock in Android settings first.');
      }
    }
  }

  Future<String?> password(bool create, {bool external = false}) async {
    var secret = '', verify = '';
    String? error;
    return showDialog<String>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                    scrollable: true,
                    title:
                        Text(create ? 'Protect this backup' : 'Unlock backup'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(create
                          ? 'Save this password separately. Without it you cannot recover this backup, even on this phone.'
                          : 'Enter the password used when this file was created.'),
                      TextField(
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                              labelText: 'Backup password'),
                          onChanged: (s) => secret = s),
                      if (create)
                        TextField(
                            obscureText: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                                labelText: 'Repeat password'),
                            onChanged: (s) => verify = s),
                      if (error != null)
                        Text(error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () {
                            if (secret.trim().length < 12) {
                              update(
                                  () => error = 'Use at least 12 characters.');
                              return;
                            }
                            if (create && secret != verify) {
                              update(() => error = 'Passwords do not match.');
                              return;
                            }
                            Navigator.pop(dialog, secret);
                          },
                          child: Text(create
                              ? (external ? 'Choose storage' : 'Save on phone')
                              : 'Verify')),
                    ])));
  }

  Future<Uint8List?> chooseBackup(LocalBackups store,
      {bool copy = false}) async {
    final ids = await store.list();
    if (!mounted) return null;
    if (ids.isEmpty) {
      message = 'No backups saved on this phone yet.';
      return null;
    }
    final selected = await showDialog<int>(
        context: context,
        builder: (dialog) =>
            SimpleDialog(title: const Text('Backups on this phone'), children: [
              for (final id in ids)
                ListTile(
                  title: Text(DateFormat.yMMMd()
                      .add_jms()
                      .format(DateTime.fromMicrosecondsSinceEpoch(id))),
                  subtitle: Text(copy
                      ? 'Verify and copy this file'
                      : 'Tap to verify and restore'),
                  onTap: () => Navigator.pop(dialog, id),
                  trailing: copy
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Delete backup',
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                                context: dialog,
                                builder: (c) => AlertDialog(
                                        title:
                                            const Text('Delete this backup?'),
                                        content: const Text(
                                            'This permanently removes the selected backup. Your current records will stay on this phone.'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, false),
                                              child: const Text('Cancel')),
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, true),
                                              child: const Text('Delete'))
                                        ]));
                            if (confirmed == true && dialog.mounted) {
                              Navigator.pop(dialog, -id);
                            }
                          }),
                )
            ]));
    if (selected == null) return null;
    if (selected < 0) {
      await store.delete(-selected);
      message = 'Backup deleted.';
      return null;
    }
    return store.read(selected);
  }

  Future<void> sendEncrypted(Uint8List output) async {
    if (!mounted) return;
    final saved = await security.invokeMethod<bool>('exportBackup', output);
    message = saved == true
        ? 'File written. Confirm sync in your storage app before relying on this copy.'
        : 'Save canceled.';
  }

  Future<void> transfer(_Action action) async {
    final create = action == _Action.local || action == _Action.export;
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    var failure = 'Could not access the file. Check storage and try again.';
    try {
      Uint8List? bytes;
      if (action == _Action.restore) {
        bytes = await security.invokeMethod<Uint8List>('importBackup');
      } else if (!create) {
        bytes = await chooseBackup(await LocalBackups.open(),
            copy: action == _Action.copy);
      }
      if (!mounted || (!create && bytes == null)) return;
      final secret = await password(create, external: action == _Action.export);
      if (!mounted || secret == null) return;
      if (create) {
        final data = await Vault.snapshot();
        final output = await Backup.encode(data, secret);
        if (action == _Action.export) {
          await sendEncrypted(output);
          return;
        }
        await (await LocalBackups.open()).save(output);
        message = 'Encrypted backup saved privately on this phone.';
      } else {
        failure =
            'Incorrect password, damaged file or unsupported backup. No changes made.';
        final data = await Backup.decode(bytes!, secret);
        if (!mounted) return;
        if (action == _Action.copy) {
          failure =
              'Could not write the encrypted file. Check the destination.';
          await sendEncrypted(bytes);
          return;
        }
        final rows = data['rows'] as List;
        final receipts =
            rows.where((r) => r[7] != null && r[7] != 'missing').length;
        final ok = await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
                    scrollable: true,
                    title: const Text('Replace all local records?'),
                    content: Text(
                        'Verified backup\n${rows.length} transactions · $receipts receipts\nSelected currency: ${data["active"]}\n\nThis replaces transactions in every currency, receipts, custom categories and currency settings. Make a local backup first. This cannot be undone.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: const Text('Replace all'))
                    ]));
        if (ok != true || !mounted) return;
        failure =
            'Restore failed. Restart MyBudget and verify your existing records.';
        await Vault.install(data);
        PaintingBinding.instance.imageCache.clear();
        runApp(MyApp(key: UniqueKey()));
      }
    } catch (e) {
      message = create && e is FormatException ? e.message : failure;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !busy,
      child: Scaffold(
          appBar: AppBar(title: const Text('Security & backups')),
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(18), children: [
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('App lock'),
                subtitle: const Text(
                    'Use your Android screen lock when opening or returning to MyBudget.'),
                value: locked ?? false,
                onChanged:
                    busy || locked == null ? null : (_) => lock('toggle')),
            const Divider(height: 32),
            Text('Encrypted backup',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
                'Save all currencies, transactions, receipts and custom categories in one password-protected file. Local backups stay on this phone and are lost if you uninstall, clear storage or lose the phone.'),
            const SizedBox(height: 12),
            const Text(
                'Maximum file size 24 MB, including up to 15 MB of receipt images. Reports are available only as in-app previews.'),
            const SizedBox(height: 20),
            FilledButton.icon(
                icon: const Icon(Icons.save_alt),
                onPressed: busy ? null : () => transfer(_Action.local),
                label: const Text('Create encrypted backup')),
            OutlinedButton.icon(
                icon: const Icon(Icons.restore),
                onPressed: busy ? null : () => transfer(_Action.manage),
                label: const Text('Manage local backups')),
            const Divider(height: 32),
            Text('Back up to your storage',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
                'Choose your account and folder in Android’s file picker. Google Drive, OneDrive and other locations appear when supported by their installed apps. Only the encrypted file leaves MyBudget. No automatic sync. Keep your password to restore on another phone.'),
            const SizedBox(height: 12),
            FilledButton.icon(
                icon: const Icon(Icons.cloud_upload_outlined),
                onPressed: busy ? null : () => transfer(_Action.export),
                label: const Text('Save full budget backup')),
            OutlinedButton.icon(
                icon: const Icon(Icons.file_copy_outlined),
                onPressed: busy ? null : () => transfer(_Action.copy),
                label: const Text('Copy a local backup file')),
            OutlinedButton.icon(
                icon: const Icon(Icons.cloud_download_outlined),
                onPressed: busy ? null : () => transfer(_Action.restore),
                label: const Text('Restore from storage')),
            if (busy) const LinearProgressIndicator(),
            if (message != null)
              Semantics(liveRegion: true, child: Text(message!)),
          ]))));
}
