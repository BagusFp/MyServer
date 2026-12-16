import 'dart:math' as math;

import '../data/ops_models.dart';
import 'ssh_service.dart';

// ───────────────────────────────────────────────────────────────────────────
// VPS Doctor
// ───────────────────────────────────────────────────────────────────────────

/// Pemeriksaan kesehatan menyeluruh dengan satu tombol.
class DoctorService {
  final SshService ssh;

  DoctorService(this.ssh);

  Future<DoctorReport> run() async {
    final started = DateTime.now();
    try {
      final results = await Future.wait<String>([
        ssh.runLong(
          'printf "HOSTNAME="; hostname 2>/dev/null; '
          'printf "UPTIME="; cut -d. -f1 /proc/uptime 2>/dev/null; '
          'printf "CPU="; nproc 2>/dev/null; '
          'printf "LOAD="; cut -d" " -f1-3 /proc/loadavg 2>/dev/null; '
          'printf "MEM="; free -m 2>/dev/null | awk \'/Mem:/{print \$2" "\$3" "\$7}\'; '
          'printf "SWAP="; free -m 2>/dev/null | awk \'/Swap:/{print \$2" "\$3}\'; '
          'printf "DISK="; df -P -x tmpfs -x devtmpfs 2>/dev/null | '
          'awk \'NR>1{print \$5"|"\$6}\' | head -12; '
          'printf "INODES="; df -i -P -x tmpfs -x devtmpfs 2>/dev/null | '
          'awk \'NR>1{print \$5"|"\$6}\' | head -12; '
          'printf "END=1"',
          timeout: const Duration(seconds: 40),
        ),
        ssh.run(
          'systemctl --failed --no-legend --no-pager 2>/dev/null | head -20',
        ),
        ssh.runLong(
          'if command -v apt-get >/dev/null 2>&1; then '
          'apt-get -s upgrade 2>/dev/null | grep -c "^Inst " || true; '
          'elif command -v dnf >/dev/null 2>&1; then '
          'dnf -q check-update 2>/dev/null | grep -c "^[a-zA-Z0-9]" || true; '
          'else echo 0; fi',
          timeout: const Duration(seconds: 45),
        ),
        ssh.run(
          'test -f /var/run/reboot-required && echo yes || echo no',
        ),
        ssh.run(
          'if command -v docker >/dev/null 2>&1; then '
          'docker ps -a --filter health=unhealthy --format '
          '"{{.Names}}|{{.Status}}" 2>/dev/null; fi',
        ),
        ssh.run(
          'timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown',
        ),
        ssh.run(
          'dmesg 2>/dev/null | grep -i -E "out of memory|oom-kill" | tail -5 || true',
        ),
        ssh.run(
          'journalctl -p 3 -n 5 --no-pager 2>/dev/null | tail -5 || true',
        ),
      ]);

      final system = _parseKeyValues(results[0]);
      final findings = <DoctorFinding>[];

      final cpu = int.tryParse(system['CPU'] ?? '') ?? 1;
      final loads = (system['LOAD'] ?? '')
          .split(RegExp(r'\s+'))
          .where((e) => e.isNotEmpty)
          .map(double.tryParse)
          .whereType<double>()
          .toList();
      final load1 = loads.isNotEmpty ? loads.first : 0;
      if (load1 > cpu * 2) {
        findings.add(DoctorFinding(
          id: 'load',
          title: 'Load CPU sangat tinggi',
          detail: 'Load 1 menit ${load1.toStringAsFixed(2)} pada $cpu core. '
              'Cek proses dengan Process Manager.',
          severity: DoctorSeverity.critical,
        ));
      } else if (load1 > cpu) {
        findings.add(DoctorFinding(
          id: 'load',
          title: 'Load CPU di atas kapasitas',
          detail: 'Load 1 menit ${load1.toStringAsFixed(2)} pada $cpu core.',
          severity: DoctorSeverity.warning,
        ));
      } else {
        findings.add(DoctorFinding(
          id: 'load',
          title: 'Load CPU normal',
          detail: 'Load ${load1.toStringAsFixed(2)} pada $cpu core.',
          severity: DoctorSeverity.ok,
        ));
      }

      final mem = (system['MEM'] ?? '').split(' ').map(int.tryParse).toList();
      if (mem.length >= 3) {
        final total = mem[0] ?? 0;
        final used = mem[1] ?? 0;
        final available = mem[2] ?? 0;
        final pct = total > 0 ? used / total * 100 : 0.0;
        findings.add(DoctorFinding(
          id: 'memory',
          title: pct >= 90
              ? 'Memori hampir habis'
              : pct >= 80
                  ? 'Memori tinggi'
                  : 'Memori aman',
          detail: '$used MB terpakai dari $total MB '
              '(${pct.toStringAsFixed(0)}%), $available MB tersedia.',
          severity: pct >= 90
              ? DoctorSeverity.critical
              : pct >= 80
                  ? DoctorSeverity.warning
                  : DoctorSeverity.ok,
        ));
      }

      final swap = (system['SWAP'] ?? '').split(' ').map(int.tryParse).toList();
      if (swap.length >= 2 && (swap[0] ?? 0) > 0) {
        final total = swap[0] ?? 0;
        final used = swap[1] ?? 0;
        final pct = total > 0 ? used / total * 100 : 0.0;
        if (pct >= 80) {
          findings.add(DoctorFinding(
            id: 'swap',
            title: 'Swap hampir penuh',
            detail: '$used MB dari $total MB swap terpakai '
                '(${pct.toStringAsFixed(0)}%).',
            severity: DoctorSeverity.warning,
          ));
        }
      }

      final disks = _parseDiskLines(system['DISK'] ?? '');
      if (disks.isNotEmpty) {
        final highest = disks.reduce((a, b) => a.$1 >= b.$1 ? a : b);
        findings.add(DoctorFinding(
          id: 'disk',
          title: highest.$1 >= 90
              ? 'Disk hampir penuh'
              : highest.$1 >= 80
                  ? 'Ruang disk menipis'
                  : 'Ruang disk aman',
          detail: 'Mount ${highest.$2} terpakai ${highest.$1.toStringAsFixed(0)}%. '
              '${disks.where((d) => d.$1 >= 80).length} mount di atas 80%.',
          severity: highest.$1 >= 90
              ? DoctorSeverity.critical
              : highest.$1 >= 80
                  ? DoctorSeverity.warning
                  : DoctorSeverity.ok,
          actionLabel: 'Buka file manager',
        ));
      }

      final inodes = _parseDiskLines(system['INODES'] ?? '');
      for (final inode in inodes) {
        if (inode.$1 >= 90) {
          findings.add(DoctorFinding(
            id: 'inodes-${inode.$2}',
            title: 'Inode hampir habis',
            detail: 'Mount ${inode.$2} memakai ${inode.$1.toStringAsFixed(0)}% '
                'inode. Banyak file kecil bisa memenuhi inode.',
            severity: DoctorSeverity.warning,
          ));
        }
      }

      final failed = results[1]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e.contains('.service'))
          .toList();
      findings.add(DoctorFinding(
        id: 'services',
        title: failed.isEmpty
            ? 'Semua service systemd aktif'
            : '${failed.length} service gagal',
        detail: failed.isEmpty
            ? 'Tidak ada unit systemd dalam keadaan failed.'
            : failed.take(6).map((e) => e.split(RegExp(r'\s+')).first).join(', '),
        severity: failed.isEmpty ? DoctorSeverity.ok : DoctorSeverity.warning,
      ));

      final updates = int.tryParse(
            results[2].split('\n').map((e) => e.trim()).lastWhere(
                  (e) => int.tryParse(e) != null,
                  orElse: () => '0',
                ),
          ) ??
          0;
      findings.add(DoctorFinding(
        id: 'updates',
        title: updates == 0
            ? 'Sistem sudah terbaru'
            : '$updates paket bisa diperbarui',
        detail: updates == 0
            ? 'Tidak ada pembaruan paket yang menunggu.'
            : 'Jalankan pembaruan dari Setelan → Maintenance.',
        severity: updates == 0 ? DoctorSeverity.ok : DoctorSeverity.warning,
        actionLabel: updates == 0 ? null : 'Buka Setelan',
      ));

      final reboot = results[3].trim().toLowerCase() == 'yes';
      if (reboot) {
        findings.add(const DoctorFinding(
          id: 'reboot',
          title: 'Reboot diperlukan',
          detail: 'Ada pembaruan kernel atau library yang menunggu reboot.',
          severity: DoctorSeverity.warning,
          actionLabel: 'Reboot dari dashboard',
        ));
      }

      final unhealthy = results[4]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (unhealthy.isNotEmpty) {
        findings.add(DoctorFinding(
          id: 'docker-unhealthy',
          title: '${unhealthy.length} container tidak sehat',
          detail: unhealthy.take(4).join(', '),
          severity: DoctorSeverity.warning,
          actionLabel: 'Buka Docker',
        ));
      }

      final ntp = results[5].trim().toLowerCase();
      if (ntp == 'no' || ntp == 'false') {
        findings.add(const DoctorFinding(
          id: 'time',
          title: 'Waktu server tidak tersinkron',
          detail: 'NTP tidak aktif. Sertifikat dan log bisa memiliki waktu '
              'yang salah.',
          severity: DoctorSeverity.warning,
        ));
      }

      final oom = results[6]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (oom.isNotEmpty) {
        findings.add(DoctorFinding(
          id: 'oom',
          title: 'Pernah kehabisan memori (OOM)',
          detail: oom.last,
          severity: DoctorSeverity.warning,
        ));
      }

      final journalErrors = results[7]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (journalErrors.isNotEmpty) {
        findings.add(DoctorFinding(
          id: 'journal-errors',
          title: 'Ada error di journal sistem',
          detail: journalErrors.last,
          severity: DoctorSeverity.warning,
          actionLabel: 'Buka log viewer',
        ));
      }

      final uptime = int.tryParse(system['UPTIME'] ?? '') ?? 0;
      if (uptime > 0) {
        final days = uptime ~/ 86400;
        findings.add(DoctorFinding(
          id: 'uptime',
          title: 'Server berjalan ${days > 0 ? '$days hari' : 'kurang dari sehari'}',
          detail: 'Hostname ${system['HOSTNAME'] ?? '—'}.',
          severity: DoctorSeverity.info,
        ));
      }

      return DoctorReport(
        findings: findings,
        checkedAt: DateTime.now(),
        duration: DateTime.now().difference(started),
      );
    } catch (e) {
      return DoctorReport(
        checkedAt: DateTime.now(),
        duration: DateTime.now().difference(started),
        error: friendlySshError('$e'),
      );
    }
  }

  static Map<String, String> _parseKeyValues(String raw) {
    final map = <String, String>{};
    String? current;
    final buffer = <String>[];
    void flush() {
      if (current != null) map[current] = buffer.join('\n').trim();
    }

    for (final line in raw.split('\n')) {
      final match = RegExp(r'^([A-Z_]+)=(.*)$').firstMatch(line.trim());
      if (match != null) {
        flush();
        current = match.group(1);
        buffer
          ..clear()
          ..add(match.group(2) ?? '');
      } else if (current != null) {
        buffer.add(line);
      }
    }
    flush();
    return map;
  }

  static List<(double, String)> _parseDiskLines(String raw) {
    final list = <(double, String)>[];
    for (final line in raw.split('\n')) {
      final parts = line.split('|');
      if (parts.length < 2) continue;
      final pct = double.tryParse(parts[0].replaceAll('%', '').trim());
      if (pct == null) continue;
      list.add((pct, parts[1].trim()));
    }
    return list;
  }
}

