import 'ssh_service.dart';

enum StoreCategory {
  web,
  database,
  runtime,
  devops,
  security,
  monitoring,
  backup,
  network,
  utilities,
}

extension StoreCategoryLabel on StoreCategory {
  String get labelKey => 'store.cat.$name';
}

/// Aplikasi yang bisa dipasang cepat ke VPS lewat package manager.
class StoreApp {
  final String id;
  final String name;
  final String description;
  final String descriptionEn;
  final StoreCategory category;
  final String iconKey;
  final String checkCommand;
  final String? aptPackage;
  final String? dnfPackage;
  final String? customInstall;
  final String? customUpdate;
  final String? customUninstall;
  final String? versionCommand;
  final List<String> serviceUnits;
  final String? postInstall;
  final List<String> conflicts;
  final String? docsUrl;
  final String? note;
  final String? noteEn;

  const StoreApp({
    required this.id,
    required this.name,
    required this.description,
    required this.descriptionEn,
    required this.category,
    required this.iconKey,
    required this.checkCommand,
    this.aptPackage,
    this.dnfPackage,
    this.customInstall,
    this.customUpdate,
    this.customUninstall,
    this.versionCommand,
    this.serviceUnits = const [],
    this.postInstall,
    this.conflicts = const [],
    this.docsUrl,
    this.note,
    this.noteEn,
  });

  bool isAvailable(String manager) {
    if (customInstall != null) return true;
    if (manager == 'apt') return (aptPackage ?? '').trim().isNotEmpty;
    if (manager == 'dnf') return (dnfPackage ?? '').trim().isNotEmpty;
    return false;
  }

  String packageFor(String manager) {
    if (customInstall != null) return 'custom';
    final raw = manager == 'dnf' ? dnfPackage : aptPackage;
    return (raw == null || raw.trim().isEmpty) ? '-' : raw;
  }

  String packageLabel(String manager) {
    if (customInstall != null) return 'installer';
    return packageFor(manager);
  }

  bool get isCustom => customInstall != null;
}

class StoreSnapshot {
  final Map<String, bool> installed;
  final Map<String, String> versions;
  final Map<String, bool> services;

  const StoreSnapshot({
    required this.installed,
    required this.versions,
    required this.services,
  });
}

class AppStoreService {
  final SshService ssh;
  AppStoreService(this.ssh);

