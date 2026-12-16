import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'push_alert_service.dart';

/// Notifikasi lokal dengan aksi cepat. Tombol notifikasi membuka aplikasi
/// lalu menyerahkan [NotificationActionIntent] ke lapisan UI.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static final AppStore _store = AppStore();
  static final Map<String, DateTime> _recent = {};

  /// Dipakai AppView untuk navigasi dari aksi notifikasi.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Aksi terakhir yang belum ditangani. UI mengambilnya lalu mengosongkan.
  static NotificationActionIntent? pendingAction;

  /// Bertambah setiap ada aksi baru; AppView mendengarkan nilai ini.
  static final ValueNotifier<int> actionTick = ValueNotifier(0);

  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    const android = AndroidInitializationSettings('@mipmap/launcher_icon');
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
      onDidReceiveNotificationResponse: _onResponse,
    );
    if (Platform.isAndroid) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          'serversaku_alerts',
          'Server Alerts',
          description: 'Notifikasi status layanan dan server',
          importance: Importance.high,
        ),
      );
      await androidPlugin?.requestNotificationsPermission();
    }
    // Kalau aplikasi dibuka dari tombol notifikasi, simpan aksinya sekarang.
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final response = launch?.notificationResponse;
        if (response != null) _onResponse(response);
      }
    } catch (_) {}
    _initialized = true;
  }

  static void _onResponse(NotificationResponse response) {
    final payload = _decodePayload(response.payload);
    final rawAction = response.actionId;
    pendingAction = NotificationActionIntent(
      action: rawAction == null || rawAction.isEmpty ? 'open' : rawAction,
      unit: payload['unit'],
      server: payload['server'],
      title: payload['title'],
      body: payload['body'],
      kind: payload['kind'],
      snoozeKey: payload['snoozeKey'],
    );
    actionTick.value++;
  }

  static Map<String, String> _decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      final map = jsonDecode(payload) as Map<String, dynamic>;
      return {
        for (final entry in map.entries)
          if (entry.value != null) entry.key: '${entry.value}',
      };
    } catch (_) {
      return const {};
    }
  }

  static String _snoozeKey(String kind, String? unit) {
    if (kind == 'service' && unit != null && unit.isNotEmpty) {
      return 'service:$unit';
    }
    return kind;
  }

  static List<AndroidNotificationAction> _actionsFor(
    String kind,
    String? unit,
  ) {
    const showUi = true;
    switch (kind) {
      case 'service':
        return const [
          AndroidNotificationAction(
            'restart',
            'Restart',
            showsUserInterface: showUi,
          ),
          AndroidNotificationAction(
            'logs',
            'Lihat log',
            showsUserInterface: showUi,
          ),
          AndroidNotificationAction(
            'snooze',
            'Snooze 1 jam',
            showsUserInterface: showUi,
          ),
        ];
      case 'disk':
        return const [
          AndroidNotificationAction(
            'diskRescue',
            'Disk Rescue',
            showsUserInterface: showUi,
          ),
          AndroidNotificationAction(
            'snooze',
            'Snooze 1 jam',
            showsUserInterface: showUi,
          ),
        ];
      case 'ssl':
        return const [
          AndroidNotificationAction(
            'ssl',
            'Cek SSL',
            showsUserInterface: showUi,
          ),
          AndroidNotificationAction(
            'snooze',
            'Snooze 1 jam',
            showsUserInterface: showUi,
          ),
        ];
      case 'cpu':
      case 'memory':
        return const [
          AndroidNotificationAction(
            'open',
            'Buka dashboard',
            showsUserInterface: showUi,
          ),
          AndroidNotificationAction(
            'snooze',
            'Snooze 1 jam',
            showsUserInterface: showUi,
          ),
        ];
      default:
        return const [];
    }
  }

  /// Menampilkan notifikasi sekaligus menyimpannya ke riwayat.
  /// Notifikasi yang sama dalam 15 menit tidak diulang agar tidak spam.
  static Future<void> show(
    int id,
    String title,
    String body, {
    String? server,
    String kind = 'general',
    String? unit,
  }) async {
    if (!_initialized) await init();
    final key = '$id|$title';
    final last = _recent[key];
    final now = DateTime.now();
    if (last != null && now.difference(last) < const Duration(minutes: 15)) {
      return;
    }
    _recent[key] = now;

    final payload = jsonEncode({
      'kind': kind,
      if (unit != null) 'unit': unit,
      if (server != null) 'server': server,
      'title': title,
      'body': body,
      'snoozeKey': _snoozeKey(kind, unit),
    });
    final android = AndroidNotificationDetails(
      'serversaku_alerts',
      'Server Alerts',
      channelDescription: 'Notifikasi status layanan dan server',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/launcher_icon',
      actions: _actionsFor(kind, unit),
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(android: android),
      payload: payload,
    );
    // Push eksternal mengikuti dedupe 15 menit yang sama.
    await PushAlertService.instance.send(title, body, server: server);
    try {
      await _store.addAlert(
        AlertItem(
          title: title,
          body: body,
          time: now,
          server: server,
          kind: kind,
          unit: unit,
        ),
      );
    } catch (_) {}
  }

  static Future<List<AlertItem>> history() => _store.loadAlerts();

  static Future<void> clearHistory() => _store.clearAlerts();

  /// Untuk pengujian/UI: ambil aksi terakhir lalu bersihkan.
  static NotificationActionIntent? takePendingAction() {
    final action = pendingAction;
    pendingAction = null;
    return action;
  }
}
