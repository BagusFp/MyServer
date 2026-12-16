import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'hermes_api.dart';

class HermesChatMessage {
  final bool isUser;
  final DateTime time;
  String text;
  bool loading;
  final List<String> activity;

  HermesChatMessage(
    this.isUser, {
    required this.text,
    this.loading = false,
    DateTime? time,
    List<String>? activity,
  })  : time = time ?? DateTime.now(),
        activity = activity ?? <String>[];

  Map<String, dynamic> toJson() => {
        'isUser': isUser,
        'time': time.toIso8601String(),
        'text': text,
        if (activity.isNotEmpty) 'activity': activity,
      };

  factory HermesChatMessage.fromJson(Map<String, dynamic> json) =>
      HermesChatMessage(
        json['isUser'] == true,
        text: json['text'] as String? ?? '',
        time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        activity: (json['activity'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(),
      );
}

class HermesConversation {
  final String id;
  final String title;
  final String? sessionId;
  final DateTime updatedAt;
  final List<HermesChatMessage> messages;

  const HermesConversation({
    required this.id,
    required this.title,
    this.sessionId,
    required this.updatedAt,
    required this.messages,
  });

  HermesConversation copyWith({
    String? title,
    String? sessionId,
    DateTime? updatedAt,
    List<HermesChatMessage>? messages,
  }) =>
      HermesConversation(
        id: id,
        title: title ?? this.title,
        sessionId: sessionId ?? this.sessionId,
        updatedAt: updatedAt ?? this.updatedAt,
        messages: messages ?? this.messages,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'sessionId': sessionId,
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages
            .where((m) => !m.loading || m.text.isNotEmpty)
            .map((m) => m.toJson())
            .toList(),
      };

  factory HermesConversation.fromJson(Map<String, dynamic> json) =>
      HermesConversation(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Percakapan',
        sessionId: json['sessionId'] as String?,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
        messages: (json['messages'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(HermesChatMessage.fromJson)
            .toList(),
      );
}

/// Penyimpanan lokal (SharedPreferences) untuk:
/// 1) Cache hasil deteksi Hermes + model/provider combo per server (sekali
///    terhubung langsung ingat, tidak perlu probing SSH tiap buka halaman).
/// 2) Riwayat percakapan Hermes per server beserta `sessionId` untuk `--resume`.
class HermesStore {
  static const _maxConversations = 30;
  static const _maxMessagesPerChat = 200;

  static String _scope(String? serverKey) {
    final raw = (serverKey ?? 'default').trim();
    return raw.isEmpty ? 'default' : raw.replaceAll(RegExp(r'[^a-zA-Z0-9._@-]'), '_');
  }

  static String _statusKey(String? serverKey) =>
      'hermes_status_cache_${_scope(serverKey)}';
  static String _chatsKey(String? serverKey) =>
      'hermes_conversations_${_scope(serverKey)}';
  static String _activeChatKey(String? serverKey) =>
      'hermes_active_chat_${_scope(serverKey)}';

  Future<HermesStatus?> loadStatus(String? serverKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_statusKey(serverKey));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return HermesStatus.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStatus(String? serverKey, HermesStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_statusKey(serverKey), jsonEncode(status.toJson()));
  }

  Future<void> clearStatus(String? serverKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_statusKey(serverKey));
  }

  Future<List<HermesConversation>> loadConversations(String? serverKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_chatsKey(serverKey));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(HermesConversation.fromJson)
          .where((c) => c.id.isNotEmpty)
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<String?> loadActiveConversationId(String? serverKey) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeChatKey(serverKey));
  }

  Future<void> saveActiveConversationId(
    String? serverKey,
    String? conversationId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _activeChatKey(serverKey);
    if (conversationId == null || conversationId.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, conversationId);
    }
  }

  Future<List<HermesConversation>> upsertConversation(
    String? serverKey,
    HermesConversation conversation,
  ) async {
    final existing = (await loadConversations(serverKey)).toList();
    final trimmedMessages = conversation.messages.length > _maxMessagesPerChat
        ? conversation.messages
            .sublist(conversation.messages.length - _maxMessagesPerChat)
        : conversation.messages;
    final clean = conversation.copyWith(messages: trimmedMessages);
    existing.removeWhere((c) => c.id == clean.id);
    existing.insert(0, clean);
    final capped = existing.take(_maxConversations).toList();
    await _writeConversations(serverKey, capped);
    await saveActiveConversationId(serverKey, clean.id);
    return capped;
  }

  Future<List<HermesConversation>> deleteConversation(
    String? serverKey,
    String conversationId,
  ) async {
    final existing = (await loadConversations(serverKey))
        .where((c) => c.id != conversationId)
        .toList();
    await _writeConversations(serverKey, existing);
    final active = await loadActiveConversationId(serverKey);
    if (active == conversationId) {
      await saveActiveConversationId(
        serverKey,
        existing.isNotEmpty ? existing.first.id : null,
      );
    }
    return existing;
  }

  Future<void> _writeConversations(
    String? serverKey,
    List<HermesConversation> list,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _chatsKey(serverKey),
      jsonEncode(list.map((c) => c.toJson()).toList()),
    );
  }
}