  static const catalog = <StoreApp>[
    // ── Web server ─────────────────────────────────────────────────────────
    StoreApp(
      id: 'nginx',
      name: 'Nginx',
      description: 'Web server & reverse proxy ringan.',
      descriptionEn: 'Lightweight web server and reverse proxy.',
      category: StoreCategory.web,
      iconKey: 'globe',
      checkCommand: 'command -v nginx',
      aptPackage: 'nginx',
      dnfPackage: 'nginx',
      versionCommand: 'nginx -v 2>&1',
      serviceUnits: ['nginx'],
      conflicts: ['apache'],
      docsUrl: 'https://nginx.org/en/docs/',
    ),
    StoreApp(
      id: 'apache',
      name: 'Apache HTTP Server',
      description: 'Web server klasik dengan modul lengkap.',
      descriptionEn: 'Classic web server with a full module ecosystem.',
      category: StoreCategory.web,
      iconKey: 'globe',
      checkCommand: 'command -v apache2 || command -v httpd',
      aptPackage: 'apache2',
      dnfPackage: 'httpd',
      versionCommand: 'apache2 -v 2>/dev/null || httpd -v 2>/dev/null',
      serviceUnits: ['apache2', 'httpd'],
      conflicts: ['nginx'],
      docsUrl: 'https://httpd.apache.org/docs/',
    ),

    // ── Database ───────────────────────────────────────────────────────────
    StoreApp(
      id: 'mariadb',
      name: 'MariaDB',
      description: 'Database MySQL-compatible untuk aplikasi web.',
      descriptionEn: 'MySQL-compatible database for web applications.',
      category: StoreCategory.database,
      iconKey: 'database',
      checkCommand: 'command -v mariadbd || command -v mysqld',
      aptPackage: 'mariadb-server',
      dnfPackage: 'mariadb-server',
      versionCommand:
          'mariadb --version 2>/dev/null || mysql --version 2>/dev/null',
      serviceUnits: ['mariadb', 'mysqld'],
      note:
          'Setelah terpasang, jalankan mariadb-secure-installation lewat Terminal untuk mengunci akses root.',
      noteEn:
          'After install, run mariadb-secure-installation in the Terminal to lock down root access.',
      docsUrl: 'https://mariadb.org/documentation/',
    ),
    StoreApp(
      id: 'postgres',
      name: 'PostgreSQL',
      description: 'Database relasional lanjutan (ACID).',
      descriptionEn: 'Advanced relational database with ACID guarantees.',
      category: StoreCategory.database,
      iconKey: 'database',
      checkCommand: 'command -v psql',
      aptPackage: 'postgresql',
      dnfPackage: 'postgresql-server',
      versionCommand: 'psql --version',
      serviceUnits: ['postgresql'],
      postInstall:
          'command -v postgresql-setup >/dev/null 2>&1 && postgresql-setup --initdb || true',
      note:
          'Di RHEL/Rocky/Alma, database cluster dibuat otomatis lewat postgresql-setup --initdb.',
      noteEn:
          'On RHEL/Rocky/Alma the database cluster is initialised via postgresql-setup --initdb.',
      docsUrl: 'https://www.postgresql.org/docs/',
    ),
    StoreApp(
      id: 'redis',
      name: 'Redis',
      description: 'Cache & message broker in-memory.',
      descriptionEn: 'In-memory cache and message broker.',
      category: StoreCategory.database,
      iconKey: 'code',
      checkCommand: 'command -v redis-server',
      aptPackage: 'redis-server',
      dnfPackage: 'redis',
      versionCommand: 'redis-server --version',
      serviceUnits: ['redis-server', 'redis'],
      note:
          'Biarkan bind 127.0.0.1 dan protected-mode aktif kecuali kamu paham risikonya.',
      noteEn:
          'Keep bind 127.0.0.1 and protected-mode enabled unless you understand the risk.',
      docsUrl: 'https://redis.io/docs/',
    ),
    StoreApp(
      id: 'phpmyadmin',
      name: 'phpMyAdmin',
      description: 'Kelola MySQL/MariaDB lewat browser.',
      descriptionEn: 'Manage MySQL/MariaDB from the browser.',
      category: StoreCategory.database,
      iconKey: 'database',
      checkCommand: 'test -d /usr/share/phpmyadmin || command -v phpmyadmin',
      aptPackage: 'phpmyadmin',
      dnfPackage: 'phpMyAdmin',
      versionCommand:
          'dpkg-query -W -f=\'\${Version}\' phpmyadmin 2>/dev/null || rpm -q --qf "%{VERSION}" phpMyAdmin 2>/dev/null',
      note:
          'Butuh web server + PHP. Di RHEL/Rocky/Alma, aktifkan EPEL lebih dulu.',
      noteEn:
          'Requires a web server and PHP. On RHEL/Rocky/Alma enable EPEL first.',
      docsUrl: 'https://www.phpmyadmin.net/docs/',
    ),

    // ── Runtime ────────────────────────────────────────────────────────────
    StoreApp(
      id: 'node',
      name: 'Node.js',
      description: 'Runtime JavaScript (versi repo distro) + npm.',
      descriptionEn: 'JavaScript runtime (distro repo version) + npm.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v node',
      aptPackage: 'nodejs npm',
      dnfPackage: 'nodejs npm',
      versionCommand: 'node -v',
      note:
          'Versi repo distro bisa lebih lama. Untuk LTS terbaru, pasang lewat NodeSource secara manual.',
      noteEn:
          'Distro repos may ship an older release. For the latest LTS install NodeSource manually.',
      docsUrl: 'https://nodejs.org/en/docs',
    ),
    StoreApp(
      id: 'php',
      name: 'PHP',
      description: 'PHP CLI + FPM untuk WordPress/Laravel.',
      descriptionEn: 'PHP CLI + FPM for WordPress/Laravel.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v php',
      aptPackage: 'php php-fpm',
      dnfPackage: 'php php-fpm',
      versionCommand: 'php -v | head -n 1',
      serviceUnits: [
        'php-fpm',
        'php8.1-fpm',
        'php8.2-fpm',
        'php8.3-fpm',
        'php8.4-fpm',
      ],
      docsUrl: 'https://www.php.net/docs.php',
    ),
    StoreApp(
      id: 'composer',
      name: 'Composer',
      description: 'Dependency manager untuk PHP.',
      descriptionEn: 'Dependency manager for PHP.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v composer',
      customInstall:
          '(curl -fsSL https://getcomposer.org/installer -o /tmp/composer-setup.php '
          '|| wget -qO /tmp/composer-setup.php https://getcomposer.org/installer) '
          '&& php /tmp/composer-setup.php --install-dir=/usr/local/bin --filename=composer '
          '&& rm -f /tmp/composer-setup.php && composer --version',
      customUpdate: 'composer self-update --no-interaction',
      customUninstall: 'rm -f /usr/local/bin/composer',
      versionCommand: 'composer --version',
      note:
          'Butuh PHP CLI. Installer resmi diambil langsung dari getcomposer.org.',
      noteEn:
          'Requires PHP CLI. The official installer is fetched from getcomposer.org.',
      docsUrl: 'https://getcomposer.org/doc/',
    ),
    StoreApp(
      id: 'python',
      name: 'Python 3',
      description: 'Python, pip, dan virtual environment.',
      descriptionEn: 'Python, pip, and virtual environments.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v python3',
      aptPackage: 'python3 python3-pip python3-venv',
      dnfPackage: 'python3 python3-pip',
      versionCommand: 'python3 --version',
      docsUrl: 'https://docs.python.org/3/',
    ),
    StoreApp(
      id: 'golang',
      name: 'Go',
      description: 'Compiler Go untuk build binary server.',
      descriptionEn: 'Go toolchain for building server binaries.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v go',
      aptPackage: 'golang-go',
      dnfPackage: 'golang',
      versionCommand: 'go version',
      docsUrl: 'https://go.dev/doc/',
    ),
    StoreApp(
      id: 'java',
      name: 'OpenJDK 17',
      description: 'Java Development Kit 17.',
      descriptionEn: 'Java Development Kit 17.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v java',
      aptPackage: 'openjdk-17-jdk',
      dnfPackage: 'java-17-openjdk-devel',
      versionCommand: 'java -version 2>&1 | head -n 1',
      docsUrl: 'https://openjdk.org/doc/',
    ),
    StoreApp(
      id: 'buildessential',
      name: 'Build Essential',
      description: 'GCC, G++, make untuk modul native.',
      descriptionEn: 'GCC, G++, and make for native modules.',
      category: StoreCategory.runtime,
      iconKey: 'code',
      checkCommand: 'command -v gcc && command -v make',
      aptPackage: 'build-essential',
      dnfPackage: 'gcc gcc-c++ make',
      versionCommand: 'gcc --version | head -n 1',
      docsUrl: 'https://gcc.gnu.org/onlinedocs/',
    ),

    // ── DevOps ─────────────────────────────────────────────────────────────
    StoreApp(
      id: 'docker',
      name: 'Docker',
      description: 'Container engine (paket distro).',
      descriptionEn: 'Container engine (distro package).',
      category: StoreCategory.devops,
      iconKey: 'cloud',
      checkCommand: 'command -v docker',
      aptPackage: 'docker.io',
      dnfPackage: 'docker',
      versionCommand: 'docker --version',
      serviceUnits: ['docker'],
      note:
          'Tambahkan user ke grup docker dengan usermod -aG docker <user>, lalu login ulang.',
      noteEn:
          'Add your user to the docker group with usermod -aG docker <user>, then log in again.',
      docsUrl: 'https://docs.docker.com/',
    ),
    StoreApp(
      id: 'dockercompose',
      name: 'Docker Compose',
      description: 'Jalankan stack multi-container dari compose.yaml.',
      descriptionEn: 'Run multi-container stacks from compose.yaml.',
      category: StoreCategory.devops,
      iconKey: 'cloud',
      checkCommand:
          'docker compose version >/dev/null 2>&1 || command -v docker-compose',
      aptPackage: 'docker-compose-plugin',
      dnfPackage: 'docker-compose',
      versionCommand:
          'docker compose version 2>/dev/null || docker-compose --version 2>/dev/null',
      note: 'Butuh Docker yang sudah terpasang dan berjalan.',
      noteEn: 'Requires Docker to be installed and running.',
      docsUrl: 'https://docs.docker.com/compose/',
    ),
    StoreApp(
      id: 'git',
      name: 'Git',
      description: 'Version control & deploy dari repository.',
      descriptionEn: 'Version control and repository-based deploys.',
      category: StoreCategory.devops,
      iconKey: 'code',
      checkCommand: 'command -v git',
      aptPackage: 'git',
      dnfPackage: 'git',
      versionCommand: 'git --version',
      docsUrl: 'https://git-scm.com/doc',
    ),
    StoreApp(
      id: 'cockpit',
      name: 'Cockpit',
      description: 'Panel web ringan untuk memantau server.',
      descriptionEn: 'Lightweight web panel for server monitoring.',
      category: StoreCategory.devops,
      iconKey: 'terminal',
      checkCommand: 'command -v cockpit-bridge',
      aptPackage: 'cockpit',
      dnfPackage: 'cockpit',
      versionCommand: 'cockpit-bridge --version',
      serviceUnits: ['cockpit.socket'],
      note: 'Panel tersedia di https://<ip-server>:9090 setelah socket aktif.',
      noteEn:
          'The panel is available at https://<server-ip>:9090 once the socket is active.',
      docsUrl: 'https://cockpit-project.org/documentation.html',
    ),

    // ── Security ───────────────────────────────────────────────────────────
    StoreApp(
      id: 'certbot',
      name: 'Certbot',
      description: "Sertifikat SSL gratis dari Let's Encrypt.",
      descriptionEn: "Free SSL certificates from Let's Encrypt.",
      category: StoreCategory.security,
      iconKey: 'shield',
      checkCommand: 'command -v certbot',
      aptPackage: 'certbot python3-certbot-nginx',
      dnfPackage: 'certbot python3-certbot-nginx',
      versionCommand: 'certbot --version',
      note: 'Di RHEL/Rocky/Alma, Certbot tersedia lewat EPEL.',
      noteEn: 'On RHEL/Rocky/Alma, Certbot is available through EPEL.',
      docsUrl: 'https://certbot.eff.org/instructions',
    ),
    StoreApp(
      id: 'ufw',
      name: 'UFW',
      description: 'Firewall sederhana untuk Ubuntu/Debian.',
      descriptionEn: 'Simple firewall for Ubuntu/Debian.',
      category: StoreCategory.security,
      iconKey: 'shield',
      checkCommand: 'command -v ufw',
      aptPackage: 'ufw',
      versionCommand: 'ufw --version 2>&1 | head -n 1',
      note:
          'UFW tidak tersedia di repo RHEL/Rocky/Alma. Gunakan firewalld di sana.',
      noteEn: 'UFW is not in the RHEL/Rocky/Alma repos. Use firewalld there.',
      docsUrl: 'https://help.ubuntu.com/community/UFW',
    ),
    StoreApp(
      id: 'fail2ban',
      name: 'Fail2ban',
      description: 'Blokir IP yang gagal login berulang.',
      descriptionEn: 'Block IPs that repeatedly fail to log in.',
      category: StoreCategory.security,
      iconKey: 'shield',
      checkCommand: 'command -v fail2ban-client',
      aptPackage: 'fail2ban',
      dnfPackage: 'fail2ban',
      versionCommand: 'fail2ban-client --version',
      serviceUnits: ['fail2ban'],
      note:
          'Tambahkan IP SSH kamu ke ignoreip di jail.local sebelum mengaktifkan jail.',
      noteEn:
          'Add your SSH IP to ignoreip in jail.local before enabling a jail.',
      docsUrl: 'https://github.com/fail2ban/fail2ban/wiki',
    ),
    StoreApp(
      id: 'clamav',
      name: 'ClamAV',
      description: 'Antivirus open source untuk scan file server.',
      descriptionEn: 'Open-source antivirus for server file scans.',
      category: StoreCategory.security,
      iconKey: 'shield',
      checkCommand: 'command -v clamscan',
      aptPackage: 'clamav clamav-daemon',
      dnfPackage: 'clamav clamav-update',
      versionCommand: 'clamscan --version',
      serviceUnits: ['clamav-daemon', 'clamd@scan'],
      note: 'Jalankan freshclam untuk mengunduh signature pertama.',
      noteEn: 'Run freshclam to download the first signature database.',
      docsUrl: 'https://docs.clamav.net/',
    ),
    StoreApp(
      id: 'lynis',
      name: 'Lynis',
      description: 'Audit keamanan & hardening server.',
      descriptionEn: 'Security auditing and server hardening.',
      category: StoreCategory.security,
      iconKey: 'shield',
      checkCommand: 'command -v lynis',
      aptPackage: 'lynis',
      dnfPackage: 'lynis',
      versionCommand: 'lynis --version | head -n 1',
      note: 'Di RHEL/Rocky/Alma, Lynis tersedia lewat EPEL.',
      noteEn: 'On RHEL/Rocky/Alma, Lynis is available through EPEL.',
      docsUrl: 'https://cisofy.com/documentation/lynis/',
    ),

    // ── Monitoring ─────────────────────────────────────────────────────────
    StoreApp(
      id: 'htop',
      name: 'htop',
      description: 'Monitor proses interaktif di terminal.',
      descriptionEn: 'Interactive process monitor for the terminal.',
      category: StoreCategory.monitoring,
      iconKey: 'chart',
      checkCommand: 'command -v htop',
      aptPackage: 'htop',
      dnfPackage: 'htop',
      versionCommand: 'htop --version | head -n 1',
      docsUrl: 'https://htop.dev/',
    ),
    StoreApp(
      id: 'ncdu',
      name: 'ncdu',
      description: 'Analisis pemakaian disk interaktif.',
      descriptionEn: 'Interactive disk usage analyser.',
      category: StoreCategory.monitoring,
      iconKey: 'chart',
      checkCommand: 'command -v ncdu',
      aptPackage: 'ncdu',
      dnfPackage: 'ncdu',
      versionCommand: 'ncdu -v',
      docsUrl: 'https://dev.yorhel.nl/ncdu',
    ),
    StoreApp(
      id: 'btop',
      name: 'btop',
      description: 'Monitor resource modern dengan grafik.',
      descriptionEn: 'Modern resource monitor with graphs.',
      category: StoreCategory.monitoring,
      iconKey: 'chart',
      checkCommand: 'command -v btop',
      aptPackage: 'btop',
      dnfPackage: 'btop',
      versionCommand: 'btop --version | head -n 1',
      docsUrl: 'https://github.com/aristocratos/btop',
    ),
    StoreApp(
      id: 'smartmontools',
      name: 'smartmontools',
      description: 'Cek kesehatan disk lewat SMART.',
      descriptionEn: 'Check disk health through SMART.',
      category: StoreCategory.monitoring,
      iconKey: 'chart',
      checkCommand: 'command -v smartctl',
      aptPackage: 'smartmontools',
      dnfPackage: 'smartmontools',
      versionCommand: 'smartctl --version | head -n 1',
      note:
          'Banyak VPS tidak mengekspos SMART. Hasil bisa kosong di virtual disk.',
      noteEn:
          'Many VPS hosts do not expose SMART. Virtual disks may return no data.',
      docsUrl: 'https://www.smartmontools.org/',
    ),

    // ── Backup ─────────────────────────────────────────────────────────────
    StoreApp(
      id: 'rclone',
      name: 'rclone',
      description: 'Sinkron & upload backup ke S3, B2, Drive.',
      descriptionEn: 'Sync and upload backups to S3, B2, Drive.',
      category: StoreCategory.backup,
      iconKey: 'cloud',
      checkCommand: 'command -v rclone',
      aptPackage: 'rclone',
      dnfPackage: 'rclone',
      versionCommand: 'rclone version | head -n 1',
      docsUrl: 'https://rclone.org/docs/',
    ),
    StoreApp(
      id: 'restic',
      name: 'restic',
      description: 'Backup terenkripsi dan deduplikasi.',
      descriptionEn: 'Encrypted, deduplicated backups.',
      category: StoreCategory.backup,
      iconKey: 'cloud',
      checkCommand: 'command -v restic',
      aptPackage: 'restic',
      dnfPackage: 'restic',
      versionCommand: 'restic version',
      docsUrl: 'https://restic.readthedocs.io/',
    ),

    // ── Network ────────────────────────────────────────────────────────────
    StoreApp(
      id: 'wireguard',
      name: 'WireGuard',
      description: 'VPN ringan berbasis kernel.',
      descriptionEn: 'Lightweight kernel-based VPN.',
      category: StoreCategory.network,
      iconKey: 'cloud',
      checkCommand: 'command -v wg',
      aptPackage: 'wireguard',
      dnfPackage: 'wireguard-tools',
      versionCommand: 'wg --version',
      note:
          'Setelah terpasang, buat konfigurasi di /etc/wireguard sebelum mengaktifkan interface.',
      noteEn:
          'After install, create a config in /etc/wireguard before bringing up an interface.',
      docsUrl: 'https://www.wireguard.com/quickstart/',
    ),

    // ── Utilities ──────────────────────────────────────────────────────────
    StoreApp(
      id: 'wpcli',
      name: 'WP-CLI',
      description: 'Kelola WordPress dari terminal (wp).',
      descriptionEn: 'Manage WordPress from the terminal (wp).',
      category: StoreCategory.utilities,
      iconKey: 'sparkles',
      checkCommand: 'command -v wp',
      customInstall:
          '(curl -fsSL https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar -o /tmp/wp-cli.phar '
          '|| wget -qO /tmp/wp-cli.phar https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar) '
          '&& install -m 0755 /tmp/wp-cli.phar /usr/local/bin/wp && /usr/local/bin/wp --allow-root --version',
      customUpdate: 'wp cli update --yes --allow-root',
      customUninstall: 'rm -f /usr/local/bin/wp',
      versionCommand: 'wp --allow-root --version',
      docsUrl: 'https://developer.wordpress.org/cli/commands/',
    ),
    StoreApp(
      id: 'ffmpeg',
      name: 'FFmpeg',
      description: 'Konversi audio/video di server.',
      descriptionEn: 'Audio/video conversion on the server.',
      category: StoreCategory.utilities,
      iconKey: 'code',
      checkCommand: 'command -v ffmpeg',
      aptPackage: 'ffmpeg',
      dnfPackage: 'ffmpeg',
      versionCommand: 'ffmpeg -version | head -n 1',
      docsUrl: 'https://ffmpeg.org/documentation.html',
    ),
    StoreApp(
      id: 'jq',
      name: 'jq',
      description: 'Olah JSON langsung dari terminal.',
      descriptionEn: 'Process JSON right from the terminal.',
      category: StoreCategory.utilities,
      iconKey: 'code',
      checkCommand: 'command -v jq',
      aptPackage: 'jq',
      dnfPackage: 'jq',
      versionCommand: 'jq --version',
      docsUrl: 'https://jqlang.github.io/jq/manual/',
    ),
    StoreApp(
      id: 'tmux',
      name: 'tmux',
      description: 'Sesi terminal persisten untuk proses panjang.',
      descriptionEn: 'Persistent terminal sessions for long-running work.',
      category: StoreCategory.utilities,
      iconKey: 'terminal',
      checkCommand: 'command -v tmux',
      aptPackage: 'tmux',
      dnfPackage: 'tmux',
      versionCommand: 'tmux -V',
      docsUrl: 'https://github.com/tmux/tmux/wiki',
    ),
  ];

