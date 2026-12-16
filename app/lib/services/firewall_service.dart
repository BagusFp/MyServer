import '../services/ssh_service.dart';

/// Aturan firewall yang terdeteksi dari server.
class FirewallRule {
  final String port;
  final String protocol;
  final String action; // allow | deny | reject
  final String? from;

  const FirewallRule({
    required this.port,
    required this.protocol,
    required this.action,
    this.from,
  });
}

class FirewallStatus {
  final String backend; // ufw | firewalld | none
  final bool installed;
  final bool active;
  final String detail;
  final List<FirewallRule> rules;

  const FirewallStatus({
    required this.backend,
    required this.installed,
    required this.active,
    required this.detail,
    this.rules = const [],
  });
}

/// Service firewall: baca status + terapkan aturan UFW via SSH.
/// Semua perintah mutasi lewat sudo (password via stdin, aman).
class FirewallService {
  final SshService ssh;

  FirewallService(this.ssh);

  Future<FirewallStatus> check() async {
    String detected;
    try {
      detected = await ssh.run(
        'if command -v ufw >/dev/null 2>&1; then echo UFW; '
        'elif command -v firewall-cmd >/dev/null 2>&1; then echo FIREWALLD; '
        'else echo NONE; fi',
        includeStderr: true,
      );
    } catch (_) {
      return const FirewallStatus(
        backend: 'none',
        installed: false,
        active: false,
        detail: 'Tidak dapat memeriksa firewall.',
      );
    }

    final backend = detected.trim().toUpperCase();
    if (backend == 'NONE') {
      return const FirewallStatus(
        backend: 'none',
        installed: false,
        active: false,
        detail: 'Tidak ada backend firewall (ufw/firewalld) yang terpasang.',
      );
    }

    if (backend == 'FIREWALLD') {
      final state = await ssh.run(
        'firewall-cmd --state 2>&1',
        includeStderr: true,
      );
      final running = state.toLowerCase().contains('running');
      return FirewallStatus(
        backend: 'firewalld',
        installed: true,
        active: running,
        detail: state,
      );
    }

    final statusOut = await ssh.run('ufw status verbose 2>&1', includeStderr: true);
    final lower = statusOut.toLowerCase();
    final rules = <FirewallRule>[];
    for (final rawLine in statusOut.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = RegExp(
        r'^([\d/]+(?:/[a-zA-Z0-9]+)?)\s+(ALLOW|DENY|REJECT)\s+(IN|OUT)\s+(\S+)\s*$',
      ).firstMatch(line);
      if (match == null) continue;
      final portField = match.group(1)!;
      final protocol = portField.contains('/')
          ? portField.split('/').last
          : 'tcp';
      rules.add(FirewallRule(
        port: portField,
        protocol: protocol,
        action: match.group(2)!.toLowerCase(),
        from: match.group(4),
      ));
    }
    return FirewallStatus(
      backend: 'ufw',
      installed: true,
      active: lower.contains('status: active'),
      detail: statusOut,
      rules: rules,
    );
  }

  Future<String> _ufw(String op) => ssh.runSudo('ufw $op');

  Future<String> allow({required int port, required String protocol}) =>
      _ufw('allow $port/$protocol');

  Future<String> deny({required int port, required String protocol}) =>
      _ufw('deny $port/$protocol');

  Future<String> enable() => ssh.runSudo('ufw enable');

  Future<String> disable() => ssh.runSudo('ufw disable');

  Future<String> reset() => ssh.runSudo('ufw reset');

  /// Reset aman: semua aturan dihapus, tapi **port SSH tetap dibuka** + firewall
  /// diaktifkan lagi agar user tidak keluar dari akses SSH.
  Future<String> resetSafe({int sshPort = 22}) async {
    await ssh.runSudo('ufw reset');
    await ssh.runSudo('ufw allow $sshPort');
    await ssh.runSudo('ufw allow OpenSSH');
    await ssh.runSudo('ufw enable');
    return 'reset-safe';
  }

  /// Terapkan kumpulan aturan UFW (mis. preset). Sempat aman: allow SSH disertakan
  /// oleh pemanggil, bukan di sini.
  Future<String> applyRules(List<String> rules) async {
    for (final r in rules) {
      if (r.trim().isEmpty) continue;
      await ssh.runSudo('ufw ${r.trim()}');
    }
    return 'applied';
  }
}
