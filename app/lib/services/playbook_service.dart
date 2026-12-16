import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/playbook_models.dart';
import 'ssh_service.dart';

/// Kumpulan playbook bawaan. Template ini tidak disimpan di perangkat dan
/// selalu tersedia, tetapi bisa diduplikasi menjadi playbook milik pengguna.
abstract final class PlaybookTemplates {
  static const healthCheck = Playbook(
    id: 'builtin-health',
    name: 'Cek kesehatan cepat',
    description:
        'Uptime, memori, disk, dan status systemd dalam satu kali jalan.',
    iconKey: 'pulse',
    builtIn: true,
    steps: [
      PlaybookStep(
        id: 'uptime',
        kind: PlaybookStepKind.check,
        label: 'Uptime server',
        command: 'uptime',
      ),
      PlaybookStep(
        id: 'memory',
        kind: PlaybookStepKind.command,
        label: 'Pemakaian memori',
        command: 'free -h',
      ),
      PlaybookStep(
        id: 'disk',
        kind: PlaybookStepKind.command,
        label: 'Pemakaian disk',
        command: 'df -h /',
      ),
      PlaybookStep(
        id: 'systemd',
        kind: PlaybookStepKind.check,
        label: 'Status systemd',
        command: 'systemctl is-system-running',
      ),
    ],
  );

  static const webReload = Playbook(
    id: 'builtin-web-reload',
    name: 'Uji & reload Nginx',
    description:
        'Validasi konfigurasi lebih dulu, baru reload. Gagal tes = tidak reload.',
    iconKey: 'globe',
    builtIn: true,
    steps: [
      PlaybookStep(
        id: 'test',
        kind: PlaybookStepKind.check,
        label: 'Tes konfigurasi Nginx',
        command: 'nginx -t',
        sudo: true,
      ),
      PlaybookStep(
        id: 'reload',
        kind: PlaybookStepKind.service,
        label: 'Reload Nginx',
        unit: 'nginx',
        action: 'reload',
      ),
      PlaybookStep(
        id: 'verify',
        kind: PlaybookStepKind.check,
        label: 'Pastikan Nginx aktif',
        command: 'systemctl is-active --quiet nginx',
      ),
    ],
  );

  static const cleanDisk = Playbook(
    id: 'builtin-clean-disk',
    name: 'Bersihkan disk aman',
    description:
        'Vacuum journal 7 hari, bersihkan cache APT, dan prune Docker tanpa volume.',
    iconKey: 'trash',
    builtIn: true,
    steps: [
      PlaybookStep(
        id: 'journal',
        kind: PlaybookStepKind.command,
        label: 'Vacuum journal 7 hari',
        command: 'journalctl --vacuum-time=7d',
        sudo: true,
        risk: PlaybookRisk.warn,
      ),
      PlaybookStep(
        id: 'apt',
        kind: PlaybookStepKind.command,
        label: 'Bersihkan cache APT',
        command: 'apt-get clean',
        sudo: true,
        risk: PlaybookRisk.warn,
      ),
      PlaybookStep(
        id: 'docker',
        kind: PlaybookStepKind.command,
        label: 'Prune Docker tanpa volume',
        command: 'docker system prune -af 2>/dev/null || true',
        sudo: true,
        risk: PlaybookRisk.warn,
      ),
      PlaybookStep(
        id: 'disk',
        kind: PlaybookStepKind.command,
        label: 'Disk setelah dibersihkan',
        command: 'df -h /',
      ),
    ],
  );