  static StoreApp? byId(String id) {
    for (final app in catalog) {
      if (app.id == id) return app;
    }
    return null;
  }

  /// Status terpasang, versi, dan status service dalam satu perintah SSH.
  Future<StoreSnapshot> inspect() async {
    final script = StringBuffer();
    for (final app in catalog) {
      script.writeln("printf '@@APP %s\\n' '${app.id}'");
      script.writeln('if (${app.checkCommand}) >/dev/null 2>&1; then');
      script.writeln("  echo 'i:1'");
      if (app.versionCommand != null) {
        script.writeln(
          "  printf 'v:'; (${app.versionCommand}) 2>&1 | head -n 1; echo",
        );
      }
      if (app.serviceUnits.isNotEmpty) {
        final units = app.serviceUnits
            .map((unit) => SshService.quote(unit))
            .join(' ');
        script.writeln(
          '  _saku_a=0; for _saku_u in $units; do '
          '[ "\$(systemctl is-active "\$_saku_u" 2>/dev/null)" = active ] '
          '&& _saku_a=1; done; echo "s:\$_saku_a"',
        );
      }
      script.writeln('else');
      script.writeln("  echo 'i:0'");
      script.writeln('fi');
    }
    script.writeln('true');
    final output = await ssh.runLong(
      script.toString(),
      timeout: const Duration(seconds: 90),
    );
    return parseSnapshot(output);
  }

