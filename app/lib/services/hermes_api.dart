import 'dart:async';
import 'dart:convert';

import 'ssh_service.dart';

class HermesStatus {
  final bool installed;
  final String version;
  final String model;
  final String provider;
  final bool configured;
  final String binary;
  final String? error;

  const HermesStatus({
    required this.installed,
    this.version = '',
    this.model = '',
    this.provider = '',
    this.configured = false,
    this.binary = '',
    this.error,
  });

  static const missing = HermesStatus(installed: false);

  Map<String, dynamic> toJson() => {
        'installed': installed,
        'version': version,
        'model': model,
        'provider': provider,
        'configured': configured,
        'binary': binary,
      };

  factory HermesStatus.fromJson(Map<String, dynamic> json) => HermesStatus(
        installed: json['installed'] == true,
        version: json['version'] as String? ?? '',
        model: json['model'] as String? ?? '',
        provider: json['provider'] as String? ?? '',
        configured: json['configured'] == true,
        binary: json['binary'] as String? ?? '',
      );
}

class HermesToolEvent {
  final String name;
  final String? detail;
  final bool finished;
  final bool error;

  const HermesToolEvent({
    required this.name,
    this.detail,
    this.finished = false,
    this.error = false,
  });
}

class HermesReply {
  final String text;
  final String sessionId;
  final int exitCode;

  const HermesReply({
    required this.text,
    required this.sessionId,
    this.exitCode = 0,
  });
}

/// Menjalankan Hermes Agent (NousResearch/hermes-agent) lewat SSH.
/// Chat memakai `hermes chat --oneshot --format stream-json` sehingga
/// progres bisa ditampilkan bertahap tanpa membuka server HTTP.
class HermesApi {
  final SshService ssh;
  final Future<bool> Function()? reconnect;

  String? _binary;
  String? _marker;
  RemoteCommand? _active;

  HermesApi(this.ssh, {this.reconnect});

  bool get isReady => ssh.isConnected;

  /// Pakai path binary yang sudah di-cache supaya chat langsung jalan tanpa
  /// menjalankan `command -v hermes` ulang di server.
  void seedBinary(String? path) {
    final trimmed = path?.trim() ?? '';
    if (trimmed.isNotEmpty) _binary = trimmed;
  }

  Future<String?> _findBinary({bool refresh = false}) async {
    if (!refresh && _binary != null) return _binary;
    final out = await ssh.run(
      'command -v hermes 2>/dev/null || '
      '{ test -x "\$HOME/.local/bin/hermes" && '
      'echo "\$HOME/.local/bin/hermes"; } || true',
      includeStderr: true,
    );
    String? value;
    for (final raw in out.split('\n')) {
      final line = raw.trim();
      if (line.isNotEmpty) {
        value = line;
        break;
      }
    }
    _binary = value;
    return value;
  }

  Future<HermesStatus> status() async {
    try {
      final bin = await _findBinary(refresh: true);
      if (bin == null || bin.isEmpty) return HermesStatus.missing;
      final version = (await ssh.run('$bin --version 2>&1')).trim();
      final rawModel = (await ssh.run(
        '$bin config get model.default --raw 2>/dev/null || '
        '$bin config get model 2>/dev/null',
      ))
          .trim();
      final rawProvider = (await ssh.run(
        '$bin config get model.provider --raw 2>/dev/null',
      ))
          .trim();
      var model = rawModel;
      // Beberapa versi membungkus hasilnya dengan "model: ..." atau YAML.
      final lines = rawModel
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      for (final line in lines) {
        if (line.contains(':')) {
          final value = line.substring(line.indexOf(':') + 1).trim();
          if (value.isNotEmpty) {
            model = value;
            break;
          }
        }
      }
      final clean = model.replaceAll('"', '').replaceAll("'", '').trim();
      final providerClean =
          rawProvider.replaceAll('"', '').replaceAll("'", '').trim();
      final provider = providerClean.isNotEmpty &&
              !providerClean.toLowerCase().contains('error') &&
              !providerClean.toLowerCase().contains('not set')
          ? providerClean
          : clean.contains('/')
              ? clean.substring(0, clean.indexOf('/'))
              : '';
      final configured = clean.isNotEmpty &&
          !clean.toLowerCase().contains('welcome') &&
          !clean.toLowerCase().contains('error') &&
          !clean.toLowerCase().contains('not set');
      return HermesStatus(
        installed: true,
        version: version.isEmpty ? 'Hermes terpasang' : version,
        model: clean,
        provider: provider,
        configured: configured,
        binary: bin,
      );
    } catch (e) {
      return HermesStatus(installed: false, error: '$e');
    }
  }

