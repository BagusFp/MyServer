import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pinenacl/ed25519.dart';

/// Menghasilkan dan menyimpan private key Ed25519 di Android Keystore.
class KeyService {
  static const _key = 'serversaku_ed25519_pem';
  static const comment = 'serversaku@android';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> hasKey() async => (await _storage.read(key: _key)) != null;

  Future<String> generate() async {
    final signing = SigningKey.generate();
    final pair = OpenSSHEd25519KeyPair(
      Uint8List.fromList(signing.verifyKey.asTypedList),
      Uint8List.fromList(signing.asTypedList),
      comment,
    );
    final pem = pair.toPem();
    await _storage.write(key: _key, value: pem);
    return publicKeyLine();
  }

  Future<List<SSHKeyPair>> identities() async {
    final pem = await _storage.read(key: _key);
    if (pem == null || pem.isEmpty) return const [];
    return SSHKeyPair.fromPem(pem);
  }

  Future<String> publicKeyLine() async {
    final keys = await identities();
    if (keys.isEmpty) throw StateError('Belum ada SSH key.');
    final pair = keys.first;
    final blob = pair.toPublicKey().encode();
    return '${pair.type} ${base64Encode(blob)} $comment';
  }

  Future<void> clear() => _storage.delete(key: _key);
}
