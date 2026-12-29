import 'package:cryptography/cryptography.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../models/expense.dart';
import 'currency_change.dart';
import 'local_storage_service.dart';
import 'money.dart';

const security = MethodChannel('mybudget/private');

class Receipts {
  static LazyBox<Uint8List> get box => Hive.lazyBox<Uint8List>('receipts');
  static Future<Uint8List?> read(String id) async {
    if (id == 'missing') return null;
    if (!Hive.isBoxOpen('receipts')) return File(id).readAsBytes();
    return box.get(id);
  }

  static Future<String> save(Uint8List bytes) async {
    if (bytes.isEmpty) throw const FormatException('Empty receipt');
    final id = base64UrlEncode(Hive.generateSecureKey());
    await box.put(id, bytes);
    await box.flush();
    return id;
  }

  // Only remove private image-picker copies. Never delete a gallery original.
  static Future<void> removePickerCopy(String path) async {
    if (!Platform.isAndroid) return;
    try {
      final cache =
          await (await getTemporaryDirectory()).resolveSymbolicLinks();
      final source = File(path);
      final actual = await source.resolveSymbolicLinks();
      if (actual.startsWith('$cache/') &&
          await FileSystemEntity.type(path, followLinks: false) ==
              FileSystemEntityType.file) {
        await source.delete();
      }
    } on FileSystemException {
      // A cache eviction can race cleanup.
    }
  }

  static Future<void> prune() async {
    if (!Hive.isBoxOpen('receipts')) return;
    final used = Hive.box<Expense>('expensesBox')
        .values
        .map((e) => e.attachmentPath)
        .toSet();
    final unused = box.keys.where((k) => !used.contains(k)).toList();
    if (unused.isNotEmpty) await box.deleteAll(unused);
  }
}

typedef Snapshot = Map<String, dynamic>;

class Vault {
  static late Directory root;
  static late Uint8List _key;
  static late Locale _locale;
  static File get _marker => File('${root.path}/active.v1');
  static const _boxes = [
    'expensesBox',
    'moneySettings',
    'categoriesBox',
    'receipts'
  ];
  static final _name = RegExp(r'^vault-[0-9]+$');
  static Box<Expense> get _rows => Hive.box<Expense>('expensesBox');

  static Future<void> boot(Locale locale) async {
    final key = await security.invokeMethod<Uint8List>('localKey');
    if (key == null || key.length != 32) throw StateError('Key unavailable');
    await start(await getApplicationDocumentsDirectory(), key, locale);
  }

  static Future<void> start(
      Directory directory, Uint8List key, Locale locale) async {
    root = directory;
    _key = key;
    _locale = locale;
    if (await _marker.exists()) {
      final name = await _marker.readAsString();
      await _open(name);
      await _initialize();
      await Receipts.prune();
      await _cleanup(name);
      return;
    }
    // Never treat a lost marker as a blank installation.
    if (!await Hive.boxExists('expensesBox', path: root.path)) {
      await for (final entry in root.list(followLinks: false)) {
        if (entry is Directory &&
            _name.hasMatch(entry.path.split(Platform.pathSeparator).last)) {
          throw StateError('Missing active database marker');
        }
      }
    }
    await Hive.openBox<Expense>('expensesBox',
        path: root.path, crashRecovery: false);
    await Hive.openBox('categoriesBox', path: root.path, crashRecovery: false);
    await Hive.openBox('moneySettings', path: root.path, crashRecovery: false);
    await _initialize();
    final data = await snapshot(legacy: true);
    await install(data, legacy: true);
  }

  static Future<void> _initialize() async {
    await CategoryService.initialize();
    await Money.initialize(_locale, _rows.isNotEmpty);
    await CurrencyChange.recover();
  }

  static Future<void> _open(String name, {bool create = false}) async {
    if (!_name.hasMatch(name)) {
      throw const FormatException('Invalid database location');
    }
    final path = '${root.path}/$name';
    if (create) {
      await Directory(path).create();
    } else {
      for (final box in _boxes) {
        if (!await Hive.boxExists(box, path: path)) {
          throw StateError('Missing database file');
        }
      }
    }
    final verifier = File('$path/key-check');
    final expected = await Hmac.sha256().calculateMac(
        utf8.encode('MyBudget storage v1/$name'),
        secretKey: SecretKey(_key));
    if (await verifier.exists() &&
        !listEquals(await verifier.readAsBytes(), expected.bytes)) {
      throw StateError('Device key does not match this database');
    }
    HiveCipher cipher() => HiveAesCipher(_key);
    await Hive.openBox<Expense>('expensesBox',
        path: path, encryptionCipher: cipher(), crashRecovery: false);
    await Hive.openBox('categoriesBox',
        path: path, encryptionCipher: cipher(), crashRecovery: false);
    await Hive.openBox('moneySettings',
        path: path, encryptionCipher: cipher(), crashRecovery: false);
    await Hive.openLazyBox<Uint8List>('receipts',
        path: path, encryptionCipher: cipher(), crashRecovery: false);
    if (!create && Hive.box('moneySettings').get('vaultVersion') != 1) {
      throw StateError('Unverified vault');
    }
    if (!await verifier.exists()) {
      await verifier.writeAsBytes(expected.bytes, flush: true);
    }
  }