  static const deployLaravel = Playbook(
    id: 'builtin-deploy-laravel',
    name: 'Deploy Laravel',
    description:
        'Pull branch, install composer, migrasi database, lalu bersihkan cache.',
    iconKey: 'code',
    variables: ['path', 'branch'],
    builtIn: true,
    steps: [
      PlaybookStep(
        id: 'path',
        kind: PlaybookStepKind.check,
        label: 'Pastikan folder project ada',
        command: 'test -d {{path}} && echo "Folder ditemukan."',
      ),
      PlaybookStep(
        id: 'branch',
        kind: PlaybookStepKind.command,
        label: 'Ambil branch terbaru',
        command:
            'cd {{path}} && git fetch --all && git checkout {{branch}} && git pull --ff-only',
        risk: PlaybookRisk.warn,
      ),
      PlaybookStep(
        id: 'composer',
        kind: PlaybookStepKind.command,
        label: 'Install dependency produksi',
        command:
            'cd {{path}} && composer install --no-dev --prefer-dist --optimize-autoloader',
        risk: PlaybookRisk.warn,
      ),
      PlaybookStep(
        id: 'migrate',
        kind: PlaybookStepKind.command,
        label: 'Jalankan migrasi database',
        command: 'cd {{path}} && php artisan migrate --force',
        risk: PlaybookRisk.danger,
      ),
      PlaybookStep(
        id: 'optimize',
        kind: PlaybookStepKind.command,
        label: 'Segarkan cache aplikasi',
        command: 'cd {{path}} && php artisan optimize:clear',
      ),
    ],
  );

  static const all = <Playbook>[
    healthCheck,
    webReload,
    cleanDisk,
    deployLaravel,
  ];
}

/// Mengganti placeholder `{{nama}}` dengan nilai yang sudah di-shell-quote.
/// Semua variabel dianggap satu argumen; playbook bawaan memakai pola ini.
String substitutePlaybookVariables(
  String template,
  Map<String, String> variables,
) {
  var result = template;
  for (final entry in variables.entries) {
    final value = entry.value.trim();
    if (value.isEmpty) continue;
    result = result.replaceAll('{{${entry.key}}}', SshService.quote(value));
  }
  return result;
}

/// Cari variabel yang belum diisi dari placeholder yang tersisa.
List<String> missingPlaybookVariables(
  Playbook playbook,
  Map<String, String> variables,
) {
  final missing = <String>[];
  for (final name in playbook.variables) {
    if ((variables[name] ?? '').trim().isEmpty) missing.add(name);
  }
  return missing;
}

class PlaybookStepResult {
  final PlaybookStep step;
  final bool ok;
  final String output;
  final Duration duration;

  const PlaybookStepResult({
    required this.step,
    required this.ok,
    required this.output,
    required this.duration,
  });
}

class PlaybookRunResult {
  final Playbook playbook;
  final bool dryRun;
  final List<PlaybookStepResult> steps;
  final DateTime startedAt;
  final Duration duration;
  final bool cancelled;

  const PlaybookRunResult({
    required this.playbook,
    required this.dryRun,
    required this.steps,
    required this.startedAt,
    required this.duration,
    required this.cancelled,
  });

  bool get success => !cancelled && steps.every((step) => step.ok);
  bool get partial => !success && steps.any((step) => step.ok);
}

/// Menjalankan playbook langkah demi langkah. Tidak ada eksekusi paralel dan
/// playbook berhenti di langkah pertama yang gagal (jika diminta).
class PlaybookRunner {
  final SshService ssh;

  PlaybookRunner(this.ssh);

  /// Memisahkan output perintah dan exit code dari marker unik.
  @visibleForTesting
  static ({String output, int code}) parseExitOutput(
    String raw,
    String marker,
  ) {
    final re = RegExp('${RegExp.escape(marker)}(\\d+)');
    final match = re.firstMatch(raw);
    if (match == null) {
      final lower = raw.toLowerCase();
      final sudoFailed = lower.contains('a password is required') ||
          lower.contains('incorrect password') ||
          lower.contains('sorry, try again') ||
          lower.contains('not in the sudoers');
      return (output: raw.trim(), code: sudoFailed ? 1 : 0);
    }
    final code = int.tryParse(match.group(1) ?? '') ?? 1;
    final output = raw.replaceAll(match.group(0)!, '').trim();
    return (output: output, code: code);
  }

