import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'ssh_service.dart';

/// Konfigurasi Backup Center. Password tidak disimpan di sini; ia masuk ke
/// Android Keystore dan file env 600 di VPS.
class BackupConfig {
  final String repo;
  final String paths;
  final String remote;
  final int hour;
  final int minute;
  final bool enabled;

  const BackupConfig({
    this.repo = '/var/backups/saku',
    this.paths = '/var/www /etc/nginx /home',
    this.remote = '',
    this.hour = 2,
    this.minute = 30,
    this.enabled = false,
  });

  BackupConfig copyWith({
    String? repo,
    String? paths,
    String? remote,
    int? hour,
    int? minute,
    bool? enabled,
  }) =>
      BackupConfig(
        repo: repo ?? this.repo,
        paths: paths ?? this.paths,
        remote: remote ?? this.remote,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'repo': repo,
        'paths': paths,
        'remote': remote,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
      };

  factory BackupConfig.fromJson(Map<String, dynamic> json) => BackupConfig(
        repo: json['repo'] as String? ?? '/var/backups/saku',
        paths: json['paths'] as String? ?? '/var/www /etc/nginx /home',
        remote: json['remote'] as String? ?? '',
        hour: json['hour'] as int? ?? 2,
        minute: json['minute'] as int? ?? 30,
        enabled: json['enabled'] as bool? ?? false,
      );

  String get scheduleLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class BackupSnapshot {
  final String id;
  final String shortId;
  final String time;
  final List<String> paths;
  final String hostname;

  const BackupSnapshot({
    required this.id,
    required this.shortId,
    required this.time,
    required this.paths,
    required this.hostname,
  });

  String get dateLabel {
    final parsed = DateTime.tryParse(time);
    if (parsed == null) return time;
    final local = parsed.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

class BackupStatus {
  final bool resticInstalled;
  final bool rcloneInstalled;
  final String resticVersion;
  final bool repoReady;
  final bool scheduleActive;
  final int snapshotCount;
  final String repoSize;
  final String? error;

  const BackupStatus({
    this.resticInstalled = false,
    this.rcloneInstalled = false,
    this.resticVersion = '',
    this.repoReady = false,
    this.scheduleActive = false,
    this.snapshotCount = 0,
    this.repoSize = '',
    this.error,
  });
}

/// Backup terenkripsi restic lewat SSH. Password hanya ditulis ke
/// `/etc/serversaku/restic.env` (600) dan tidak pernah menjadi argumen atau
/// log aplikasi.
class BackupService {
  static const configKey = 'backup_config';
  static const passwordKey = 'backup_restic_password';
  static const envPath = '/etc/serversaku/restic.env';
  static const cronPath = '/etc/cron.d/serversaku-backup';
  static const _prefix =
      'set -a; . $envPath 2>/dev/null; set +a; ';

  final SshService ssh;
  BackupService(this.ssh);

  static Future<BackupConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(configKey);
    if (raw == null || raw.isEmpty) return const BackupConfig();
    try {
      return BackupConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const BackupConfig();
    }
  }

  static Future<void> saveConfig(BackupConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(configKey, jsonEncode(config.toJson()));
  }

  static String buildEnv(BackupConfig config, String password) =>
      'RESTIC_REPOSITORY=${config.repo}\n'
      'RESTIC_PASSWORD=$password\n';

  static String buildCron(BackupConfig config) {
    final paths = config.paths.trim();
    final time = '${config.minute} ${config.hour} * * *';
    return '# Dikelola ServerSaku — jangan edit manual.\n'
        '$time root bash -c ${_cronQuote('set -a; . $envPath; set +a; '
            'restic backup $paths --exclude /proc --exclude /sys '
            '--exclude /dev --exclude /run >>/var/log/serversaku-backup.log '
            '2>&1')}\n';
  }

  static String _cronQuote(String value) =>
      "'${value.replaceAll("'", "'\\''")}'";

  Future<void> writeEnv(BackupConfig config, String password) async {
    final payload = base64.encode(
      utf8.encode(buildEnv(config, password)),
    );
    await ssh.runSudo(
      'mkdir -p /etc/serversaku && '
      'printf %s ${SshService.quote(payload)} | base64 -d > $envPath && '
      'chmod 600 $envPath && chown root:root $envPath',
      timeout: const Duration(seconds: 60),
    );
  }