  Future<String> installAndVerify({
    void Function(String log)? onLog,
  }) async {
    final existing = await _findBinary(refresh: true);
    if (existing != null && existing.isNotEmpty) {
      final status = await this.status();
      return 'Hermes sudah terpasang. ${status.version}';
    }
    final output = await _streamText(
      'curl -fsSL https://hermes-agent.nousresearch.com/install.sh '
      '| bash 2>&1',
      timeout: const Duration(minutes: 20),
      onLog: onLog,
    );
    final bin = await _findBinary(refresh: true);
    if (bin == null || bin.isEmpty) {
      final tail = output.trim();
      throw StateError(
        'Gagal memasang Hermes. Periksa koneksi internet VPS. '
        'Output: ${tail.length > 800 ? tail.substring(tail.length - 800) : tail}',
      );
    }
    final status = await this.status();
    return 'Hermes siap. ${status.version}';
  }

  /// Simpan model/provider dan API key. API key ditulis ke ~/.hermes/.env
  /// lewat base64 supaya tidak muncul sebagai argumen plaintext.
  Future<String> configure({
    required String model,
    String provider = '',
    String? apiKey,
    String? envKey,
  }) async {
    final bin = await _requireBinary();
    final logs = <String>[];
    var target = model.trim();
    if (target.isNotEmpty) {
      if (provider.trim().isNotEmpty &&
          !target.contains('/') &&
          !target.contains(':')) {
        target = '${provider.trim()}/$target';
      }
      final out = await ssh.run(
        '$bin config set model.default ${SshService.quote(target)} 2>&1',
      );
      if (out.trim().isNotEmpty) logs.add(out.trim());
    }
    if (provider.trim().isNotEmpty) {
      final out = await ssh.run(
        '$bin config set model.provider '
        '${SshService.quote(provider.trim())} 2>&1',
      );
      if (out.trim().isNotEmpty) logs.add(out.trim());
    }
    if (apiKey != null &&
        apiKey.trim().isNotEmpty &&
        envKey != null &&
        envKey.trim().isNotEmpty) {
      await _writeSecret(envKey.trim(), apiKey.trim());
      logs.add('Kredensial $envKey disimpan di ~/.hermes/.env (600).');
    }
    final status = await this.status();
    if (!status.configured) {
      logs.add('Model belum terbaca. Jalankan `hermes model` di Terminal '
          'untuk login OAuth atau memilih provider.');
    }
    return logs.isEmpty
        ? 'Konfigurasi Hermes disimpan.'
        : logs.join('\n');
  }

  Future<void> _writeSecret(String envKey, String value) async {
    final payload = base64.encode(utf8.encode('$envKey=$value'));
    await ssh.run(
      'mkdir -p "\$HOME/.hermes"; touch "\$HOME/.hermes/.env"; '
      'chmod 600 "\$HOME/.hermes/.env"; '
      '_saku_tmp=\$(mktemp); '
      'grep -v "^$envKey=" "\$HOME/.hermes/.env" > "\$_saku_tmp" || true; '
      'printf %s ${SshService.quote(payload)} | base64 -d >> "\$_saku_tmp"; '
      'mv "\$_saku_tmp" "\$HOME/.hermes/.env"; '
      'chmod 600 "\$HOME/.hermes/.env"',
      includeStderr: true,
    );
  }

  Future<String> doctor() async {
    final bin = await _requireBinary();
    final out = await ssh.run(
      '$bin doctor 2>&1 | tail -n 80',
      includeStderr: true,
    );
    return out.trim().isEmpty ? 'Tidak ada output doctor.' : out.trim();
  }

  /// Kirim satu prompt. [sessionId] diisi untuk melanjutkan percakapan.
  /// [onProgress] menerima teks parsial; [onTool] menerima aktivitas tool.
  Future<HermesReply> chat({
    required String prompt,
    String? sessionId,
    bool yolo = false,
    void Function(String partial)? onProgress,
    void Function(HermesToolEvent event)? onTool,
    Duration timeout = const Duration(minutes: 20),
  }) async {
    final bin = await _requireBinary();
    final marker = 'SAKU_HERMES_${DateTime.now().microsecondsSinceEpoch}';
    _marker = marker;
    final args = <String>[
      'chat',
      '--oneshot',
      '-q',
      SshService.quote(prompt),
      '--format',
      'stream-json',
      '--source',
      'tool',
    ];
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      args.addAll(['--resume', SshService.quote(sessionId.trim())]);
    }
    if (yolo) args.add('--yolo');
    final script = 'echo \$\$ > /tmp/saku-hermes-$marker.pid; '
        'exec ${SshService.quote(bin)} ${args.join(' ')}';
    final payload = base64.encode(utf8.encode(script));
    final command = 'echo ${SshService.quote(payload)} | base64 -d | bash';

    final remote = await ssh.streamCommand(command);
    _active = remote;
    final buffer = StringBuffer();
    final text = StringBuffer();
    var resolvedSession = sessionId ?? '';
    var exitCode = 0;
    String? failure;
    var sawResult = false;
    var sawJson = false;
    final done = Completer<void>();

