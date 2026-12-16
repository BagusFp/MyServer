import 'package:flutter/services.dart';

/// Versi aplikasi yang dibaca runtime dari `pubspec.yaml`.
/// Sumber kebenaran tetap `version:` di repo; tidak ada hardcode di kode.
class AppVersion {
  static String _version = '0.0.0';
  static String _buildNumber = '';

  static String get version => _version;
  static String get buildNumber => _buildNumber;

  /// Muat `version:` dari `pubspec.yaml` yang di-bundle sebagai asset.
  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('pubspec.yaml');
      final match = RegExp(r'^\s*version\s*:\s*(\S+)\s*$', multiLine: true)
          .firstMatch(raw);
      final value = match?.group(1)?.trim() ?? '';
      if (value.isEmpty) return;
      final parts = value.split('+');
      _version = parts[0].trim().isEmpty ? _version : parts[0].trim();
      _buildNumber = parts.length > 1 ? parts[1].trim() : '';
    } catch (_) {
      // Tetap pakai fallback; jangan matikan aplikasi karena versi tidak terbaca.
    }
  }
}
