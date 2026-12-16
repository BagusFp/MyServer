import 'dart:convert';

import 'ssh_service.dart';

/// Satu baris crontab milik user SSH.
class CronJob {
  /// Ekspresi jadwal: 5 kolom cron atau `@daily`, `@reboot`, dll.
  final String expression;
  final String command;

  /// `false` bila baris dinonaktifkan aplikasi (prefix `#SAKU-OFF#`).
  final bool enabled;

  /// Baris asli di crontab (termasuk prefix nonaktif).
  final String rawLine;

  const CronJob({
    required this.expression,
    required this.command,
    required this.enabled,
    required this.rawLine,
  });

  bool get isSpecial => expression.startsWith('@');
}

class CronService {
  /// Prefix internal; baris comment milik user tidak dianggap job.
  static const disabledPrefix = '#SAKU-OFF# ';

  final SshService ssh;
  CronService(this.ssh);

  /// Baca crontab user SSH. Baris komentar/env tetap disimpan saat menulis.
  Future<List<CronJob>> list() async {
    final lines = await rawLines();
    final jobs = <CronJob>[];
    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.isEmpty) continue;
      final disabled = trimmed.startsWith(disabledPrefix.trim());
      if (trimmed.startsWith('#') && !disabled) continue;
      final body = disabled
          ? trimmed.substring(disabledPrefix.trim().length).trimLeft()
          : trimmed;
      final parsed = parse(body);
      if (parsed == null) continue;
      jobs.add(CronJob(
        expression: parsed.$1,
        command: parsed.$2,
        enabled: !disabled,
        rawLine: line,
      ));
    }
    return jobs;
  }

  Future<List<String>> rawLines() async {
    final out = await ssh.run("crontab -l 2>/dev/null || true");
    if (out.trim().isEmpty) return <String>[];
    return out
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<void> add({
    required String expression,
    required String command,
  }) async {
    final lines = await rawLines();
    lines.add('${expression.trim()} ${_oneLine(command)}');
    await _save(lines);
  }

  Future<void> remove(CronJob job) async {
    final lines = await rawLines();
    final index = lines.indexWhere((line) => line == job.rawLine);
    if (index < 0) return;
    lines.removeAt(index);
    await _save(lines);
  }

  Future<void> setEnabled(CronJob job, bool enabled) async {
    final lines = await rawLines();
    final index = lines.indexWhere((line) => line == job.rawLine);
    if (index < 0) return;
    final line = lines[index];
    if (enabled) {
      if (line.trimLeft().startsWith(disabledPrefix.trim())) {
        final cut = line.indexOf(disabledPrefix) + disabledPrefix.length;
        lines[index] = line.substring(cut).trimLeft();
      }
    } else if (!line.trimLeft().startsWith(disabledPrefix.trim())) {
      lines[index] = '$disabledPrefix$line';
    }
    await _save(lines);
  }

  Future<void> _save(List<String> lines) async {
    final content = lines.isEmpty ? '' : '${lines.join('\n')}\n';
    final encoded = base64.encode(utf8.encode(content));
    // Quoting aman: base64 hanya berisi [A-Za-z0-9+/=].
    await ssh.run("printf %s '$encoded' | base64 -d | crontab -");
  }

  static String _oneLine(String value) =>
      value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  /// Pecah satu baris crontab menjadi (ekspresi, perintah).
  static (String, String)? parse(String body) {
    final special = RegExp(r'^(@[A-Za-z]+)\s+(.+)$').firstMatch(body);
    if (special != null) {
      return (special.group(1)!, special.group(2)!);
    }
    final m = RegExp(
      r'^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(.+)$',
    ).firstMatch(body);
    if (m == null) return null;
    final expression = [
      m.group(1)!,
      m.group(2)!,
      m.group(3)!,
      m.group(4)!,
      m.group(5)!,
    ].join(' ');
    return (expression, m.group(6)!);
  }

  /// Validasi ekspresi sebelum dikirim ke crontab.
  static bool isValidExpression(String value) {
    final text = value.trim();
    if (RegExp(r'^@(reboot|yearly|annually|monthly|weekly|daily|midnight|hourly)$')
        .hasMatch(text)) {
      return true;
    }
    final parts = text.split(RegExp(r'\s+'));
    if (parts.length != 5) return false;
    return parts.every((part) =>
        RegExp(r'^[0-9A-Za-z*/,\-]+$').hasMatch(part) &&
        !part.contains('..'));
  }
}
