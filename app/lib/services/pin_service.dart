import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Kunci PIN disimpan sebagai hash PBKDF2-HMAC-SHA256 + salt di Android Keystore.
/// PIN mentah tidak pernah disimpan. Menambahkan lockout/throttling saat PIN
/// salah berkali-kali (rate limit) yang juga disimpan di Keystore.
class PinService {
  static final PinService instance = PinService._();
  PinService._();

  static const _key = 'app_pin_hash';
  static const _saltKey = 'app_pin_salt';
  static const _failCountKey = 'app_pin_fail_count';
  static const _lockedUntilKey = 'app_pin_locked_until';

  /// Berapa kali PIN salah sebelum lockout sementara.
  static const maxAttempts = 5;

  /// Lama lockout awal. Setelah terlalu banyak percobaan, tambah bertahap.
  static const baseLockDuration = Duration(seconds: 60);

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> hasPin() async {
    final raw = await _storage.read(key: _key);
    return raw != null && raw.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    final salt = base64Encode(_randomSalt());
    await _storage.write(key: _saltKey, value: salt);
    await _storage.write(key: _key, value: await _hash(pin, salt));
    await _resetAttempts();
  }

  Future<bool> verify(String pin) async {
    // Sedang lockout? Tolak semua percobaan sampai waktu habis.
    if (await pinLockoutRemaining() != null) return false;

    final saved = await _storage.read(key: _key);
    final salt = await _storage.read(key: _saltKey);
    if (saved == null || salt == null) return false;

    final ok = saved == await _hash(pin, salt);
    if (ok) {
      await _resetAttempts();
      return true;
    }
    await _recordFailure();
    return false;
  }

  /// Sisa lockout. Null kalau tidak sedang lockout.
  Future<Duration?> pinLockoutRemaining() async {
    final lockedUntil =
        int.tryParse(await _storage.read(key: _lockedUntilKey) ?? '') ?? 0;
    if (lockedUntil <= 0) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (lockedUntil <= now) {
      // Lockout habis; bersihkan timestamp tapi simpan hitungan untuk eskalasi.
      await _storage.delete(key: _lockedUntilKey);
      return null;
    }
    return Duration(milliseconds: lockedUntil - now);
  }

  /// Berapa percobaan gagal berturut-turut sejak lockout terakhir. (Untuk UI.)
  Future<int> failedAttempts() async =>
      int.tryParse(await _storage.read(key: _failCountKey) ?? '') ?? 0;

  Future<void> clear() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _saltKey);
    await _resetAttempts();
  }

  Future<void> _recordFailure() async {
    final count = (int.tryParse(await _storage.read(key: _failCountKey) ?? '') ??
            0) +
        1;
    await _storage.write(key: _failCountKey, value: '$count');

    if (count >= maxAttempts) {
      // Lockout bertahap: tiap kelompok 5 salah memperpanjang lockout.
      final escalation = (count ~/ maxAttempts).clamp(1, 12);
      final duration = Duration(
        milliseconds: baseLockDuration.inMilliseconds * escalation,
      );
      final until = DateTime.now().millisecondsSinceEpoch + duration.inMilliseconds;
      await _storage.write(key: _lockedUntilKey, value: '$until');
    }
  }

  Future<void> _resetAttempts() async {
    await _storage.delete(key: _failCountKey);
    await _storage.delete(key: _lockedUntilKey);
  }

  List<int> _randomSalt() {
    // Salt acak kriptografis 16 byte + timestamp untuk keunikan.
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    final millis = DateTime.now().microsecondsSinceEpoch;
    return utf8.encode('serversaku-pin-$millis-${base64Encode(bytes)}');
  }

  Future<String> _hash(String pin, String salt) async {
    // PBKDF2-HMAC-SHA256 dipakai sebagai fungsi turunan kunci_PIN; salt unik
    // membuat hash tidak bisa dibaca langsung dari penyimpanan.
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 20000,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: utf8.encode(salt),
    );
    return base64Encode(await key.extractBytes());
  }
}
