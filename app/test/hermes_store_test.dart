import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/services/hermes_api.dart';
import 'package:serversaku/services/hermes_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('HermesStore', () {
    test('caches and restores Hermes status and binary per server', () async {
      final store = HermesStore();
      const status = HermesStatus(
        installed: true,
        version: 'hermes 0.23.6',
        model: 'openrouter/deepseek-v3',
        provider: 'openrouter',
        configured: true,
        binary: '/home/bfp/.local/bin/hermes',
      );

      await store.saveStatus('bfp@100.97.198.28', status);
      final restored = await store.loadStatus('bfp@100.97.198.28');
      final other = await store.loadStatus('other@10.0.0.1');

      expect(restored, isNotNull);
      expect(restored!.installed, isTrue);
      expect(restored.version, 'hermes 0.23.6');
      expect(restored.model, 'openrouter/deepseek-v3');
      expect(restored.provider, 'openrouter');
      expect(restored.configured, isTrue);
      expect(restored.binary, '/home/bfp/.local/bin/hermes');
      expect(other, isNull);
    });

    test('persists, updates, and deletes conversation history with sessionId',
        () async {
      final store = HermesStore();
      final conv = HermesConversation(
        id: 'chat_1',
        title: 'Cek status nginx',
        sessionId: 'sess_abc123',
        updatedAt: DateTime(2026, 12, 10, 14, 30),
        messages: [
          HermesChatMessage(true, text: 'Cek status nginx'),
          HermesChatMessage(
            false,
            text: 'nginx aktif berjalan normal.',
            activity: ['✓ bash: systemctl is-active nginx'],
          ),
        ],
      );

      await store.upsertConversation('bfp@100.97.198.28', conv);
      final list = await store.loadConversations('bfp@100.97.198.28');
      final activeId =
          await store.loadActiveConversationId('bfp@100.97.198.28');

      expect(list, hasLength(1));
      expect(activeId, 'chat_1');
      expect(list.first.sessionId, 'sess_abc123');
      expect(list.first.messages, hasLength(2));
      expect(list.first.messages.last.activity,
          ['✓ bash: systemctl is-active nginx']);

      final remaining =
          await store.deleteConversation('bfp@100.97.198.28', 'chat_1');
      expect(remaining, isEmpty);
      expect(
        await store.loadActiveConversationId('bfp@100.97.198.28'),
        isNull,
      );
    });
  });
}

