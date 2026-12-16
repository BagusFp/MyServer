import 'app_store_service.dart';
import 'ssh_service.dart';

/// Satu unit systemd yang ditemukan untuk sebuah aplikasi.
class AppServiceState {
  final String unit;
  final String activeState;
  final String subState;
  final int pid;
  final String since;
  final int memoryBytes;

  const AppServiceState({
    required this.unit,
    required this.activeState,
    required this.subState,
    required this.pid,
    required this.since,
    required this.memoryBytes,
  });

  bool get active => activeState == 'active';
  bool get running => pid > 0;

  String get memoryLabel {
    if (memoryBytes <= 0) return '-';
    final mb = memoryBytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }
}

/// Ringkasan runtime satu aplikasi App Store.
class AppRuntime {
  final bool installed;
  final String? version;
  final String? unit;
  final List<AppServiceState> services;
  final List<String> ports;
  final String? configPath;
  final bool configExists;
  final String? info;
  final String? error;

  const AppRuntime({
    required this.installed,
    this.version,
    this.unit,
    this.services = const [],
    this.ports = const [],
    this.configPath,
    this.configExists = false,
    this.info,
    this.error,
  });

  bool get hasService => services.isNotEmpty;
  bool get serviceActive => services.any((s) => s.active);
}

/// Aksi cepat yang aman dijalankan dari layar Kelola.
class AppQuickAction {
  final String id;
  final String label;
  final String labelEn;
  final String description;
  final String descriptionEn;
  final String command;
  final bool dangerous;
  final bool needsRoot;
  final Duration timeout;
  final String iconKey;

  const AppQuickAction({
    required this.id,
    required this.label,
    required this.labelEn,
    this.description = '',
    this.descriptionEn = '',
    required this.command,
    this.dangerous = false,
    this.needsRoot = false,
    this.timeout = const Duration(seconds: 90),
    this.iconKey = 'terminal',
  });
}

/// Perintah siap pakai di Terminal.
class AppTerminalPreset {
  final String label;
  final String labelEn;
  final String command;

  const AppTerminalPreset({
    required this.label,
    required this.labelEn,
    required this.command,
  });
}

/// Konfigurasi kelola per aplikasi. Semua 33 aplikasi punya entri default,
/// sehingga minimal tersedia Service Control + info versi + port.
class AppControl {
  final String appId;
  final String? configPath;
  final int? webPort;
  final String? webPath;
  final bool webHttps;
  final String? webLabel;
  final String? webLabelEn;
  final List<AppQuickAction> actions;
  final List<AppTerminalPreset> presets;
  final String? infoCommand;
  final List<int> ports;

  const AppControl({
    required this.appId,
    this.configPath,
    this.webPort,
    this.webPath,
    this.webHttps = false,
    this.webLabel,
    this.webLabelEn,
    this.actions = const [],
    this.presets = const [],
    this.infoCommand,
    this.ports = const [],
  });
}

class AppControlService {
  final SshService ssh;
  AppControlService(this.ssh);

  static AppControl controlFor(StoreApp app) {
    final extra = _catalog[app.id];
    return AppControl(
      appId: app.id,
      configPath: extra?.configPath,
      webPort: extra?.webPort,
      webPath: extra?.webPath,
      webHttps: extra?.webHttps ?? false,
      webLabel: extra?.webLabel,
      webLabelEn: extra?.webLabelEn,
      actions: extra?.actions ?? const [],
      presets: extra?.presets ?? const [],
      infoCommand: extra?.infoCommand,
      ports: extra?.ports ?? const [],
    );
  }

