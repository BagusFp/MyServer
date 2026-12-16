import 'dart:async';

import '../services/audit_service.dart';
import 'ssh_service.dart';

class DiskSpace {
  final int totalKb;
  final int usedKb;
  final int availableKb;

  const DiskSpace({
    required this.totalKb,
    required this.usedKb,
    required this.availableKb,
  });

  double get percent =>
      totalKb <= 0 ? 0 : (usedKb / totalKb * 100).clamp(0, 100).toDouble();

  String get totalLabel => DiskRescueService.formatBytes(totalKb * 1024);
  String get usedLabel => DiskRescueService.formatBytes(usedKb * 1024);
  String get availableLabel =>
      DiskRescueService.formatBytes(availableKb * 1024);
}

class DiskRescueCandidate {
  final String id;
  final String title;
  final String detail;
  final String command;
  final int estimatedBytes;
  final bool sudo;
  final bool destructive;
  final bool selectedByDefault;

  const DiskRescueCandidate({
    required this.id,
    required this.title,
    required this.detail,
    required this.command,
    required this.estimatedBytes,
    this.sudo = false,
    this.destructive = false,
    this.selectedByDefault = true,
  });

  String get estimateLabel => DiskRescueService.formatBytes(estimatedBytes);
  String get riskLabel => destructive ? 'Hati-hati' : 'Aman';
}

class LargeFile {
  final String path;
  final int bytes;

  const LargeFile({required this.path, required this.bytes});

  String get sizeLabel => DiskRescueService.formatBytes(bytes);
}

class DiskScanResult {
  final DiskSpace? space;
  final List<DiskRescueCandidate> candidates;
  final String? error;

  const DiskScanResult({this.space, this.candidates = const [], this.error});
}

class DiskCleanStepResult {
  final DiskRescueCandidate candidate;
  final bool ok;
  final String output;

  const DiskCleanStepResult({
    required this.candidate,
    required this.ok,
    required this.output,
  });
}

class DiskCleanResult {
  final List<DiskCleanStepResult> steps;
  final DiskSpace? before;
  final DiskSpace? after;

  const DiskCleanResult({required this.steps, this.before, this.after});

  int get freedKb {
    final start = before;
    final end = after;
    if (start == null || end == null) return 0;
    return (start.usedKb - end.usedKb).clamp(0, 1 << 62);
  }

  int get estimatedBytes =>
      steps.fold<int>(0, (sum, step) => sum + step.candidate.estimatedBytes);

  bool get success => steps.every((step) => step.ok);
}

/// Membersihkan file yang aman dan terukur. Tidak pernah menghapus direktori
/// pengguna secara rekursif tanpa daftar kandidat yang eksplisit.
class DiskRescueService {
  final SshService ssh;

  DiskRescueService(this.ssh);