  static StoreSnapshot parseSnapshot(String output) {
    final installed = <String, bool>{};
    final versions = <String, String>{};
    final services = <String, bool>{};
    String? current;
    for (final raw in output.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('@@APP ')) {
        current = line.substring(6).trim();
        continue;
      }
      if (current == null || line.isEmpty) continue;
      if (line.startsWith('i:')) {
        installed[current] = line.substring(2).trim() == '1';
      } else if (line.startsWith('v:')) {
        final version = cleanVersion(line.substring(2));
        if (version.isNotEmpty) versions[current] = version;
      } else if (line.startsWith('s:')) {
        services[current] = line.substring(2).trim() == '1';
      }
    }
    return StoreSnapshot(
      installed: installed,
      versions: versions,
      services: services,
    );
  }

  static String cleanVersion(String raw) {
    var text = raw.replaceAll('\r', '').trim();
    if (text.length > 70) text = '${text.substring(0, 67)}…';
    return text;
  }

  Future<String> packageManager() async {
    final out = await ssh.run(
      'command -v apt-get >/dev/null 2>&1 && echo apt || '
      '(command -v dnf >/dev/null 2>&1 && echo dnf || '
      '(command -v yum >/dev/null 2>&1 && echo dnf || echo none))',
    );
    final value = out.trim();
    return value.isEmpty ? 'none' : value;
  }

  /// ID aplikasi yang punya versi lebih baru di repo distro.
  Future<Set<String>> updatable({bool refresh = false}) async {
    final manager = await packageManager();
    if (manager == 'none') return {};
    if (refresh) await refreshRepos();
    final String out;
    if (manager == 'apt') {
      out = await ssh.runLong(
        "apt list --upgradable 2>/dev/null | cut -d/ -f1 || true",
        timeout: const Duration(seconds: 90),
      );
    } else {
      out = await ssh.runLong(
        "dnf -q check-update 2>/dev/null | awk '/^[A-Za-z0-9]/ {print \$1}' || true",
        timeout: const Duration(seconds: 90),
      );
    }
    final names = out
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.contains(' '))
        .toSet();
    final ids = <String>{};
    for (final app in catalog) {
      if (app.isCustom) continue;
      final packages = _packages(app, manager);
      if (packages.any(names.contains)) ids.add(app.id);
    }
    return ids;
  }

  Future<String> refreshRepos({void Function(String log)? onLog}) async {
    final manager = await packageManager();
    if (manager == 'none') {
      throw StateError('Package manager (apt/dnf/yum) tidak ditemukan.');
    }
    final command = manager == 'apt' ? 'apt-get update' : 'dnf makecache';
    final result = await _runLogged(
      command,
      onLog: onLog,
      timeout: const Duration(minutes: 5),
    );
    if (result.exitCode != 0) throw StateError(_tail(result.output));
    return _tail(result.output);
  }

  /// Konflik yang sudah terpasang dan biasanya tidak berjalan bersamaan.
  List<StoreApp> conflictsFor(StoreApp app, Map<String, bool> statuses) {
    return app.conflicts
        .map(byId)
        .whereType<StoreApp>()
        .where((other) => statuses[other.id] == true)
        .toList();
  }

  Future<String> install(
    StoreApp app, {
    void Function(String log)? onLog,
  }) async {
    final manager = await packageManager();
    if (manager == 'none' && !app.isCustom) {
      throw StateError('Package manager (apt/dnf/yum) tidak ditemukan.');
    }
    if (!app.isAvailable(manager)) {
      throw StateError(
        '${app.name} belum tersedia untuk package manager $manager.',
      );
    }
    final base = _installCommand(app, manager);
    final script = manager == 'apt' && !app.isCustom
        ? '($base) || { apt-get update -qq && ($base); }'
        : '($base)';
    final result = await _runLogged(
      script,
      onLog: onLog,
      timeout: const Duration(minutes: 15),
    );
    if (result.exitCode != 0) {
      throw StateError(_tail(result.output));
    }
    await _verifyInstalled(app, result.output);
    final post = await _postInstall(app);
    return _tail('${result.output}\n$post');
  }

  /// Perbarui paket ke versi terbaru repo distro atau tool custom.
  Future<String> update(
    StoreApp app, {
    void Function(String log)? onLog,
  }) async {
    final manager = await packageManager();
    if (manager == 'none' && app.customUpdate == null) {
      throw StateError('Package manager (apt/dnf/yum) tidak ditemukan.');
    }
    final String script;
    if (app.customUpdate != null) {
      script = app.customUpdate!;
    } else {
      final packages = _packages(app, manager);
      if (packages.isEmpty) {
        throw StateError('Paket untuk ${app.name} belum tersedia di katalog.');
      }
      script = manager == 'apt'
          ? '(DEBIAN_FRONTEND=noninteractive apt-get install --only-upgrade -y '
                '${packages.join(' ')}) || { apt-get update -qq && '
                '(DEBIAN_FRONTEND=noninteractive apt-get install --only-upgrade -y '
                '${packages.join(' ')}); }'
          : 'dnf -y upgrade ${packages.join(' ')}';
    }
    final result = await _runLogged(
      script,
      onLog: onLog,
      timeout: const Duration(minutes: 15),
    );
    if (result.exitCode != 0) {
      throw StateError(_tail(result.output));
    }
    await _verifyInstalled(app, result.output);
    return _tail(result.output);
  }

  /// Copot paket dari server. [purge] ikut menghapus file konfigurasi.
  Future<String> uninstall(
    StoreApp app, {
    bool purge = false,
    void Function(String log)? onLog,
  }) async {
    final manager = await packageManager();
    final String script;
    if (app.customUninstall != null) {
      script = app.customUninstall!;
    } else if (manager == 'apt') {
      script =
          'DEBIAN_FRONTEND=noninteractive apt-get ${purge ? 'purge' : 'remove'} -y '
          '${_packages(app, manager).join(' ')}';
    } else if (manager == 'dnf') {
      script = 'dnf -y remove ${_packages(app, manager).join(' ')}';
    } else {
      script = '';
    }
    if (script.isEmpty) {
      throw StateError('Package manager (apt/dnf/yum) tidak ditemukan.');
    }
    final result = await _runLogged(
      script,
      onLog: onLog,
      timeout: const Duration(minutes: 10),
    );
    if (result.exitCode != 0) {
      throw StateError(_tail(result.output));
    }
    final verify = await ssh.run(
      '(${app.checkCommand}) >/dev/null 2>&1 && echo 1 || echo 0',
    );
    if (verify.trim() == '1') {
      throw StateError('${app.name} masih terdeteksi setelah dicopot.');
    }
    final clean = result.output.replaceAll('__SAKU_OK__', '').trim();
    return _tail(clean);
  }

  Future<String> _postInstall(StoreApp app) async {
    final parts = <String>[];
    if (app.postInstall != null) parts.add(app.postInstall!);
    if (app.serviceUnits.isNotEmpty) {
      final units = app.serviceUnits
          .map((unit) => SshService.quote(unit))
          .join(' ');
      parts.add(
        'for _saku_u in $units; do '
        'systemctl enable --now "\$_saku_u" 2>/dev/null || true; done',
      );
    }
    if (parts.isEmpty) return '';
    try {
      return await ssh.runSudo(
        parts.join('\n'),
        timeout: const Duration(seconds: 90),
      );
    } catch (_) {
      return '';
    }
  }

  Future<void> _verifyInstalled(StoreApp app, String output) async {
    final verify = await ssh.run(
      '(${app.checkCommand}) >/dev/null 2>&1 && echo 1 || echo 0',
    );
    if (verify.trim() != '1') {
      throw StateError(_tail(output));
    }
  }

  List<String> _packages(StoreApp app, String manager) {
    if (app.isCustom) return const [];
    final raw = manager == 'apt' ? app.aptPackage : app.dnfPackage;
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(RegExp(r'\s+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  /// Jalankan skrip di server sambil mem-polling log ke UI.
  Future<({String output, int exitCode})> _runLogged(
    String script, {
    void Function(String log)? onLog,
    Duration timeout = const Duration(minutes: 12),
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final log = '/tmp/saku-store-$id.log';
    final done = '/tmp/saku-store-$id.done';
    final wrapped = '$script; echo \$? > $done';
    final started = await ssh.runSudo(
      'rm -f $log $done; nohup bash -c ${SshService.quote(wrapped)} '
      '> $log 2>&1 & echo __SAKU_STARTED__',
    );
    if (!started.contains('__SAKU_STARTED__')) {
      throw StateError(_tail(started));
    }

    final deadline = DateTime.now().add(timeout);
    var output = '';
    while (true) {
      await Future<void>.delayed(const Duration(seconds: 1));
      final snapshot = await ssh.run(
        'tail -c 12000 $log 2>/dev/null; '
        'echo __SAKU_SEP__; cat $done 2>/dev/null',
      );
      final parts = snapshot.split('__SAKU_SEP__');
      output = parts.first;
      onLog?.call(_cleanLog(output));
      final code = parts.length > 1 ? parts[1].trim() : '';
      if (code.isNotEmpty) {
        final exitCode = int.tryParse(code) ?? 1;
        await ssh.runSudo('rm -f $log $done').catchError((_) => '');
        return (output: output, exitCode: exitCode);
      }
      if (DateTime.now().isAfter(deadline)) {
        await ssh.runSudo('rm -f $log $done').catchError((_) => '');
        throw StateError(
          'Waktu habis. Log terakhir:\n${_tail(_cleanLog(output))}',
        );
      }
    }
  }

  /// Buang karakter progress bar dan batasi ke 140 baris terakhir.
  static String _cleanLog(String raw) {
    final lines = raw
        .split('\n')
        .map((line) => line.replaceAll('\r', '').trimRight())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.length <= 140) return lines.join('\n');
    return lines.sublist(lines.length - 140).join('\n');
  }

  static String _installCommand(StoreApp app, String manager) {
    if (app.customInstall != null) return app.customInstall!;
    final packages = manager == 'apt' ? app.aptPackage : app.dnfPackage;
    if (packages == null || packages.isEmpty) {
      throw StateError('Paket untuk ${app.name} belum tersedia di katalog.');
    }
    return manager == 'apt'
        ? 'DEBIAN_FRONTEND=noninteractive apt-get install -y $packages'
        : 'dnf -y install $packages';
  }

  static String _tail(String output) {
    final lines = output
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return 'Tidak ada output.';
    return lines.length <= 8
        ? lines.join('\n')
        : lines.sublist(lines.length - 8).join('\n');
  }
}
