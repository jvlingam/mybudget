import 'dart:io';
import 'dart:typed_data';
import 'vault.dart';

/// Only IDs enumerated inside Android's private no-backup directory are used.
/// No public URI, arbitrary path or document provider is accepted.
class LocalBackups {
  LocalBackups(this.directory);
  final Directory directory;
  static Future<LocalBackups> open() async {
    final root = await security.invokeMethod<String>('backupRoot');
    if (root == null || root.isEmpty) {
      throw StateError('Private storage unavailable');
    }
    return LocalBackups(
        await Directory('$root/backups').create(recursive: true));
  }

  File _file(int id) => File('${directory.path}/$id.mbak');
  Future<List<int>> list() async {
    final ids = <int>[];
    await for (final item in directory.list(followLinks: false)) {
      if (item is! File) continue;
      final match =
          RegExp(r'^(\d{1,18})\.mbak$').firstMatch(item.uri.pathSegments.last);
      if (match != null) ids.add(int.parse(match[1]!));
    }
    return ids..sort((a, b) => b.compareTo(a));
  }

  Future<void> save(Uint8List encrypted) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final target = _file(id);
    if (await target.exists()) throw StateError('Backup already exists');
    final temp = File('${target.path}.part');
    await temp.writeAsBytes(encrypted, flush: true);
    await temp.rename(target.path);
  }

  Future<Uint8List> read(int id) async {
    final file = _file(id);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        await file.length() > 24 * 1024 * 1024) {
      throw const FormatException('Invalid backup');
    }
    return file.readAsBytes();
  }

  Future<void> delete(int id) async {
    await _file(id).delete();
  }
}