  /// Cek status runtime satu aplikasi tanpa memindai seluruh katalog.
  Future<AppRuntime> inspect(StoreApp app) async {
    final control = controlFor(app);
    final units = app.serviceUnits
        .map((unit) => SshService.quote(unit))
        .toList();
    final ports = control.ports;
    final script = StringBuffer();
    script.writeln('if (${app.checkCommand}) >/dev/null 2>&1; then');
    script.writeln("  echo 'I:1'");
    if (app.versionCommand != null) {
      script.writeln(
        "  printf 'V:'; (${app.versionCommand}) 2>&1 | head -n 1; echo",
      );
    }
    script.writeln('else');
    script.writeln("  echo 'I:0'");
    script.writeln('fi');

    if (units.isNotEmpty) {
      // Pilih unit pertama yang benar-benar ada di systemd.
      script.writeln('_saku_unit=""');
      script.writeln('for _saku_u in ${units.join(' ')}; do');
      script.writeln(
        '  if systemctl cat "\$_saku_u" >/dev/null 2>&1; then '
        '_saku_unit="\$_saku_u"; break; fi',
      );
      script.writeln('done');
      script.writeln(
        '[ -z "\$_saku_unit" ] && _saku_unit=${units.first}',
      );
      script.writeln("echo 'UNIT:'\"\$_saku_unit\"");
      script.writeln(
        'systemctl show "\$_saku_unit" '
        '-p ActiveState -p SubState -p MainPID '
        '-p ActiveEnterTimestamp -p MemoryCurrent 2>/dev/null '
        "| sed 's/^/S:/'",
      );
    }

    if (control.configPath != null) {
      final configPath = control.configPath!;
      final existsCheck = configPath.startsWith('~')
          ? '"\$HOME${configPath.substring(1)}"'
          : SshService.quote(configPath);
      script.writeln(
        'if test -e $existsCheck; then '
        "echo 'C:1'; else echo 'C:0'; fi",
      );
    }

    if (ports.isNotEmpty) {
      final pattern = ports.map((port) => ':$port').join('|');
      script.writeln(
        'ss -tulpn 2>/dev/null '
        "| grep -E '$pattern' | head -n 12 | sed 's/^/P:/'",
      );
    } else {
      script.writeln(
        'ss -tulpn 2>/dev/null | grep LISTEN | head -n 12 | sed \'s/^/P:/\'',
      );
    }

    if (control.infoCommand != null) {
      script.writeln('if (${app.checkCommand}) >/dev/null 2>&1; then');
      script.writeln("  echo 'X:BEGIN'");
      script.writeln('  (${control.infoCommand}) 2>&1 | head -n 60');
      script.writeln("  echo 'X:END'");
      script.writeln('fi');
    }
    script.writeln('true');

    String output;
    try {
      output = await ssh.runLong(
        script.toString(),
        timeout: const Duration(seconds: 75),
      );
    } catch (e) {
      return AppRuntime(
        installed: false,
        configPath: control.configPath,
        error: '$e',
      );
    }
    return parseRuntime(app, control, output);
  }

  static AppRuntime parseRuntime(
    StoreApp app,
    AppControl control,
    String output,
  ) {
    var installed = false;
    String? version;
    String? unit;
    final services = <AppServiceState>[];
    var configExists = false;
    final ports = <String>[];
    final info = StringBuffer();
    var inInfo = false;

    var currentUnit = '';
    var activeState = '';
    var subState = '';
    var pid = 0;
    var since = '';
    var memory = 0;

    void flushUnit() {
      if (currentUnit.trim().isEmpty) return;
      services.add(AppServiceState(
        unit: currentUnit.trim(),
        activeState: activeState.trim(),
        subState: subState.trim(),
        pid: pid,
        since: since.trim(),
        memoryBytes: memory,
      ));
      currentUnit = '';
      activeState = '';
      subState = '';
      pid = 0;
      since = '';
      memory = 0;
    }

    for (final raw in output.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('I:')) {
        installed = line.substring(2).trim() == '1';
      } else if (line.startsWith('V:')) {
        final value = AppStoreService.cleanVersion(line.substring(2));
        if (value.isNotEmpty) version = value;
      } else if (line.startsWith('UNIT:')) {
        flushUnit();
        unit = line.substring(5).trim();
        currentUnit = unit;
      } else if (line.startsWith('S:')) {
        final body = line.substring(2);
        final eq = body.indexOf('=');
        if (eq < 0) continue;
        final key = body.substring(0, eq).trim();
        final value = body.substring(eq + 1).trim();
        switch (key) {
          case 'ActiveState':
            activeState = value;
          case 'SubState':
            subState = value;
          case 'MainPID':
            pid = int.tryParse(value) ?? 0;
          case 'ActiveEnterTimestamp':
            since = value;
          case 'MemoryCurrent':
            memory = int.tryParse(value) ?? 0;
        }
      } else if (line.startsWith('C:')) {
        configExists = line.substring(2).trim() == '1';
      } else if (line.startsWith('P:')) {
        final value = line.substring(2).trim();
        if (value.isNotEmpty) ports.add(value);
      } else if (line.startsWith('X:BEGIN')) {
        inInfo = true;
      } else if (line.startsWith('X:END')) {
        inInfo = false;
      } else if (inInfo) {
        info.writeln(line);
      }
    }
    flushUnit();