// ───────────────────────────────────────────────────────────────────────────
// SSL & domain monitor
// ───────────────────────────────────────────────────────────────────────────

class SslService {
  final SshService ssh;

  SslService(this.ssh);

  static final _hostPattern = RegExp(r'^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$');

  static String normalizeHost(String value) {
    var host = value.trim().toLowerCase();
    host = host.replaceFirst(RegExp(r'^https?://'), '');
    host = host.split('/').first;
    host = host.split(':').first;
    return host;
  }

  static bool isValidHost(String host) =>
      _hostPattern.hasMatch(host) && host.contains('.');

  Future<DomainCheck> check(String host, {int port = 443}) async {
    final clean = normalizeHost(host);
    if (!isValidHost(clean)) {
      return DomainCheck(
        host: clean,
        port: port,
        error: 'Hostname tidak valid.',
        checkedAt: DateTime.now(),
      );
    }
    final qHost = SshService.quote(clean);
    final qConnect = SshService.quote('$clean:$port');
    final command = '''
HTTP=\$(curl -s -o /dev/null -w '%{http_code}|%{redirect_url}' --max-time 12 https://$clean 2>/dev/null || echo '000|')
printf 'HTTP|%s\\n' "\$HTTP"
CERT=\$(echo | timeout 14 openssl s_client -servername $qHost -connect $qConnect 2>/dev/null)
if [ -n "\$CERT" ]; then
  END=\$(printf '%s\\n' "\$CERT" | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
  START=\$(printf '%s\\n' "\$CERT" | openssl x509 -noout -startdate 2>/dev/null | cut -d= -f2)
  ISSUER=\$(printf '%s\\n' "\$CERT" | openssl x509 -noout -issuer 2>/dev/null | sed 's/^issuer=//')
  END_TS=\$(date -d "\$END" +%s 2>/dev/null)
  START_TS=\$(date -d "\$START" +%s 2>/dev/null)
  printf 'END|%s\\n' "\$END_TS"
  printf 'START|%s\\n' "\$START_TS"
  printf 'ISSUER|%s\\n' "\$ISSUER"
else
  printf 'CERTERR|1\\n'
fi
HSTS=\$(curl -s -I --max-time 10 https://$clean 2>/dev/null | grep -i '^strict-transport-security' | head -1)
if [ -n "\$HSTS" ]; then printf 'HSTS|1\\n'; else printf 'HSTS|0\\n'; fi
''';
    final raw = await ssh.runLong(command, timeout: const Duration(seconds: 45));
    final values = <String, String>{};
    for (final line in raw.split('\n')) {
      final index = line.indexOf('|');
      if (index <= 0) continue;
      values[line.substring(0, index)] = line.substring(index + 1);
    }
    final http = (values['HTTP'] ?? '000|').split('|');
    final status = int.tryParse(http.first);
    final end = int.tryParse(values['END'] ?? '');
    final start = int.tryParse(values['START'] ?? '');
    return DomainCheck(
      host: clean,
      port: port,
      statusCode: status == null || status == 0 ? null : status,
      redirectTo: http.length > 1 && http[1].isNotEmpty ? http[1] : null,
      issuer: values['ISSUER'],
      validFrom: start == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(start * 1000),
      validTo: end == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(end * 1000),
      hsts: values['HSTS'] == '1',
      error: values.containsKey('CERTERR')
          ? 'Sertifikat tidak bisa dibaca dari server.'
          : null,
      checkedAt: DateTime.now(),
    );
  }

