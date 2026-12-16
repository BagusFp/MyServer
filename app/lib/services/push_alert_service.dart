import 'dart:convert';
import 'dart:io';

import '../data/store.dart';

class PushConfig {
  final bool enabled;
  final String channel;
  final String ntfy;
  final String telegramToken;
  final String telegramChat;
  final String webhook;

  const PushConfig({
    this.enabled = false,
    this.channel = 'ntfy',
    this.ntfy = '',
    this.telegramToken = '',
    this.telegramChat = '',
    this.webhook = '',
  });

  PushConfig copyWith({
    bool? enabled,
    String? channel,
    String? ntfy,
    String? telegramToken,
    String? telegramChat,
    String? webhook,
  }) =>
      PushConfig(
        enabled: enabled ?? this.enabled,
        channel: channel ?? this.channel,
        ntfy: ntfy ?? this.ntfy,
        telegramToken: telegramToken ?? this.telegramToken,
        telegramChat: telegramChat ?? this.telegramChat,
        webhook: webhook ?? this.webhook,
      );

  bool get configured => switch (channel) {
        'telegram' => telegramToken.isNotEmpty && telegramChat.isNotEmpty,
        'webhook' => webhook.isNotEmpty,
        _ => ntfy.isNotEmpty,
      };

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'channel': channel,
        'ntfy': ntfy,
        'telegramToken': telegramToken,
        'telegramChat': telegramChat,
        'webhook': webhook,
      };

  factory PushConfig.fromJson(Map<String, dynamic> json) => PushConfig(
        enabled: json['enabled'] as bool? ?? false,
        channel: json['channel'] as String? ?? 'ntfy',
        ntfy: json['ntfy'] as String? ?? '',
        telegramToken: json['telegramToken'] as String? ?? '',
        telegramChat: json['telegramChat'] as String? ?? '',
        webhook: json['webhook'] as String? ?? '',
      );
}

/// Push alert eksternal: ntfy, Telegram Bot API, atau webhook JSON.
/// Konfigurasi disimpan sebagai satu blob JSON di Android Keystore.
class PushAlertService {
  static const _key = 'push_config';
  static final PushAlertService instance = PushAlertService();

  final AppStore _store = AppStore();

  Future<PushConfig> load() async {
    try {
      final raw = await _store.readSecret(_key);
      if (raw == null || raw.isEmpty) return const PushConfig();
      return PushConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const PushConfig();
    }
  }

  Future<void> save(PushConfig config) async {
    await _store.saveSecret(_key, jsonEncode(config.toJson()));
  }

  Future<String> test(PushConfig config) async {
    if (!config.configured) return 'Push alert belum dikonfigurasi.';
    final sent = await _send(
      config,
      title: 'MyServer',
      body: 'Push alert aktif. Ini pesan uji dari MyServer.',
    );
    return sent ? 'Pesan uji terkirim.' : 'Gagal mengirim pesan uji.';
  }

  /// Dipanggil oleh NotificationService; kegagalan jaringan tidak boleh
  /// mengganggu notifikasi lokal.
  Future<void> send(
    String title,
    String body, {
    String? server,
  }) async {
    try {
      final config = await load();
      if (!config.enabled || !config.configured) return;
      await _send(
        config,
        title: server == null ? title : '$server: $title',
        body: body,
      );
    } catch (_) {}
  }

  Future<bool> _send(
    PushConfig config, {
    required String title,
    required String body,
  }) async {
    switch (config.channel) {
      case 'telegram':
        return _postJson(
          Uri.parse(
            'https://api.telegram.org/bot${config.telegramToken}/sendMessage',
          ),
          {
            'chat_id': config.telegramChat,
            'text': '$title\n$body',
            'disable_web_page_preview': true,
          },
        );
      case 'webhook':
        return _postJson(
          Uri.parse(config.webhook),
          {
            'title': title,
            'body': body,
            'source': 'serversaku',
            'time': DateTime.now().toIso8601String(),
          },
        );
      default:
        final raw = config.ntfy.trim();
        final uri = raw.startsWith('http')
            ? Uri.parse(raw)
            : Uri.parse('https://ntfy.sh/${raw.replaceAll('/', '')}');
        return _postText(
          uri,
          body,
          headers: {
            'Title': title,
            'Priority': 'high',
            'Tags': 'warning,server',
          },
          plain: true,
        );
    }
  }

  Future<bool> _postJson(
    Uri uri,
    Map<String, dynamic> payload,
  ) =>
      _postText(
        uri,
        jsonEncode(payload),
        headers: {'Content-Type': 'application/json'},
      );

  Future<bool> _postText(
    Uri uri,
    String body, {
    Map<String, String> headers = const {},
    bool plain = false,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.postUrl(uri);
      headers.forEach(request.headers.set);
      if (plain) {
        request.headers.contentType =
            ContentType('text', 'plain', charset: 'utf-8');
      }
      request.write(body);
      final response = await request.close().timeout(
            const Duration(seconds: 15),
          );
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
