import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

Future<void> main() async {
  final host = Platform.environment['VPS_HOST']!;
  final user = Platform.environment['VPS_USER'] ?? 'root';
  final pass = Platform.environment['VPS_PASS']!;

  final client = SSHClient(
    await SSHSocket.connect(host, 22),
    username: user,
    onPasswordRequest: () => pass,
    onVerifyHostKey: (type, fingerprint) {
      stderr.writeln('HOSTKEY $type ${utf8.decode(fingerprint)}');
      return true;
    },
    handshakeTimeout: const Duration(seconds: 20),
    authTimeout: const Duration(seconds: 20),
  );
  await client.authenticated;

  final commands = <String, String>{
    'IDENTITAS': 'hostname; whoami; uname -a; . /etc/os-release && echo "\$PRETTY_NAME"; uptime',
    'PORTS': 'ss -tulpn 2>/dev/null | head -60',
    'SERVICES_RUNNING':
        'systemctl list-units --type=service --state=running --no-pager --plain 2>/dev/null | head -60',
    'SERVICES_ENABLED':
        'systemctl list-unit-files --type=service --state=enabled --no-pager --plain 2>/dev/null | head -60',
    'DOCKER': 'docker ps -a 2>/dev/null | head -40 || echo "docker tidak ada"',
    'BINARY':
        'for b in opencode agy code node npm pnpm python3 pip3 nginx certbot git curl docker pm2; do printf "%-10s " "\$b"; command -v "\$b" || echo "-"; done',
    'PROSES_TOP': 'ps aux --sort=-%cpu 2>/dev/null | head -18',
    'DISK_MEM': 'df -h 2>/dev/null; echo ---; free -h 2>/dev/null',
    'DIRS':
        'echo /root; ls -la /root 2>/dev/null | head -35; echo /opt; ls -la /opt 2>/dev/null | head -35; echo /var/www; ls -la /var/www 2>/dev/null | head -35',
    'NGINX':
        'nginx -T 2>/dev/null | grep -E "server_name|listen |proxy_pass|root |location " | head -80 || echo "nginx tidak ada"',
    'SYSTEMD_CUSTOM': 'find /etc/systemd/system -maxdepth 1 -name "*.service" 2>/dev/null | head -40',
    'CRONTAB': 'crontab -l 2>/dev/null | head -30 || echo "-"; echo /etc/cron.d; ls /etc/cron.d 2>/dev/null | head -20',
    'LOGS_ERR': 'journalctl -p err -n 15 --no-pager 2>/dev/null | tail -15',
  };

  for (final entry in commands.entries) {
    stdout.writeln('\n===== ${entry.key} =====');
    try {
      final out = await client.run(entry.value).timeout(const Duration(seconds: 30));
      stdout.writeln(utf8.decode(out, allowMalformed: true).trim());
    } catch (e) {
      stdout.writeln('ERROR: $e');
    }
  }

  client.close();
}
