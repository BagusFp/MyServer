import 'dart:convert';

import 'ssh_service.dart';

class WpSite {
  final String path;
  final String version;
  final String owner;
  final int pluginUpdates;
  final int themeUpdates;

  const WpSite({
    required this.path,
    this.version = '',
    this.owner = 'root',
    this.pluginUpdates = 0,
    this.themeUpdates = 0,
  });

  bool get hasUpdates => pluginUpdates + themeUpdates > 0;
}

class WpToolkit {
  final bool wpCli;
  final List<WpSite> sites;

  const WpToolkit({required this.wpCli, required this.sites});
}

/// Satu plugin atau tema WordPress.
class WpItem {
  final String name;
  final String type; // plugin | theme
  final String status;
  final String version;
  final String updateVersion;

  const WpItem({
    required this.name,
    required this.type,
    this.status = 'inactive',
    this.version = '',
    this.updateVersion = '',
  });

  bool get hasUpdate => updateVersion.isNotEmpty;
  bool get active => status == 'active';
}

/// Deteksi & kelola instalasi WordPress lewat WP-CLI.
class WpService {
  static const _findCommand =
      'find /var/www /home /srv /opt -maxdepth 5 -name wp-config.php '
      '-not -path "*/wp-content/*" 2>/dev/null | sort -u | head -15';

  final SshService ssh;
  WpService(this.ssh);

  Future<WpToolkit> scan() async {
    final cliRaw = await ssh.run(
      'command -v wp >/dev/null 2>&1 && echo 1 || echo 0',
    );
    final hasCli = cliRaw.trim() == '1';

    final pathsRaw = await ssh.runLong(
      _findCommand,
      timeout: const Duration(seconds: 90),
    );
    final paths = pathsRaw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.startsWith('/') && !line.contains('\r'))
        .toSet()
        .toList();
    if (paths.isEmpty) {
      return WpToolkit(wpCli: hasCli, sites: const []);
    }

    final quoted = paths.map(SshService.quote).join(' ');
    final infoRaw = await ssh.runLong(
      '''
for d in $quoted; do
  v=\$(grep -m1 "wp_version =" "\$d/wp-includes/version.php" 2>/dev/null | cut -d"'" -f2)
  o=\$(stat -c %U "\$d" 2>/dev/null || echo root)
  echo "\$d|\$v|\$o"
done
true
''',
      timeout: const Duration(seconds: 90),
    );

    final counts = <String, (int, int)>{};
    if (hasCli) {
      final countRaw = await ssh.runLong(
        '''
for d in $quoted; do
  p=\$(wp --allow-root --path="\$d" plugin list --update=available --format=count 2>/dev/null || echo 0)
  t=\$(wp --allow-root --path="\$d" theme list --update=available --format=count 2>/dev/null || echo 0)
  echo "\$d|\$p|\$t"
done
true
''',
        timeout: const Duration(seconds: 120),
      );
      for (final raw in countRaw.split('\n')) {
        final parts = raw.trim().split('|');
        if (parts.length < 3) continue;
        counts[parts[0]] = (
          int.tryParse(parts[1].trim()) ?? 0,
          int.tryParse(parts[2].trim()) ?? 0,
        );
      }
    }

