import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/models.dart';

/// Jembatan ke kode Android native: foreground service, home-screen widget,
/// TextToSpeech, dan penyimpanan file hasil AI ke folder Downloads/Server Saku.
class PlatformService {
  static const _channel = MethodChannel('id.apps.serversaku/platform');

  static Future<int?> systemAccentColor() async {
    try {
      return await _channel.invokeMethod<int>('systemAccent');
    } catch (_) {
      return null;
    }
  }

  static Future<void> startBackground() async {
    try {
      await _channel.invokeMethod<void>('startForeground');
    } catch (_) {}
  }

  static Future<void> stopBackground() async {
    try {
      await _channel.invokeMethod<void>('stopForeground');
    } catch (_) {}
  }

  /// Kirim ringkasan terakhir ke widget. Widget tetap menampilkan data ini
  /// walau aplikasi sedang tertutup.
  static Future<void> updateWidget({
    required String name,
    required String host,
    required bool online,
    ServerMetrics? metrics,
    String? updatedAt,
    int? updatedAtEpoch,
    int backupHour = 2,
    int backupMinute = 30,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateWidget', {
        'name': name,
        'host': host,
        'online': online,
        'cpu': metrics?.cpuPercent.round() ?? 0,
        'mem': metrics?.memPercent.round() ?? 0,
        'disk': metrics?.diskPercent.round() ?? 0,
        'uptime': metrics?.uptime ?? '—',
        'updatedAt': updatedAt ?? '',
        'updatedAtEpoch': updatedAtEpoch ?? DateTime.now().millisecondsSinceEpoch,
        'nextBackup': _nextBackupMillis(backupHour, backupMinute),
      });
    } catch (_) {}
  }

  /// Backup harian memakai jam yang dipilih di Setelan (default 02:30).
  static int _nextBackupMillis(int hour, int minute) {
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next.millisecondsSinceEpoch;
  }

  static Future<int> get sdkInt async {
    try {
      return await _channel.invokeMethod<int>('sdkInt') ?? 29;
    } catch (_) {
      return 29;
    }
  }

  static Future<bool> _storageReady() async {
    if (!Platform.isAndroid) return true;
    if (await sdkInt > 29) return true;
    if (await Permission.storage.isGranted) return true;
    final status = await Permission.storage.request();
    return status.isGranted;
  }

  /// Buat folder `Download/Server Saku` agar terlihat di file manager.
  static Future<bool> ensureOutputFolder() async {
    if (!await _storageReady()) return false;
    try {
      return await _channel.invokeMethod<bool>('ensureOutputFolder') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Salin file lokal ke `Download/Server Saku`. Mengembalikan URI MediaStore
  /// (Android 10+) atau path absolut (Android 9 ke bawah).
  static Future<String?> copyToDownloads(String path, String name) async {
    if (!await _storageReady()) return null;
    try {
      return await _channel.invokeMethod<String>('copyToDownloads', {
        'path': path,
        'name': name,
      });
    } catch (_) {
      return null;
    }
  }

  /// Buka file dengan aplikasi lain yang terpasang di perangkat.
  static Future<bool> openFile(String location, {String? name}) async {
    try {
      return await _channel.invokeMethod<bool>('openFile', {
            'location': location,
            'name': name,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Ambil (dan hapus) pintasan dari widget yang dibuka user.
  static Future<String?> consumeWidgetTarget() async {
    try {
      return await _channel.invokeMethod<String>('consumeWidgetTarget');
    } catch (_) {
      return null;
    }
  }

  /// True kalau sistem mendukung dialog "tambahkan tile" otomatis (Android 13+).
  static Future<bool> isTileSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isTileSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True kalau tile pernah ditambahkan ke panel Quick Settings.
  static Future<bool> isTileAdded() async {
    try {
      return await _channel.invokeMethod<bool>('isTileAdded') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Minta sistem menampilkan dialog penambahan tile.
  /// Hasil: `added`, `already`, `not_added`, `unsupported`, `error`.
  static Future<String> requestAddTile() async {
    try {
      return await _channel.invokeMethod<String>('requestAddTile') ?? 'error';
    } catch (_) {
      return 'error';
    }
  }

  static Future<String?> videoThumbnail(String path) async {
    try {
      return await _channel.invokeMethod<String>('videoThumbnail', {'path': path});
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pdfThumbnail(String path) async {
    try {
      return await _channel.invokeMethod<String>('pdfThumbnail', {'path': path});
    } catch (_) {
      return null;
    }
  }
}