  static Future<Snapshot> snapshot({bool legacy = false}) async {
    final rows = <List<dynamic>>[];
    var total = 0;
    for (final e in _rows.values) {
      String? receipt = e.attachmentPath == '' ? null : e.attachmentPath;
      if (receipt != null &&
          receipt.isNotEmpty &&
          !legacy &&
          receipt != 'missing') {
        final bytes = await Receipts.read(receipt);
        if (bytes == null) throw StateError('Receipt unavailable');
        total += bytes.length;
        if (total > 15 * 1024 * 1024) {
          throw const FormatException('Receipt data exceeds 15 MB.');
        }
        receipt = base64Encode(bytes);
      }
      rows.add([
        e.key,
        e.title,
        e.amount,
        // Hive persists DateTime at millisecond precision, even for fresh entries.
        DateTime.fromMillisecondsSinceEpoch(e.date.millisecondsSinceEpoch,
                isUtc: e.date.isUtc)
            .toIso8601String(),
        e.category,
        e.type.index,
        e.notes,
        receipt,
        e.currencyCode
      ]);
    }
    return {
      'version': 1,
      'active': Money.active,
      'original': Money.original,
      'custom': Money.custom.toList(),
      'categories': CategoryService.getCustomCategories(),
      'rows': rows
    };
  }

  static void validate(Snapshot data) {
    bool code(dynamic v) => v is String && RegExp(r'^[A-Z]{3}$').hasMatch(v);
    void check(bool ok) {
      if (!ok) throw const FormatException('Invalid backup data');
    }

    check(
        data['version'] == 1 && code(data['active']) && code(data['original']));
    check((data['custom'] as List).every(code));
    check((data['categories'] as List).every((v) => v is String));
    final keys = <int>{};
    for (final r in data['rows'] as List) {
      check(r is List &&
          r.length == 9 &&
          r[0] is int &&
          r[0] >= 0 &&
          r[0] <= 0xffffffff &&
          keys.add(r[0]) &&
          r[1] is String &&
          r[2] is num &&
          r[2].isFinite &&
          r[2] > 0 &&
          r[3] is String &&
          DateTime.tryParse(r[3]) != null &&
          r[4] is String &&
          r[5] is int &&
          (r[5] == 0 || r[5] == 1) &&
          r[6] is String &&
          (r[8] == null || code(r[8])));
      if (r[7] != null && r[7] != 'missing') {
        check(base64Decode(r[7]).isNotEmpty);
      }
    }
  }

  static Future<void> install(Snapshot data, {bool legacy = false}) async {
    if (!legacy) validate(data);
    final prior = legacy ? null : await _marker.readAsString();
    final name =
        'vault-${DateTime.now().microsecondsSinceEpoch}${Random.secure().nextInt(100000)}';
    final source = data['rows'] as List;
    final expected = <int, List<dynamic>>{};
    final receiptSources = <String, String>{};
    await Hive.close();
    try {
      await _open(name, create: true);
      await Hive.box('moneySettings').putAll({
        'vaultVersion': 1,
        'original': data['original'],
        'active': data['active'],
        'custom': List<String>.from(data['custom'])
      });
      await Hive.box('categoriesBox')
          .put('categories', List<String>.from(data['categories']));
      for (final record in source) {
        final r = List<dynamic>.from(record);
        final String? attachment = r[7];
        if (attachment != null &&
            attachment.isNotEmpty &&
            attachment != 'missing') {
          if (legacy && !await File(attachment).exists()) {
            r[7] = 'missing';
          } else {
            final bytes = legacy
                ? await File(attachment).readAsBytes()
                : base64Decode(attachment);
            r[7] = await Receipts.save(bytes);
            receiptSources[r[7]] = attachment;
          }
        }
        expected[r[0]] = r;
        await _rows.put(
            r[0],
            Expense(
                title: r[1],
                amount: (r[2] as num).toDouble(),
                date: DateTime.parse(r[3]),
                category: r[4],
                type: ExpenseType.values[r[5]],
                notes: r[6],
                attachmentPath: r[7],
                currencyCode: r[8]));
      }
      await Hive.close();
      await _open(name);
      await _initialize();
      final verified = await snapshot(legacy: true);
      if (_rows.length != expected.length ||
          verified['active'] != data['active'] ||
          verified['original'] != data['original'] ||
          jsonEncode(verified['custom']) != jsonEncode(data['custom']) ||
          jsonEncode(verified['categories']) !=
              jsonEncode(data['categories'])) {
        throw StateError('Verification failed');
      }
      for (final r in verified['rows']) {
        if (jsonEncode(r) != jsonEncode(expected[r[0]])) {
          throw StateError('Transaction mismatch');
        }
      }
      for (final pair in receiptSources.entries) {
        final actual = await Receipts.read(pair.key);
        final original = legacy
            ? await File(pair.value).readAsBytes()
            : base64Decode(pair.value);
        if (actual == null || !listEquals(actual, original)) {
          throw StateError('Receipt mismatch');
        }
      }
      final tmp = File('${_marker.path}.tmp');
      await tmp.writeAsString(name, flush: true);
      await tmp.rename(_marker.path);
    } catch (_) {
      await Hive.close();
      if (prior != null) {
        await _open(prior);
        await _initialize();
      }
      rethrow;
    }
    if (legacy) {
      for (final original in receiptSources.values) {
        await Receipts.removePickerCopy(original);
      }
    }
    await _cleanup(name);
  }

  static Future<void> _cleanup(String active) async {
    // Only app-owned Hive files and inactive generation directories are retired.
    try {
      for (final box in _boxes.take(3)) {
        final f = File('${root.path}/${box.toLowerCase()}.hive');
        if (await f.exists()) await f.delete();
      }
      await for (final dir in root.list(followLinks: false)) {
        if (dir is! Directory) continue;
        final name = dir.path.split(Platform.pathSeparator).last;
        if (name != active && _name.hasMatch(name)) {
          await dir.delete(recursive: true);
        }
      }
    } on FileSystemException {
      // Retry cleanup on the next successful startup.
    }
  }
}
