import 'package:flutter/services.dart';

/// Bacakan jawaban AI memakai TextToSpeech bawaan Android lewat kanal native.
/// Tidak memakai plugin tambahan supaya build tetap ringan dan stabil.
class TtsService {
  static const _channel = MethodChannel('id.apps.serversaku/platform');
  bool _speaking = false;

  bool get speaking => _speaking;

  Future<void> speak(String text) async {
    final clean = _plain(text);
    if (clean.isEmpty) return;
    try {
      _speaking = true;
      await _channel.invokeMethod<void>('speak', {'text': clean});
    } catch (_) {
      // Perangkat tanpa mesin TTS tetap bisa memakai aplikasi seperti biasa.
    } finally {
      _speaking = false;
    }
  }

  Future<void> stop() async {
    _speaking = false;
    try {
      await _channel.invokeMethod<void>('stopSpeak');
    } catch (_) {}
  }

  /// Buang penanda Markdown supaya yang dibacakan hanya teksnya.
  static String _plain(String text) {
    return text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
        .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*\d+[.)]\s+', multiLine: true), '')
        .replaceAll('|', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> dispose() async {
    await stop();
  }
}