    final sites = <WpSite>[];
    for (final raw in infoRaw.split('\n')) {
      final parts = raw.trim().split('|');
      if (parts.length < 3 || !parts[0].startsWith('/')) continue;
      final path = parts[0];
      final update = counts[path] ?? (0, 0);
      sites.add(WpSite(
        path: path,
        version: parts[1].trim(),
        owner: parts[2].trim().isEmpty ? 'root' : parts[2].trim(),
        pluginUpdates: update.$1,
        themeUpdates: update.$2,
      ));
    }
    return WpToolkit(wpCli: hasCli, sites: sites);
  }

  /// Update core + semua plugin + tema + skema database untuk satu situs.
  Future<String> updateAll(WpSite site) async {
    final path = SshService.quote(site.path);
    final owner = site.owner;
    final prefix = owner.isEmpty || owner == 'root'
        ? 'wp --allow-root --path=$path'
        : 'sudo -u ${SshService.quote(owner)} -- wp --path=$path';
    final command = '($prefix core update && '
        '$prefix plugin update --all && '
        '$prefix theme update --all && '
        '$prefix core update-db) '
        '&& echo __SAKU_OK__ || echo __SAKU_FAIL__';
    final out = await ssh.runSudo(
      command,
      timeout: const Duration(minutes: 12),
    );
    if (out.contains('__SAKU_FAIL__')) {
      throw StateError(_tail(out));
    }
    return _tail(out.replaceAll('__SAKU_OK__', '').trim());
  }

  Future<String> installCli() async {
    const command =
        '(curl -fsSL https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar -o /tmp/wp-cli.phar '
        '|| wget -qO /tmp/wp-cli.phar https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar) '
        '&& install -m 0755 /tmp/wp-cli.phar /usr/local/bin/wp '
        '&& /usr/local/bin/wp --allow-root --version';
    final out = await ssh.runSudo(
      command,
      timeout: const Duration(minutes: 6),
    );
    return _tail(out);
  }

  String _prefix(WpSite site) {
    final path = SshService.quote(site.path);
    final owner = site.owner;
    if (owner.isEmpty || owner == 'root') {
      return 'wp --allow-root --path=$path';
    }
    return 'sudo -u ${SshService.quote(owner)} -- wp --path=$path';
  }

  Future<List<WpItem>> plugins(WpSite site) =>
      _items(site, 'plugin');

  Future<List<WpItem>> themes(WpSite site) =>
      _items(site, 'theme');

  Future<List<WpItem>> _items(WpSite site, String type) async {
    final prefix = _prefix(site);
    final out = await ssh.runSudo(
      '$prefix $type list --format=json '
      '--fields=name,status,version,update,update_version 2>/dev/null || echo []',
      timeout: const Duration(seconds: 90),
    );
    final start = out.indexOf('[');
    final end = out.lastIndexOf(']');
    if (start < 0 || end < start) return const [];
    try {
      final decoded = jsonDecode(out.substring(start, end + 1));
      if (decoded is! List) return const [];
      return [
        for (final raw in decoded)
          if (raw is Map<String, dynamic>)
            WpItem(
              name: '${raw['name'] ?? ''}',
              type: type,
              status: '${raw['status'] ?? 'inactive'}',
              version: '${raw['version'] ?? ''}',
              updateVersion: '${raw['update_version'] ?? ''}',
            ),
      ].where((item) => item.name.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<String> updateItem(WpSite site, WpItem item) async {
    final name = item.name;
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) {
      throw StateError('Nama item tidak valid.');
    }
    final prefix = _prefix(site);
    final out = await ssh.runSudo(
      '$prefix ${item.type} update ${SshService.quote(name)} 2>&1 '
      '&& echo __SAKU_OK__ || echo __SAKU_FAIL__',
      timeout: const Duration(minutes: 5),
    );
    if (out.contains('__SAKU_FAIL__') || !out.contains('__SAKU_OK__')) {
      throw StateError(_tail(out));
    }
    return _tail(out.replaceAll('__SAKU_OK__', '').trim());
  }

  Future<bool> maintenanceActive(WpSite site) async {
    final out = await ssh.runSudo(
      '${_prefix(site)} maintenance-mode status 2>/dev/null || true',
    );
    final text = out.toLowerCase();
    return text.contains('is active') && !text.contains('not active');
  }

  Future<void> setMaintenance(WpSite site, bool active) async {
    final out = await ssh.runSudo(
      '${_prefix(site)} maintenance-mode '
      '${active ? 'activate' : 'deactivate'} 2>&1',
    );
    if (out.toLowerCase().contains('error')) {
      throw StateError(_tail(out));
    }
  }

  /// Buat instalasi WordPress baru + database + (opsional) vhost Nginx.
  Future<String> createSite({
    required String domain,
    required String path,
    required String dbName,
    required String dbUser,
    required String dbPassword,
    required String title,
    required String adminUser,
    required String adminPassword,
    required String adminEmail,
    bool nginx = true,
  }) async {
    final host = domain.trim().toLowerCase();
    if (!RegExp(
      r'^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
      r'(\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
    ).hasMatch(host)) {
      throw StateError('Domain tidak valid.');
    }
    final dir = path.trim();
    if (!dir.startsWith('/') || dir.contains('..') || dir.contains('\n')) {
      throw StateError('Folder harus path absolut tanpa "..".');
    }
    final db = _identifier(dbName, 'Nama database');
    final user = _identifier(dbUser, 'User database');
    final admin = _identifier(adminUser, 'Admin WordPress');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(adminEmail.trim())) {
      throw StateError('Email admin tidak valid.');
    }
    if (dbPassword.isEmpty ||
        adminPassword.isEmpty ||
        dbPassword.contains('\n') ||
        adminPassword.contains('\n')) {
      throw StateError('Password tidak boleh kosong/berisi baris baru.');
    }
    final slug = host.replaceAll(RegExp(r'[^a-z0-9.-]'), '-');
    final q = SshService.quote;
    final dbPass = dbPassword.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
    final p = q(dir);

    final sql = 'CREATE DATABASE IF NOT EXISTS `$db` CHARACTER SET utf8mb4 '
        'COLLATE utf8mb4_unicode_ci; '
        "CREATE USER IF NOT EXISTS '$user'@'localhost' IDENTIFIED BY '$dbPass'; "
        'GRANT ALL PRIVILEGES ON `$db`.* TO \'$user\'@\'localhost\'; '
        'FLUSH PRIVILEGES;';
    final encodedSql = base64.encode(utf8.encode(sql));
    final dbOut = await ssh.runSudo(
      "printf %s '$encodedSql' | base64 -d | "
      '(command -v mysql || command -v mariadb) 2>&1; '
      'echo "__SAKU_EXIT__\$?"',
      timeout: const Duration(seconds: 90),
    );
    if (!dbOut.contains('__SAKU_EXIT__0')) {
      throw StateError(_tail(dbOut));
    }

    final script = '''
mkdir -p $p &&
wp --allow-root --path=$p core download --force &&
wp --allow-root --path=$p config create --force --dbname=${q(db)} --dbuser=${q(user)} --dbpass=${q(dbPassword)} --dbhost=localhost --skip-check &&
wp --allow-root --path=$p core install --url=${q('http://$host')} --title=${q(title.trim())} --admin_user=${q(admin)} --admin_password=${q(adminPassword)} --admin_email=${q(adminEmail.trim())} --skip-email &&
chown -R www-data:www-data $p 2>/dev/null || true
''';
    final out = await ssh.runSudo(
      '$script && echo __SAKU_OK__ || echo __SAKU_FAIL__',
      timeout: const Duration(minutes: 12),
    );
    if (out.contains('__SAKU_FAIL__') || !out.contains('__SAKU_OK__')) {
      throw StateError(_tail(out));
    }

    var note = '';
    if (nginx) {
      try {
        final socketOut = await ssh.run(
          'ls /run/php/*.sock /var/run/php/*.sock 2>/dev/null | head -1',
        );
        final socket = socketOut.trim().isEmpty
            ? 'unix:/run/php/php-fpm.sock'
            : 'unix:${socketOut.trim()}';
        final block = '''
server {
    listen 80;
    listen [::]:80;
    server_name $host www.$host;
    root $dir;
    index index.php index.html;

    location / {
        try_files \$uri \$uri/ /index.php?\$args;
    }

    location ~ \\.php\$ {
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_pass $socket;
    }
}
''';
        final encoded = base64.encode(utf8.encode(block));
        final available = '/etc/nginx/sites-available/$slug';
        final enabled = '/etc/nginx/sites-enabled/$slug';
        await ssh.runSudo(
          'mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled && '
          'printf %s \'$encoded\' | base64 -d > "$available" && '
          'ln -sfn "$available" "$enabled" && nginx -t 2>&1 && '
          '(systemctl reload nginx 2>&1 || nginx -s reload 2>&1)',
          timeout: const Duration(seconds: 90),
        );
        note = '\nVhost Nginx: $available';
      } catch (e) {
        note = '\nVhost Nginx gagal dibuat: $e';
      }
    }
    return '${_tail(out.replaceAll('__SAKU_OK__', '').trim())}$note';
  }

  static String _identifier(String value, String label) {
    final text = value.trim();
    if (!RegExp(r'^[A-Za-z0-9_]{1,64}$').hasMatch(text)) {
      throw StateError(
        '$label hanya boleh huruf, angka, dan underscore (maks. 64).',
      );
    }
    return text;
  }

  static String _tail(String output) {
    final lines = output
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return 'Tidak ada output.';
    return lines.length <= 10
        ? lines.join('\n')
        : lines.sublist(lines.length - 10).join('\n');
  }
}