  Future<BackupStatus> status() async {
    final script = '''
if command -v restic >/dev/null 2>&1; then echo "R:1"; restic version 2>/dev/null | head -n 1; else echo "R:0"; fi
if command -v rclone >/dev/null 2>&1; then echo "L:1"; else echo "L:0"; fi
if test -f $cronPath; then echo "C:1"; else echo "C:0"; fi
if test -f $envPath; then
  if ${_prefix}restic cat config >/dev/null 2>&1; then
    echo "E:1"
    ${_prefix}restic snapshots --json 2>/dev/null | head -c 60000
  else
    echo "E:0"
  fi
else
  echo "E:0"
fi
''';
    String out;
    try {
      out = await ssh.runSudo(script, timeout: const Duration(seconds: 90));
    } catch (e) {
      return BackupStatus(error: '$e');
    }
    var resticInstalled = false;
    var rcloneInstalled = false;
    var scheduleActive = false;
    var repoReady = false;
    var version = '';
    final json = StringBuffer();
    var collecting = false;
    for (final raw in out.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('R:')) {
        resticInstalled = line.substring(2).trim() == '1';
      } else if (line.startsWith('L:')) {
        rcloneInstalled = line.substring(2).trim() == '1';
      } else if (line.startsWith('C:')) {
        scheduleActive = line.substring(2).trim() == '1';
      } else if (line.startsWith('E:')) {
        repoReady = line.substring(2).trim() == '1';
      } else if (line.startsWith('restic ')) {
        version = line;
      } else if (line.trimLeft().startsWith('[')) {
        collecting = true;
        json.writeln(line);
      } else if (collecting) {
        json.writeln(line);
      }
    }
    final snapshots = parseSnapshots(json.toString());
    return BackupStatus(
      resticInstalled: resticInstalled,
      rcloneInstalled: rcloneInstalled,
      resticVersion: version.replaceFirst('restic ', ''),
      repoReady: repoReady,
      scheduleActive: scheduleActive,
      snapshotCount: snapshots.length,
    );
  }

  static List<BackupSnapshot> parseSnapshots(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const [];
    try {
      final data = jsonDecode(text);
      if (data is! List) return const [];
      final result = <BackupSnapshot>[];
      for (final item in data) {
        if (item is! Map) continue;
        result.add(BackupSnapshot(
          id: '${item['id'] ?? ''}',
          shortId: '${item['short_id'] ?? item['id'] ?? ''}',
          time: '${item['time'] ?? ''}',
          paths: (item['paths'] as List?)?.map((e) => '$e').toList() ??
              const [],
          hostname: '${item['hostname'] ?? ''}',
        ));
      }
      result.sort((a, b) => b.time.compareTo(a.time));
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<List<BackupSnapshot>> snapshots() async {
    final out = await ssh.runSudo(
      _prefix + 'restic snapshots --json 2>&1 | head -c 200000',
      timeout: const Duration(seconds: 90),
    );
    return parseSnapshots(out);
  }

  Future<String> initRepo(BackupConfig config, String password) async {
    await writeEnv(config, password);
    final out = await ssh.runSudo(
      _prefix + 'restic init 2>&1',
      timeout: const Duration(minutes: 3),
    );
    final text = out.trim();
    if (text.toLowerCase().contains('already initialized')) {
      return 'Repositori sudah siap dipakai.';
    }
    return text.isEmpty ? 'Repositori restic siap.' : text;
  }

  Future<String> backup(
    BackupConfig config, {
    void Function(String log)? onLog,
  }) async {
    final paths = config.paths.trim();
    if (paths.isEmpty) throw StateError('Path backup masih kosong.');
    final command = _prefix +
        'restic backup $paths --exclude /proc --exclude /sys '
            '--exclude /dev --exclude /run 2>&1';
    final text = await ssh.runSudo(
      command,
      timeout: const Duration(minutes: 30),
    );
    onLog?.call(text);
    if (text.contains('Fatal:') || text.contains('wrong password')) {
      throw StateError(text.trim());
    }
    return text.trim();
  }

  Future<String> restore(
    BackupSnapshot snapshot,
    String target,
  ) async {
    final out = await ssh.runSudo(
      _prefix + 'restic restore ${SshService.quote(snapshot.id)} '
          '--target ${SshService.quote(target)} 2>&1',
      timeout: const Duration(minutes: 30),
    );
    return out.trim().isEmpty ? 'Restore selesai.' : out.trim();
  }

  Future<String> forget() async {
    final out = await ssh.runSudo(
      _prefix + 'restic forget --keep-daily 7 --keep-weekly 4 '
          '--keep-monthly 6 --prune 2>&1',
      timeout: const Duration(minutes: 30),
    );
    return out.trim().isEmpty ? 'Snapshot lama dibersihkan.' : out.trim();
  }

  Future<String> copyToRemote(BackupConfig config) async {
    final remote = config.remote.trim();
    if (remote.isEmpty) throw StateError('Remote rclone belum diisi.');
    final out = await ssh.runSudo(
      _prefix + 'rclone sync ${SshService.quote(config.repo)} '
          '${SshService.quote(remote)} --progress=false 2>&1',
      timeout: const Duration(minutes: 30),
    );
    return out.trim().isEmpty ? 'Repo disalin ke $remote.' : out.trim();
  }

  Future<void> applySchedule(BackupConfig config) async {
    if (!config.enabled) {
      await ssh.runSudo(
        'rm -f $cronPath',
        timeout: const Duration(seconds: 30),
      );
      return;
    }
    final payload = base64.encode(utf8.encode(buildCron(config)));
    await ssh.runSudo(
      'printf %s ${SshService.quote(payload)} | base64 -d > $cronPath && '
      'chmod 644 $cronPath && chown root:root $cronPath',
      timeout: const Duration(seconds: 30),
    );
  }
}