    void parseLine(String raw) {
      final line = raw.trim();
      if (line.isEmpty || !line.startsWith('{')) return;
      Map<String, dynamic> event;
      try {
        event = jsonDecode(line) as Map<String, dynamic>;
      } catch (_) {
        return;
      }
      sawJson = true;
      final type = event['type'] as String? ?? '';
      switch (type) {
        case 'system':
          final id = event['session_id'] as String?;
          if (id != null && id.isNotEmpty) resolvedSession = id;
        case 'text':
          final delta = event['text'] as String? ?? '';
          if (delta.isNotEmpty) {
            text.write(delta);
            onProgress?.call(text.toString());
          }
        case 'tool_use':
          final name = event['name'] as String? ?? 'tool';
          onTool?.call(HermesToolEvent(
            name: name,
            detail: _toolDetail(event['input']),
          ));
        case 'tool_result':
          final name = event['name'] as String? ?? 'tool';
          final isError = event['is_error'] == true;
          onTool?.call(HermesToolEvent(
            name: name,
            detail: isError ? _short(event['output'], 240) : null,
            finished: true,
            error: isError,
          ));
        case 'result':
          sawResult = true;
          final id = event['session_id'] as String?;
          if (id != null && id.isNotEmpty) resolvedSession = id;
          final finalText = event['text'] as String? ?? '';
          if (finalText.trim().isNotEmpty && text.isEmpty) {
            text.write(finalText);
            onProgress?.call(text.toString());
          }
          exitCode = (event['exit_code'] as num?)?.toInt() ?? 0;
          final error = event['error'];
          if (error != null) failure = _short(error, 500);
          if (text.toString().trim().isEmpty && finalText.trim().isNotEmpty) {
            text.write(finalText);
            onProgress?.call(text.toString());
          }
          if (!done.isCompleted) done.complete();
      }
    }

    final sub = remote.stream.listen(
      (chunk) {
        buffer.write(chunk);
        while (true) {
          final value = buffer.toString();
          final index = value.indexOf('\n');
          if (index < 0) break;
          final line = value.substring(0, index);
          buffer
            ..clear()
            ..write(value.substring(index + 1));
          parseLine(line);
        }
      },
      onError: (Object error) {
        failure ??= '$error';
        if (!done.isCompleted) done.complete();
      },
      onDone: () {
        final rest = buffer.toString();
        if (rest.trim().isNotEmpty) parseLine(rest);
        if (!done.isCompleted) done.complete();
      },
    );

    try {
      await done.future.timeout(timeout, onTimeout: () {
        failure ??= 'Hermes tidak merespons dalam ${timeout.inMinutes} menit.';
        throw TimeoutException(failure);
      });
    } finally {
      await sub.cancel();
      await remote.close();
      if (identical(_active, remote)) _active = null;
      _marker = null;
    }

    final reply = text.toString().trim();
    if (reply.isEmpty) {
      if (failure != null) throw StateError(failure!);
      if (!sawJson) {
        throw StateError(
          'Hermes tidak mengirim output JSON. Pastikan Hermes sudah '
          'dikonfigurasi dengan `hermes model`.',
        );
      }
      if (exitCode != 0) {
        throw StateError('Hermes keluar dengan kode $exitCode.');
      }
      throw StateError('Hermes tidak mengembalikan jawaban.');
    }
    return HermesReply(
      text: reply,
      sessionId: resolvedSession,
      exitCode: sawResult ? exitCode : 0,
    );
  }

  Future<void> stop() async {
    final marker = _marker;
    final active = _active;
    _marker = null;
    _active = null;
    if (marker != null) {
      try {
        await ssh.run(
          'kill "\$(cat /tmp/saku-hermes-$marker.pid 2>/dev/null)" '
          '2>/dev/null || true; '
          'rm -f /tmp/saku-hermes-$marker.pid',
        );
      } catch (_) {}
    }
    try {
      await active?.close();
    } catch (_) {}
    _binary = null;
  }

  Future<String> _requireBinary() async {
    final bin = await _findBinary();
    if (bin == null || bin.isEmpty) {
      throw StateError(
        'Hermes belum terpasang. Pasang dulu dari Setelan → AI Agents.',
      );
    }
    return bin;
  }

  Future<String> _streamText(
    String command, {
    required Duration timeout,
    void Function(String log)? onLog,
  }) async {
    final remote = await ssh.streamCommand(command);
    final buffer = StringBuffer();
    final done = Completer<void>();
    final sub = remote.stream.listen(
      (chunk) {
        buffer.write(chunk);
        onLog?.call(buffer.toString());
      },
      onError: (Object error) {
        if (!done.isCompleted) done.completeError(error);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await done.future.timeout(timeout);
    } finally {
      await sub.cancel();
      await remote.close();
    }
    return buffer.toString();
  }

  static String? _toolDetail(Object? input) {
    if (input is Map) {
      for (final key in const [
        'command',
        'path',
        'file_path',
        'query',
        'url',
        'pattern',
      ]) {
        final value = input[key];
        if (value is String && value.trim().isNotEmpty) {
          return _short(value.trim(), 240);
        }
      }
      return _short(jsonEncode(input), 240);
    }
    return null;
  }

  static String? _short(Object? value, [int max = 400]) {
    if (value == null) return null;
    var text = value.toString().replaceAll('\r\n', '\n').trim();
    if (text.isEmpty) return null;
    if (text.length > max) text = '…${text.substring(text.length - max)}';
    return text;
  }
}