  Future<List<DomainCheck>> checkMany(List<MonitoredDomain> domains) async {
    final results = <DomainCheck>[];
    for (final domain in domains) {
      try {
        results.add(await check(domain.host, port: domain.port));
      } catch (e) {
        results.add(DomainCheck(
          host: domain.host,
          port: domain.port,
          error: '$e',
          checkedAt: DateTime.now(),
        ));
      }
    }
    results.sort((a, b) {
      final da = a.daysLeft ?? 9999;
      final db = b.daysLeft ?? 9999;
      return da.compareTo(db);
    });
    return results;
  }
}

// ───────────────────────────────────────────────────────────────────────────
// Security panel
// ───────────────────────────────────────────────────────────────────────────

class SecurityService {
  final SshService ssh;

  SecurityService(this.ssh);

  Future<String> _runMaybeSudo(String command) async {
    final output = await ssh.run(command, includeStderr: true);
    final lower = output.toLowerCase();
    if (ssh.profile?.username != 'root' &&
        (lower.contains('permission denied') ||
            lower.contains('must be root') ||
            lower.contains('a password is required') ||
            lower.contains('access denied'))) {
      try {
        return await ssh.runSudo(command, timeout: const Duration(seconds: 40));
      } catch (_) {
        return output;
      }
    }
    return output;
  }