  /// Perintah dibungkus supaya kode keluar bisa dibaca dari output.
  Future<({String output, int code})> _runCommand(
    String command, {
    required bool sudo,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final marker = '__SAKU_EXIT_${DateTime.now().microsecondsSinceEpoch}__:';
    final wrapped =
        '($command)\n'
        '__saku_code=\$?\n'
        'printf "\\n$marker%s" "\$__saku_code"';
    final raw = sudo
        ? await ssh.runSudo(wrapped, timeout: timeout)
        : await ssh.runLong(wrapped, timeout: timeout);
    return parseExitOutput(raw, marker);
  }

  Future<PlaybookRunResult> run(
    Playbook playbook,
    Map<String, String> variables, {
    bool dryRun = false,
    bool Function()? cancelled,
    Future<bool> Function(PlaybookStep step)? onApproval,
    void Function(int index, PlaybookStep step)? onStepStart,
    void Function(int index, PlaybookStepResult result)? onStepDone,
    void Function(PlaybookStep step, String output)? onOutput,
  }) async {
    final startedAt = DateTime.now();
    final results = <PlaybookStepResult>[];
    var stopped = false;

    for (var index = 0; index < playbook.steps.length; index++) {
      if (cancelled?.call() ?? false) {
        stopped = true;
        break;
      }
      final step = playbook.steps[index];
      final stepStart = DateTime.now();
      onStepStart?.call(index, step);

      if (dryRun) {
        final preview = switch (step.kind) {
          PlaybookStepKind.service => 'systemctl ${step.action} ${step.unit}',
          PlaybookStepKind.wait => 'tunggu ${step.seconds} detik',
          PlaybookStepKind.approval =>
            'minta persetujuan — '
                '${step.command.trim().isEmpty ? step.label : substitutePlaybookVariables(step.command, variables)}',
          _ => substitutePlaybookVariables(step.command, variables),
        };
        final text = '> $preview';
        onOutput?.call(step, text);
        final result = PlaybookStepResult(
          step: step,
          ok: true,
          output: text,
          duration: Duration.zero,
        );
        results.add(result);
        onStepDone?.call(index, result);
        continue;
      }

      var ok = true;
      var output = '';
      try {
        switch (step.kind) {
          case PlaybookStepKind.wait:
            await Future<void>.delayed(Duration(seconds: step.seconds));
            output = 'Menunggu ${step.seconds} detik.';
            onOutput?.call(step, output);
            break;
          case PlaybookStepKind.service:
            output = await ssh.systemctl(step.action, step.unit);
            final lower = output.toLowerCase();
            ok =
                !(lower.contains('failed') ||
                    lower.contains('not found') ||
                    lower.contains('could not'));
            onOutput?.call(step, output.isEmpty ? '(tanpa output)' : output);
            break;
          case PlaybookStepKind.approval:
            final approved = onApproval == null ? true : await onApproval(step);
            ok = approved;
            output = approved
                ? 'Disetujui. Melanjutkan langkah berikutnya.'
                : 'Dibatalkan oleh pengguna.';
            onOutput?.call(step, output);
            break;
          case PlaybookStepKind.command:
          case PlaybookStepKind.check:
            final command = substitutePlaybookVariables(
              step.command,
              variables,
            );
            onOutput?.call(step, '> $command');
            final result = await _runCommand(command, sudo: step.sudo);
            output = result.output;
            ok = result.code == 0;
            onOutput?.call(step, output.isEmpty ? '(tanpa output)' : output);
            break;
        }
      } catch (e) {
        ok = false;
        output = '$e';
        onOutput?.call(step, output);
      }

      final result = PlaybookStepResult(
        step: step,
        ok: ok,
        output: output,
        duration: DateTime.now().difference(stepStart),
      );
      results.add(result);
      onStepDone?.call(index, result);
      if (!ok && playbook.stopOnFailure) {
        stopped = true;
        break;
      }
    }

    return PlaybookRunResult(
      playbook: playbook,
      dryRun: dryRun,
      steps: results,
      startedAt: startedAt,
      duration: DateTime.now().difference(startedAt),
      cancelled: stopped && !dryRun && (cancelled?.call() ?? false),
    );
  }
}