  /// Parse baris `df -Pk /` menjadi [DiskSpace].
  static DiskSpace? parseDf(String output) {
    for (final line in output.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 5) continue;
      final total = int.tryParse(parts[1]);
      final used = int.tryParse(parts[2]);
      final available = int.tryParse(parts[3]);
      if (total == null || used == null || available == null) continue;
      if (total <= 0) continue;
      return DiskSpace(totalKb: total, usedKb: used, availableKb: available);
    }
    return null;
  }

  /// Ukuran manusiawi (`512.0M`, `1.2GiB`, `900 KB`, `123`) ke byte.
  static int parseHumanBytes(String text) {
    final cleaned = text.trim().replaceAll(',', '.');
    final match = RegExp(
      r'([0-9]+(?:\.[0-9]+)?)\s*([KMGTP]?i?B?)',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (match == null) return 0;
    final value = double.tryParse(match.group(1) ?? '') ?? 0;
    final unit = (match.group(2) ?? '').toUpperCase();
    final power = switch (unit) {
      'K' || 'KB' || 'KIB' => 1,
      'M' || 'MB' || 'MIB' => 2,
      'G' || 'GB' || 'GIB' => 3,
      'T' || 'TB' || 'TIB' => 4,
      'P' || 'PB' || 'PIB' => 5,
      _ => 0,
    };
    var bytes = value;
    for (var i = 0; i < power; i++) {
      bytes *= 1024;
    }
    return bytes.round();
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final text = value >= 100
        ? value.toStringAsFixed(0)
        : value >= 10
        ? value.toStringAsFixed(1)
        : value.toStringAsFixed(2);
    return '$text ${units[unit]}';
  }

  static int parseDuKb(String output) {
    for (final raw in output.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final value = int.tryParse(line.split(RegExp(r'\s+')).first);
      if (value != null) return value * 1024;
    }
    return 0;
  }

  static int parseFindBytes(String output) {
    final value = int.tryParse(output.trim().split(RegExp(r'\s+')).first);
    return value ?? 0;
  }

  /// `docker system df --format '{{.Type}}|{{.Reclaimable}}'`.
  static int parseDockerReclaimable(String output) {
    var total = 0;
    for (final line in output.split('\n')) {
      final parts = line.split('|');
      if (parts.length < 2) continue;
      final type = parts[0].toLowerCase();
      if (type != 'images' && type != 'build cache') continue;
      total += parseHumanBytes(parts[1]);
    }
    return total;
  }

  static List<LargeFile> parseLargeFiles(String output) {
    final files = <LargeFile>[];
    for (final line in output.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final tab = trimmed.indexOf('\t');
      if (tab <= 0) continue;
      final bytes = int.tryParse(trimmed.substring(0, tab).trim());
      final path = trimmed.substring(tab + 1).trim();
      if (bytes == null || path.isEmpty) continue;
      files.add(LargeFile(path: path, bytes: bytes));
    }
    return files;
  }

  Future<String> _safe(String command) async {
    try {
      return await ssh.runLong(command, timeout: const Duration(seconds: 45));
    } catch (_) {
      return '';
    }
  }

  static const _scanScript = r'''
echo "__DR_DF__"
df -Pk / 2>/dev/null || true
echo "__DR_JOURNAL__"
journalctl --disk-usage 2>/dev/null || true
echo "__DR_APT__"
du -sk /var/cache/apt/archives 2>/dev/null || true
echo "__DR_DNF__"
du -sk /var/cache/dnf 2>/dev/null || true
echo "__DR_DOCKER__"
command -v docker >/dev/null 2>&1 && docker system df --format '{{.Type}}|{{.Reclaimable}}' 2>/dev/null || true
echo "__DR_LOGS__"
find /var/log -xdev -type f \( -name '*.gz' -o -name '*.1' -o -name '*.old' \) -printf '%s\n' 2>/dev/null | awk '{s+=$1} END {print s+0}'
echo "__DR_TMP__"
find /tmp /var/tmp -xdev -type f -atime +7 -printf '%s\n' 2>/dev/null | awk '{s+=$1} END {print s+0}'
echo "__DR_TRASH__"
du -sk "$HOME/.local/share/Trash/files" 2>/dev/null || true
echo "__DR_END__"
''';

  static String _section(String raw, String start, String end) {
    final a = raw.indexOf(start);
    if (a < 0) return '';
    final from = a + start.length;
    final b = raw.indexOf(end, from);
    if (b < 0) return raw.substring(from).trim();
    return raw.substring(from, b).trim();
  }

  Future<DiskScanResult> scan() async {
    try {
      final raw = await _safe(_scanScript);
      if (raw.isEmpty) {
        return const DiskScanResult(
          error: 'Tidak ada respons dari server saat memindai disk.',
        );
      }

      final space = parseDf(_section(raw, '__DR_DF__', '__DR_JOURNAL__'));
      final journalBytes =
          parseHumanBytes(_section(raw, '__DR_JOURNAL__', '__DR_APT__'));
      final aptBytes = parseDuKb(_section(raw, '__DR_APT__', '__DR_DNF__'));
      final dnfBytes = parseDuKb(_section(raw, '__DR_DNF__', '__DR_DOCKER__'));
      final dockerBytes =
          parseDockerReclaimable(_section(raw, '__DR_DOCKER__', '__DR_LOGS__'));
      final logBytes =
          parseFindBytes(_section(raw, '__DR_LOGS__', '__DR_TMP__'));
      final tmpBytes =
          parseFindBytes(_section(raw, '__DR_TMP__', '__DR_TRASH__'));
      final trashBytes =
          parseDuKb(_section(raw, '__DR_TRASH__', '__DR_END__'));

      final candidates = <DiskRescueCandidate>[
        if (journalBytes > 0)
          DiskRescueCandidate(
            id: 'journal',
            title: 'Journal systemd lama',
            detail: 'Sisakan 7 hari terakhir. Aman untuk audit jangka pendek.',
            command: 'journalctl --vacuum-time=7d',
            estimatedBytes: journalBytes,
            sudo: true,
          ),
        if (aptBytes > 0)
          DiskRescueCandidate(
            id: 'apt',
            title: 'Cache paket APT',
            detail:
                'Hanya file .deb yang sudah terpasang. Tidak menghapus aplikasi.',
            command: 'apt-get clean',
            estimatedBytes: aptBytes,
            sudo: true,
          ),
        if (dnfBytes > 0)
          DiskRescueCandidate(
            id: 'dnf',
            title: 'Cache paket DNF',
            detail: 'Cache metadata dan paket yang bisa diunduh ulang.',
            command: 'dnf clean all',
            estimatedBytes: dnfBytes,
            sudo: true,
          ),
        if (dockerBytes > 0)
          DiskRescueCandidate(
            id: 'docker',
            title: 'Image & build cache Docker',
            detail:
                'Prune image tidak terpakai. Container yang berjalan tetap aman.',
            command: 'docker system prune -af',
            estimatedBytes: dockerBytes,
            sudo: true,
            destructive: true,
            selectedByDefault: false,
          ),
        if (logBytes > 0)
          DiskRescueCandidate(
            id: 'logs',
            title: 'Log lama yang sudah dirotasi',
            detail:
                'File .gz, .1, dan .old di /var/log. Log aktif tidak disentuh.',
            command:
                "find /var/log -xdev -type f \\( -name '*.gz' "
                "-o -name '*.1' -o -name '*.old' \\) -delete",
            estimatedBytes: logBytes,
            sudo: true,
            destructive: true,
            selectedByDefault: false,
          ),
        if (tmpBytes > 0)
          DiskRescueCandidate(
            id: 'tmp',
            title: 'File temp lebih dari 7 hari',
            detail: 'Berkas di /tmp dan /var/tmp yang tidak diakses seminggu.',
            command: "find /tmp /var/tmp -xdev -type f -atime +7 -delete",
            estimatedBytes: tmpBytes,
            sudo: true,
            destructive: true,
            selectedByDefault: false,
          ),
        if (trashBytes > 0)
          DiskRescueCandidate(
            id: 'trash',
            title: 'Trash pengguna SSH',
            detail: 'Isi recycle bin akun ini. Tidak menyentuh home user lain.',
            command: 'rm -rf "\$HOME/.local/share/Trash/files"/*',
            estimatedBytes: trashBytes,
            destructive: true,
            selectedByDefault: false,
          ),
      ];

      return DiskScanResult(space: space, candidates: candidates);
    } catch (e) {
      return DiskScanResult(error: '$e');
    }
  }

  Future<DiskSpace?> readSpace() async {
    final raw = await _safe('df -Pk / 2>/dev/null');
    return parseDf(raw);
  }

  Future<DiskCleanResult> clean(
    List<DiskRescueCandidate> selected, {
    void Function(String line)? onOutput,
  }) async {
    final before = await readSpace();
    final steps = <DiskCleanStepResult>[];
    for (final candidate in selected) {
      onOutput?.call('> ${candidate.command}');
      var ok = true;
      String output;
      try {
        output = candidate.sudo
            ? await ssh.runSudo(
                candidate.command,
                timeout: const Duration(minutes: 2),
              )
            : await ssh.runLong(
                candidate.command,
                timeout: const Duration(minutes: 2),
              );
        final lower = output.toLowerCase();
        if (lower.contains('permission denied') ||
            lower.contains('not found') ||
            lower.contains('a password is required') ||
            lower.contains('incorrect password') ||
            lower.contains('sorry, try again') ||
            lower.contains('not in the sudoers')) {
          ok = false;
        }
      } catch (e) {
        ok = false;
        output = '$e';
      }
      onOutput?.call(output.trim().isEmpty ? '(selesai)' : output.trim());
      steps.add(
        DiskCleanStepResult(candidate: candidate, ok: ok, output: output),
      );
    }
    final after = await readSpace();
    final total = steps.fold<int>(
      0,
      (sum, step) => sum + step.candidate.estimatedBytes,
    );
    unawaited(
      AuditService.instance.log(
        'Disk Rescue',
        '${selected.length} kandidat dibersihkan, estimasi '
            '${formatBytes(total)}.',
        server: _serverKey(),
        risk: 'warn',
      ),
    );
    return DiskCleanResult(steps: steps, before: before, after: after);
  }

  Future<List<LargeFile>> largeFiles({int minMb = 200}) async {
    final raw = await _safe(
      "find / -xdev \\( -path /proc -o -path /sys -o -path /dev \\) -prune "
      "-o -type f -size +${minMb.clamp(1, 1024 * 1024)}M "
      "-printf '%s\\t%p\\n' 2>/dev/null | sort -rn | head -20",
    );
    return parseLargeFiles(raw);
  }

  /// Hapus satu file besar yang dipilih eksplisit oleh pengguna.
  Future<String> deleteLargeFile(String path) async {
    if (!path.startsWith('/') || path.contains('\n')) {
      throw ArgumentError('Path file tidak valid.');
    }
    final output = await ssh.runSudo(
      'rm -f -- ${SshService.quote(path)}',
      timeout: const Duration(seconds: 45),
    );
    unawaited(
      AuditService.instance.log(
        'Hapus file besar',
        path,
        server: _serverKey(),
        risk: 'danger',
      ),
    );
    return output.trim();
  }

  String? _serverKey() {
    final profile = ssh.profile;
    return profile == null ? null : '${profile.host}:${profile.port}';
  }
}