  Future<SecurityReport> run() async {
    try {
      final results = await Future.wait<String>([
        _runMaybeSudo(
          'if command -v ufw >/dev/null 2>&1; then echo "INSTALLED"; '
          'ufw status verbose 2>&1 | head -12; '
          'elif command -v firewall-cmd >/dev/null 2>&1; then echo "FIREWALLD"; '
          'firewall-cmd --state 2>&1; firewall-cmd --list-all 2>&1 | head -12; '
          'else echo "MISSING"; fi',
        ),
        ssh.run(
          'echo "ACTIVE=\$(systemctl is-active fail2ban 2>/dev/null || echo unknown)"; '
          'fail2ban-client status 2>/dev/null | head -20 || true',
        ),
        ssh.run(
          'journalctl -u ssh -u sshd --since "24 hours ago" --no-pager 2>/dev/null '
          '| grep -ci "failed password" || '
          'grep -ci "Failed password" /var/log/auth.log 2>/dev/null || echo 0',
        ),
        ssh.run(
          'journalctl -u ssh -u sshd --since "24 hours ago" --no-pager 2>/dev/null '
          '| grep -i "failed password" | tail -5 || '
          'grep -i "Failed password" /var/log/auth.log 2>/dev/null | tail -5 || true',
        ),
        ssh.run(
          'last -n 8 -w 2>/dev/null | head -10 || true',
        ),
        ssh.run(
          'ss -tulpn 2>/dev/null | awk \'NR>1{print \$1" "\$5" "\$7}\' | head -40 || '
          'netstat -tulpn 2>/dev/null | awk \'NR>2{print \$1" "\$4" "\$7}\' | head -40 || true',
        ),
        ssh.run(
          'sshd -T 2>/dev/null | grep -E "^(permitrootlogin|passwordauthentication)" || '
          'grep -Ei "^(PermitRootLogin|PasswordAuthentication)" '
          '/etc/ssh/sshd_config 2>/dev/null || true',
        ),
        ssh.runLong(
          'if command -v apt-get >/dev/null 2>&1; then '
          'apt-get -s upgrade 2>/dev/null | grep -c "^Inst " || true; '
          'elif command -v dnf >/dev/null 2>&1; then '
          'dnf -q check-update 2>/dev/null | grep -c "^[a-zA-Z0-9]" || true; '
          'else echo 0; fi',
          timeout: const Duration(seconds: 45),
        ),
        ssh.run(
          'test -f /var/run/reboot-required && echo yes || echo no',
        ),
      ]);

      final firewallRaw = results[0];
      final firewallInstalled = firewallRaw.contains('INSTALLED') ||
          firewallRaw.contains('FIREWALLD');
      final firewallActive = firewallRaw.toLowerCase().contains('status: active') ||
          firewallRaw.toLowerCase().contains('running');
      final fail2banRaw = results[1];
      final fail2banActive =
          fail2banRaw.toLowerCase().contains('active=active');
      final fail2banInstalled = fail2banRaw.contains('Status for the jail') ||
          fail2banRaw.toLowerCase().contains('active=active') ||
          fail2banRaw.toLowerCase().contains('active=failed');

      final failedLogins = int.tryParse(
            results[2].split('\n').map((e) => e.trim()).lastWhere(
                  (e) => int.tryParse(e) != null,
                  orElse: () => '0',
                ),
          ) ??
          0;
      final failedSamples = results[3]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final lastLogins = results[4]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && !e.startsWith('wtmp'))
          .take(8)
          .toList();
      final openPorts = results[5]
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final sshd = results[6];
      String sshValue(String key) {
        final match = RegExp('^${RegExp.escape(key)}\\s+(\\S+)',
                caseSensitive: false, multiLine: true)
            .firstMatch(sshd);
        return match?.group(1) ?? 'unknown';
      }

      final updates = int.tryParse(
            results[7].split('\n').map((e) => e.trim()).lastWhere(
                  (e) => int.tryParse(e) != null,
                  orElse: () => '0',
                ),
          ) ??
          0;

      return SecurityReport(
        firewallInstalled: firewallInstalled,
        firewallActive: firewallActive,
        firewallDetail: firewallRaw.trim(),
        fail2banInstalled: fail2banInstalled,
        fail2banActive: fail2banActive,
        fail2banDetail: fail2banRaw.trim(),
        failedLogins24h: failedLogins,
        failedLoginSamples: failedSamples,
        lastLogins: lastLogins,
        openPorts: openPorts,
        sshRootLogin: sshValue('permitrootlogin'),
        sshPasswordAuth: sshValue('passwordauthentication'),
        pendingUpdates: updates,
        rebootRequired: results[8].trim().toLowerCase() == 'yes',
        checkedAt: DateTime.now(),
      );
    } catch (e) {
      return SecurityReport(
        checkedAt: DateTime.now(),
        error: friendlySshError('$e'),
      );
    }
  }
}

/// Pesan error SSH yang lebih ramah untuk pengguna.
String friendlySshError(String raw) {
  final text = raw.toLowerCase();
  if (text.contains('open failed') || text.contains('open error')) {
    return 'Server menolak membuka sesi SSH baru karena terlalu banyak sesi '
        'bersamaan. Tutup terminal atau log live lain, lalu periksa ulang.';
  }
  if (text.contains('connection') ||
      text.contains('socket') ||
      text.contains('closed')) {
    return 'Koneksi SSH terputus saat memeriksa server. Coba sambungkan ulang.';
  }
  return raw;
}

/// Helper kecil yang dipakai beberapa layar untuk memformat persentase.
double safeRatio(int value, int total) =>
    total <= 0 ? 0 : (value / total * 100).clamp(0, 100).toDouble();

int clampPercent(num value) => math.min(100, math.max(0, value.round()));
