import 'dart:typed_data';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'vault.dart';

class Backup {
  static const _header = [77, 66, 65, 75, 1]; // MBAK, v1
  static const _limit = 24 * 1024 * 1024;
  static Future<SecretKey> _derive(String password, Uint8List salt) async {
    try {
      final bytes = await security.invokeMethod<Uint8List>(
          'derive', {'password': password, 'salt': salt});
      if (bytes == null || bytes.length != 32) {
        throw StateError('Key unavailable');
      }
      return SecretKey(bytes);
    } on PlatformException catch (e) {
      if (e.code != 'unsupported') rethrow;
      // Older Android providers lack PBKDF2-HMAC-SHA256.
      return SecretKey(await Isolate.run(() => _portable(password, salt)));
    }
  }

  static Future<List<int>> _portable(String password, Uint8List salt) async {
    final key = await Pbkdf2(
            macAlgorithm: Hmac.sha256(), iterations: 600000, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    return key.extractBytes();
  }

  static Future<Uint8List> encode(Snapshot data, String password) async {
    if (password.trim().length < 12) {
      throw const FormatException('Use at least 12 characters.');
    }
    final random = Random.secure();
    final salt =
        Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)));
    final key = await (await _derive(password, salt)).extractBytes();
    return Isolate.run(() async {
      Vault.validate(data);
      final bytes = utf8.encode(jsonEncode(data));
      if (bytes.length + 49 > _limit) {
        throw const FormatException('Backup exceeds 24 MB.');
      }
      final sealed = await AesGcm.with256bits()
          .encrypt(bytes, secretKey: SecretKey(key), aad: _header);
      return (BytesBuilder(copy: false)
            ..add(_header)
            ..add(salt)
            ..add(sealed.concatenation()))
          .takeBytes();
    });
  }

  static Future<Snapshot> decode(Uint8List file, String password) async {
    if (file.length <= 49 ||
        file.length > _limit ||
        !List.generate(_header.length, (i) => file[i] == _header[i])
            .every((b) => b)) {
      throw const FormatException('Unsupported backup file.');
    }
    final key =
        await (await _derive(password, file.sublist(5, 21))).extractBytes();
    return Isolate.run(() async {
      final sealed = SecretBox.fromConcatenation(file.sublist(21),
          nonceLength: 12, macLength: 16);
      final clear = await AesGcm.with256bits()
          .decrypt(sealed, secretKey: SecretKey(key), aad: _header);
      final data = jsonDecode(utf8.decode(clear)) as Snapshot;
      Vault.validate(data);
      return data;
    });
  }
}