    return AppRuntime(
      installed: installed,
      version: version,
      unit: unit,
      services: services,
      ports: ports,
      configPath: control.configPath,
      configExists: configExists,
      info: info.toString().trim().isEmpty ? null : info.toString().trim(),
    );
  }

  Future<String> serviceAction(String unit, String action) async {
    final clean = action.trim();
    const allowed = {
      'start',
      'stop',
      'restart',
      'reload',
      'enable',
      'disable',
    };
    if (!allowed.contains(clean)) {
      throw StateError('Aksi service tidak dikenal: $action');
    }
    final command = clean == 'enable' || clean == 'disable'
        ? 'systemctl $clean --now ${SshService.quote(unit)} 2>&1'
        : 'systemctl $clean ${SshService.quote(unit)} 2>&1';
    final output = await ssh.runSudo(
      command,
      timeout: const Duration(seconds: 90),
    );
    final text = output.trim();
    return text.isEmpty ? 'Perintah $clean $unit selesai.' : text;
  }

  Future<String> logs(String unit, {int lines = 100}) async {
    final output = await ssh.runSudo(
      'journalctl -u ${SshService.quote(unit)} -n $lines --no-pager 2>&1 '
      '|| tail -n $lines /var/log/syslog 2>&1',
      timeout: const Duration(seconds: 60),
    );
    return output.trim().isEmpty ? 'Belum ada log.' : output.trim();
  }

  Future<String> runQuickAction(AppQuickAction action) async {
    final output = action.needsRoot
        ? await ssh.runSudo(action.command, timeout: action.timeout)
        : await ssh.runLong(action.command, timeout: action.timeout);
    final text = output.trim();
    return text.isEmpty ? 'Selesai tanpa output.' : text;
  }

  /// Ringkasan trafik Nginx dari access.log: total, IP, path, status.
  Future<String> nginxAnalytics() async {
    const script = r'''
LOG=$(ls -1 /var/log/nginx/access.log 2>/dev/null | head -n 1)
if [ -z "$LOG" ] || [ ! -r "$LOG" ]; then
  echo "access.log Nginx tidak ditemukan."
  exit 0
fi
echo "Log: $LOG"
echo "Total request: $(wc -l < "$LOG")"
echo
echo "Top 10 IP:"
awk '{print $1}' "$LOG" | sort | uniq -c | sort -rn | head -n 10
echo
echo "Top 10 path:"
awk '{print $7}' "$LOG" | sort | uniq -c | sort -rn | head -n 10
echo
echo "Status code:"
awk '{print $9}' "$LOG" | sort | uniq -c | sort -rn | head -n 12
echo
echo "4xx/5xx terakhir:"
awk '$9 ~ /^[45]/ {print $9, $7}' "$LOG" | tail -n 15
''';
    final output = await ssh.runSudo(
      script,
      timeout: const Duration(seconds: 90),
    );
    return output.trim().isEmpty ? 'Belum ada data trafik.' : output.trim();
  }

  static const _catalog = <String, AppControl>{
    'nginx': AppControl(
      appId: 'nginx',
      configPath: '/etc/nginx',
      ports: [80, 443],
      actions: [
        AppQuickAction(
          id: 'test',
          label: 'Tes konfigurasi',
          labelEn: 'Test configuration',
          command: 'nginx -t 2>&1',
          needsRoot: true,
          iconKey: 'check',
        ),
        AppQuickAction(
          id: 'analytics',
          label: 'Analitik trafik',
          labelEn: 'Traffic analytics',
          description: 'Top IP, path, dan status code dari access.log.',
          descriptionEn: 'Top IPs, paths and status codes from access.log.',
          command: '',
          iconKey: 'chart',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Tes & reload Nginx',
          labelEn: 'Test & reload Nginx',
          command: 'sudo nginx -t && sudo systemctl reload nginx',
        ),
        AppTerminalPreset(
          label: 'Lihat site aktif',
          labelEn: 'List enabled sites',
          command: 'ls -l /etc/nginx/sites-enabled/ 2>/dev/null || '
              'ls -l /etc/nginx/conf.d/',
        ),
      ],
    ),
    'apache': AppControl(
      appId: 'apache',
      configPath: '/etc/apache2',
      ports: [80, 443],
      actions: [
        AppQuickAction(
          id: 'test',
          label: 'Tes konfigurasi',
          labelEn: 'Test configuration',
          command: 'apachectl configtest 2>&1 || httpd -t 2>&1',
          needsRoot: true,
          iconKey: 'check',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Tes & reload Apache',
          labelEn: 'Test & reload Apache',
          command: 'sudo apachectl configtest && sudo systemctl reload apache2',
        ),
        AppTerminalPreset(
          label: 'Daftar vhost',
          labelEn: 'List vhosts',
          command: 'apachectl -S 2>&1 || httpd -S 2>&1',
        ),
      ],
    ),
    'mariadb': AppControl(
      appId: 'mariadb',
      configPath: '/etc/mysql',
      ports: [3306],
      actions: [
        AppQuickAction(
          id: 'ping',
          label: 'Ping database',
          labelEn: 'Ping database',
          command: 'mysqladmin ping 2>&1 || mariadb-admin ping 2>&1',
          needsRoot: true,
          iconKey: 'pulse',
        ),
        AppQuickAction(
          id: 'status',
          label: 'Status server',
          labelEn: 'Server status',
          command: 'mysqladmin status 2>&1 || mariadb-admin status 2>&1',
          needsRoot: true,
          iconKey: 'chart',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Masuk MySQL sebagai root',
          labelEn: 'Open MySQL as root',
          command: 'sudo mysql',
        ),
        AppTerminalPreset(
          label: 'Daftar database',
          labelEn: 'List databases',
          command: 'sudo mysql -e "SHOW DATABASES;"',
        ),
      ],
    ),
    'postgres': AppControl(
      appId: 'postgres',
      configPath: '/etc/postgresql',
      ports: [5432],
      actions: [
        AppQuickAction(
          id: 'version',
          label: 'Cek versi & cluster',
          labelEn: 'Check version & clusters',
          command: 'psql --version; pg_lsclusters 2>/dev/null || true',
          iconKey: 'info',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Masuk psql',
          labelEn: 'Open psql',
          command: 'sudo -u postgres psql',
        ),
        AppTerminalPreset(
          label: 'Daftar database',
          labelEn: 'List databases',
          command: 'sudo -u postgres psql -c "\\l"',
        ),
      ],
    ),
    'redis': AppControl(
      appId: 'redis',
      configPath: '/etc/redis/redis.conf',
      ports: [6379],
      infoCommand:
          'redis-cli ping 2>&1; echo; redis-cli info memory 2>&1 | '
          'head -n 20; echo; redis-cli info clients 2>&1; echo; '
          'redis-cli info keyspace 2>&1',
      actions: [
        AppQuickAction(
          id: 'ping',
          label: 'Ping Redis',
          labelEn: 'Ping Redis',
          command: 'redis-cli ping 2>&1',
          iconKey: 'pulse',
        ),
        AppQuickAction(
          id: 'slowlog',
          label: 'Slowlog (5)',
          labelEn: 'Slowlog (5)',
          command: 'redis-cli slowlog get 5 2>&1',
          iconKey: 'chart',
        ),
        AppQuickAction(
          id: 'stats',
          label: 'Statistik',
          labelEn: 'Stats',
          command: 'redis-cli info stats 2>&1',
          iconKey: 'chart',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Redis CLI',
          labelEn: 'Redis CLI',
          command: 'redis-cli',
        ),
        AppTerminalPreset(
          label: 'Monitor realtime',
          labelEn: 'Realtime monitor',
          command: 'redis-cli monitor',
        ),
      ],
    ),
    'phpmyadmin': AppControl(
      appId: 'phpmyadmin',
      configPath: '/etc/phpmyadmin',
      webPort: 80,
      webPath: '/phpmyadmin/',
      webLabel: 'Buka phpMyAdmin',
      webLabelEn: 'Open phpMyAdmin',
      ports: [80, 443],
    ),
    'node': AppControl(
      appId: 'node',
      presets: [
        AppTerminalPreset(
          label: 'Versi Node & npm',
          labelEn: 'Node & npm versions',
          command: 'node -v; npm -v',
        ),
        AppTerminalPreset(
          label: 'Paket global',
          labelEn: 'Global packages',
          command: 'npm ls -g --depth=0',
        ),
        AppTerminalPreset(
          label: 'Cek update global',
          labelEn: 'Check global updates',
          command: 'npm outdated -g --depth=0',
        ),
      ],
    ),
    'php': AppControl(
      appId: 'php',
      configPath: '/etc/php',
      infoCommand: 'php -v 2>&1; echo; php -m 2>&1 | head -n 40; echo; '
          'systemctl list-units --type=service --all "php*fpm*" '
          '--no-pager 2>&1 | head -n 15',
      actions: [
        AppQuickAction(
          id: 'modules',
          label: 'Modul PHP',
          labelEn: 'PHP modules',
          command: 'php -m 2>&1',
          iconKey: 'info',
        ),
        AppQuickAction(
          id: 'ini',
          label: 'Lokasi php.ini',
          labelEn: 'php.ini location',
          command: 'php --ini 2>&1',
          iconKey: 'info',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Versi & modul PHP',
          labelEn: 'PHP version & modules',
          command: 'php -v; php -m',
        ),
        AppTerminalPreset(
          label: 'Restart PHP-FPM',
          labelEn: 'Restart PHP-FPM',
          command: 'sudo systemctl restart php-fpm 2>/dev/null || '
              'sudo systemctl restart \$(systemctl list-units --type=service '
              '--all "php*fpm*" --no-legend | awk \'{print \$1}\' | head -n 1)',
        ),
      ],
    ),
    'composer': AppControl(
      appId: 'composer',
      presets: [
        AppTerminalPreset(
          label: 'Versi Composer',
          labelEn: 'Composer version',
          command: 'composer --version',
        ),
        AppTerminalPreset(
          label: 'Diagnosa Composer',
          labelEn: 'Composer diagnose',
          command: 'composer diagnose',
        ),
      ],
      actions: [
        AppQuickAction(
          id: 'diagnose',
          label: 'Diagnosa',
          labelEn: 'Diagnose',
          command: 'composer diagnose 2>&1',
          iconKey: 'check',
        ),
      ],
    ),
    'python': AppControl(
      appId: 'python',
      presets: [
        AppTerminalPreset(
          label: 'Versi Python & pip',
          labelEn: 'Python & pip versions',
          command: 'python3 --version; pip3 --version',
        ),
        AppTerminalPreset(
          label: 'Buat virtualenv',
          labelEn: 'Create virtualenv',
          command: 'python3 -m venv ~/venv && source ~/venv/bin/activate',
        ),
      ],
    ),
    'golang': AppControl(
      appId: 'golang',
      presets: [
        AppTerminalPreset(
          label: 'Versi Go',
          labelEn: 'Go version',
          command: 'go version',
        ),
        AppTerminalPreset(
          label: 'Environment Go',
          labelEn: 'Go environment',
          command: 'go env',
        ),
      ],
    ),
    'java': AppControl(
      appId: 'java',
      presets: [
        AppTerminalPreset(
          label: 'Versi Java',
          labelEn: 'Java version',
          command: 'java -version; javac -version',
        ),
        AppTerminalPreset(
          label: 'Daftar JDK',
          labelEn: 'List JDKs',
          command: 'update-alternatives --list java 2>/dev/null || '
              'ls /usr/lib/jvm 2>/dev/null',
        ),
      ],
    ),
    'buildessential': AppControl(
      appId: 'buildessential',
      presets: [
        AppTerminalPreset(
          label: 'Versi compiler',
          labelEn: 'Compiler versions',
          command: 'gcc --version | head -n 1; g++ --version | head -n 1; '
              'make --version | head -n 1',
        ),
      ],
    ),
    'docker': AppControl(
      appId: 'docker',
      configPath: '/etc/docker',
      infoCommand: 'docker ps --format "table {{.Names}}\\t{{.Status}}\\t'
          '{{.Ports}}" 2>&1 | head -n 20; echo; docker system df 2>&1',
      actions: [
        AppQuickAction(
          id: 'ps',
          label: 'Container berjalan',
          labelEn: 'Running containers',
          command: 'docker ps 2>&1',
          iconKey: 'cloud',
        ),
        AppQuickAction(
          id: 'df',
          label: 'Pemakaian disk Docker',
          labelEn: 'Docker disk usage',
          command: 'docker system df 2>&1',
          iconKey: 'chart',
        ),
        AppQuickAction(
          id: 'prune',
          label: 'Bersihkan Docker',
          labelEn: 'Prune Docker',
          description: 'Hapus container, image, network, dan volume tak terpakai.',
          descriptionEn: 'Remove unused containers, images, networks and volumes.',
          command: 'docker system prune -af --volumes 2>&1',
          needsRoot: true,
          dangerous: true,
          timeout: const Duration(minutes: 5),
          iconKey: 'trash',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Docker ps',
          labelEn: 'Docker ps',
          command: 'sudo docker ps',
        ),
        AppTerminalPreset(
          label: 'Docker stats',
          labelEn: 'Docker stats',
          command: 'sudo docker stats',
        ),
      ],
    ),
    'dockercompose': AppControl(
      appId: 'dockercompose',
      presets: [
        AppTerminalPreset(
          label: 'Daftar stack',
          labelEn: 'List stacks',
          command: 'docker compose ls 2>/dev/null || docker-compose ls',
        ),
        AppTerminalPreset(
          label: 'Versi Compose',
          labelEn: 'Compose version',
          command: 'docker compose version 2>/dev/null || '
              'docker-compose --version',
        ),
      ],
    ),
    'git': AppControl(
      appId: 'git',
      presets: [
        AppTerminalPreset(
          label: 'Versi & konfigurasi Git',
          labelEn: 'Git version & config',
          command: 'git --version; git config --list --show-origin',
        ),
      ],
    ),
    'cockpit': AppControl(
      appId: 'cockpit',
      configPath: '/etc/cockpit',
      webPort: 9090,
      webHttps: true,
      webLabel: 'Buka Cockpit',
      webLabelEn: 'Open Cockpit',
      ports: [9090],
      infoCommand: 'systemctl status cockpit.socket --no-pager -n 10 2>&1',
    ),
    'certbot': AppControl(
      appId: 'certbot',
      configPath: '/etc/letsencrypt',
      actions: [
        AppQuickAction(
          id: 'certs',
          label: 'Daftar sertifikat',
          labelEn: 'List certificates',
          command: 'certbot certificates 2>&1',
          needsRoot: true,
          iconKey: 'shield',
        ),
        AppQuickAction(
          id: 'dryrun',
          label: 'Uji renew',
          labelEn: 'Renew dry run',
          command: 'certbot renew --dry-run --non-interactive 2>&1',
          needsRoot: true,
          timeout: const Duration(minutes: 4),
          iconKey: 'check',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Daftar sertifikat',
          labelEn: 'List certificates',
          command: 'sudo certbot certificates',
        ),
        AppTerminalPreset(
          label: 'Renew semua',
          labelEn: 'Renew all',
          command: 'sudo certbot renew',
        ),
      ],
    ),
    'ufw': AppControl(
      appId: 'ufw',
      configPath: '/etc/ufw',
      infoCommand: 'ufw status verbose 2>&1',
      actions: [
        AppQuickAction(
          id: 'status',
          label: 'Status UFW',
          labelEn: 'UFW status',
          command: 'ufw status verbose 2>&1',
          needsRoot: true,
          iconKey: 'shield',
        ),
        AppQuickAction(
          id: 'disable',
          label: 'Nonaktifkan UFW',
          labelEn: 'Disable UFW',
          command: 'ufw disable 2>&1',
          needsRoot: true,
          dangerous: true,
          iconKey: 'shield',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Status UFW',
          labelEn: 'UFW status',
          command: 'sudo ufw status verbose',
        ),
      ],
    ),
    'fail2ban': AppControl(
      appId: 'fail2ban',
      configPath: '/etc/fail2ban',
      infoCommand: 'fail2ban-client status 2>&1; echo; '
          'for j in \$(fail2ban-client status 2>/dev/null '
          '| grep "Jail list" | cut -d: -f2 | tr -d " " | tr "," " "); do '
          'echo "== \$j =="; fail2ban-client status "\$j" 2>&1; done',
      actions: [
        AppQuickAction(
          id: 'status',
          label: 'Status jail',
          labelEn: 'Jail status',
          command: 'fail2ban-client status 2>&1',
          needsRoot: true,
          iconKey: 'shield',
        ),
        AppQuickAction(
          id: 'reload',
          label: 'Reload aturan',
          labelEn: 'Reload rules',
          command: 'fail2ban-client reload 2>&1',
          needsRoot: true,
          iconKey: 'refresh',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Status Fail2ban',
          labelEn: 'Fail2ban status',
          command: 'sudo fail2ban-client status',
        ),
      ],
    ),
    'clamav': AppControl(
      appId: 'clamav',
      configPath: '/etc/clamav',
      infoCommand: 'clamscan --version 2>&1; echo; '
          'ls -lh /var/lib/clamav/*.cvd /var/lib/clamav/*.cld 2>/dev/null '
          '| head -n 10',
      actions: [
        AppQuickAction(
          id: 'freshclam',
          label: 'Update signature',
          labelEn: 'Update signatures',
          command: 'freshclam 2>&1',
          needsRoot: true,
          timeout: const Duration(minutes: 5),
          iconKey: 'refresh',
        ),
        AppQuickAction(
          id: 'scanhome',
          label: 'Scan /home',
          labelEn: 'Scan /home',
          command: 'clamscan -ri /home 2>&1 | tail -n 40',
          needsRoot: true,
          dangerous: true,
          timeout: const Duration(minutes: 30),
          iconKey: 'shield',
        ),
      ],
    ),
    'lynis': AppControl(
      appId: 'lynis',
      presets: [
        AppTerminalPreset(
          label: 'Audit sistem',
          labelEn: 'System audit',
          command: 'sudo lynis audit system',
        ),
      ],
    ),
    'htop': AppControl(
      appId: 'htop',
      presets: [
        AppTerminalPreset(
          label: 'Jalankan htop',
          labelEn: 'Run htop',
          command: 'htop',
        ),
      ],
    ),
    'ncdu': AppControl(
      appId: 'ncdu',
      presets: [
        AppTerminalPreset(
          label: 'Analisis disk /',
          labelEn: 'Disk usage /',
          command: 'sudo ncdu /',
        ),
      ],
    ),
    'btop': AppControl(
      appId: 'btop',
      presets: [
        AppTerminalPreset(
          label: 'Jalankan btop',
          labelEn: 'Run btop',
          command: 'btop',
        ),
      ],
    ),
    'smartmontools': AppControl(
      appId: 'smartmontools',
      infoCommand: 'lsblk -d -o NAME,MODEL,SIZE,ROTA,TYPE 2>&1; echo; '
          'for d in /dev/sd? /dev/nvme?n1; do '
          '[ -e "\$d" ] || continue; echo "== \$d =="; '
          'smartctl -H "\$d" 2>&1 | head -n 8; done',
      actions: [
        AppQuickAction(
          id: 'health',
          label: 'Kesehatan disk',
          labelEn: 'Disk health',
          command: 'for d in /dev/sd? /dev/nvme?n1; do [ -e "\$d" ] || '
              'continue; echo "== \$d =="; smartctl -H "\$d" 2>&1; done',
          needsRoot: true,
          iconKey: 'chart',
        ),
      ],
    ),
    'rclone': AppControl(
      appId: 'rclone',
      configPath: '~/.config/rclone/rclone.conf',
      infoCommand: 'rclone version 2>&1 | head -n 3; echo; '
          'rclone listremotes 2>&1',
      actions: [
        AppQuickAction(
          id: 'remotes',
          label: 'Daftar remote',
          labelEn: 'List remotes',
          command: 'rclone listremotes 2>&1',
          iconKey: 'cloud',
        ),
      ],
    ),
    'restic': AppControl(
      appId: 'restic',
      presets: [
        AppTerminalPreset(
          label: 'Versi restic',
          labelEn: 'restic version',
          command: 'restic version',
        ),
      ],
    ),
    'wireguard': AppControl(
      appId: 'wireguard',
      configPath: '/etc/wireguard',
      infoCommand: 'wg show 2>&1; echo; '
          'systemctl list-units "wg-quick@*" --all --no-pager 2>&1 | head -n 10',
      actions: [
        AppQuickAction(
          id: 'show',
          label: 'Status WireGuard',
          labelEn: 'WireGuard status',
          command: 'wg show 2>&1',
          needsRoot: true,
          iconKey: 'network',
        ),
        AppQuickAction(
          id: 'configs',
          label: 'Daftar konfigurasi',
          labelEn: 'List configs',
          command: 'ls -l /etc/wireguard/ 2>&1',
          needsRoot: true,
          iconKey: 'folder',
        ),
      ],
      presets: [
        AppTerminalPreset(
          label: 'Status WireGuard',
          labelEn: 'WireGuard status',
          command: 'sudo wg show',
        ),
      ],
    ),
    'wpcli': AppControl(
      appId: 'wpcli',
      presets: [
        AppTerminalPreset(
          label: 'Info WP-CLI',
          labelEn: 'WP-CLI info',
          command: 'wp --allow-root --info',
        ),
      ],
      actions: [
        AppQuickAction(
          id: 'info',
          label: 'Info WP-CLI',
          labelEn: 'WP-CLI info',
          command: 'wp --allow-root --info 2>&1',
          iconKey: 'info',
        ),
      ],
    ),
    'ffmpeg': AppControl(
      appId: 'ffmpeg',
      presets: [
        AppTerminalPreset(
          label: 'Versi FFmpeg',
          labelEn: 'FFmpeg version',
          command: 'ffmpeg -version | head -n 3',
        ),
        AppTerminalPreset(
          label: 'Daftar codec',
          labelEn: 'List codecs',
          command: 'ffmpeg -codecs | head -n 40',
        ),
      ],
    ),
    'jq': AppControl(
      appId: 'jq',
      presets: [
        AppTerminalPreset(
          label: 'Contoh jq',
          labelEn: 'jq example',
          command: 'echo \'{"server":"saku","ok":true}\' | jq .',
        ),
      ],
    ),
    'tmux': AppControl(
      appId: 'tmux',
      presets: [
        AppTerminalPreset(
          label: 'Daftar sesi tmux',
          labelEn: 'List tmux sessions',
          command: 'tmux ls',
        ),
        AppTerminalPreset(
          label: 'Sesi baru',
          labelEn: 'New session',
          command: 'tmux new -s saku',
        ),
      ],
    ),
  };
}
