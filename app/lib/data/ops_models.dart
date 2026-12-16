enum LogLevel { error, warning, info, debug }

extension LogLevelX on LogLevel {
  String get label => switch (this) {
        LogLevel.error => 'ERROR',
        LogLevel.warning => 'WARN',
        LogLevel.info => 'INFO',
        LogLevel.debug => 'DEBUG',
      };
}

/// Satu baris log yang sudah dibersihkan dari ANSI dan diklasifikasi.
class LogLine {
  final String raw;
  final String? timestamp;
  final LogLevel level;
  final String message;

  const LogLine({
    required this.raw,
    required this.level,
    required this.message,
    this.timestamp,
  });

  static final _ansi = RegExp(r'\x1B\[[0-9;?]*[ -/]*[@-~]');
  static final _iso = RegExp(r'^(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}\S*)');
  static final _syslog = RegExp(r'^([A-Z][a-z]{2}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})');
  static final _error = RegExp(
    r'\b(error|err|fail(ed|ure)?|fatal|critical|panic|exception|traceback|denied|refused|timeout)\b',
    caseSensitive: false,
  );
  static final _warn = RegExp(
    r'\b(warn(ing)?|deprecated|retry|slow|degraded)\b',
    caseSensitive: false,
  );
  static final _debug = RegExp(
    r'\b(debug|trace|verbose)\b',
    caseSensitive: false,
  );

  factory LogLine.parse(String raw) {
    final clean = raw.replaceAll(_ansi, '').replaceAll('\r', '');
    final iso = _iso.firstMatch(clean);
    final syslog = iso == null ? _syslog.firstMatch(clean) : null;
    final stamp = iso?.group(1) ?? syslog?.group(1);
    var body = clean;
    if (stamp != null) {
      body = clean.substring(clean.indexOf(stamp) + stamp.length).trimLeft();
    }
    // journalctl menambahkan "hostname unit[pid]:" di depan pesan.
    final colon = body.indexOf(': ');
    if (colon > 0 && colon < 90 && body.substring(0, colon).contains(' ')) {
      body = body.substring(colon + 2);
    }
    final level = _error.hasMatch(body)
        ? LogLevel.error
        : _warn.hasMatch(body)
            ? LogLevel.warning
            : _debug.hasMatch(body)
                ? LogLevel.debug
                : LogLevel.info;
    return LogLine(
      raw: clean,
      timestamp: stamp,
      level: level,
      message: body.trim().isEmpty ? clean : body.trim(),
    );
  }
}

class DockerContainer {
  final String id;
  final String name;
  final String image;
  final String state;
  final String status;
  final String ports;
  final String runningFor;
  final String command;
  final String project;

  /// Statistik opsional dari `docker stats --no-stream`.
  final double? cpuPercent;
  final double? memPercent;
  final String memUsage;
  final String netIO;
  final String blockIO;
  final int? pids;

  const DockerContainer({
    required this.id,
    required this.name,
    required this.image,
    required this.state,
    required this.status,
    required this.ports,
    this.runningFor = '',
    this.command = '',
    this.project = '',
    this.cpuPercent,
    this.memPercent,
    this.memUsage = '',
    this.netIO = '',
    this.blockIO = '',
    this.pids,
  });

  bool get running => state.toLowerCase() == 'running';
  bool get paused => state.toLowerCase() == 'paused';

  DockerContainer withStats({
    double? cpu,
    double? mem,
    String? memUsage,
    String? netIO,
    String? blockIO,
    int? pids,
  }) =>
      DockerContainer(
        id: id,
        name: name,
        image: image,
        state: state,
        status: status,
        ports: ports,
        runningFor: runningFor,
        command: command,
        project: project,
        cpuPercent: cpu,
        memPercent: mem,
        memUsage: memUsage ?? this.memUsage,
        netIO: netIO ?? this.netIO,
        blockIO: blockIO ?? this.blockIO,
        pids: pids,
      );
}

class DockerImage {
  final String repository;
  final String tag;
  final String id;
  final String size;
  final String createdSince;

  const DockerImage({
    required this.repository,
    required this.tag,
    required this.id,
    required this.size,
    this.createdSince = '',
  });

  String get reference =>
      repository == '<none>' && tag == '<none>' ? id : '$repository:$tag';
  bool get dangling => repository == '<none>' || tag == '<none>';
}

class DockerComposeProject {
  final String name;
  final String status;
  final String configFiles;

  const DockerComposeProject({
    required this.name,
    required this.status,
    this.configFiles = '',
  });

  bool get running => status.toLowerCase().contains('running');
}

class DockerOverview {
  final bool available;
  final String? error;
  final List<DockerContainer> containers;
  final List<DockerImage> images;
  final List<DockerComposeProject> compose;

  const DockerOverview({
    required this.available,
    this.error,
    this.containers = const [],
    this.images = const [],
    this.compose = const [],
  });

  int get runningCount => containers.where((c) => c.running).length;

  bool get composeSupported => compose.isNotEmpty;
}

class ProcessInfo {
  final int pid;
  final int ppid;
  final String user;
  final double cpu;
  final double mem;
  final int rssKb;
  final String elapsed;
  final String command;

  const ProcessInfo({
    required this.pid,
    required this.ppid,
    required this.user,
    required this.cpu,
    required this.mem,
    required this.rssKb,
    required this.elapsed,
    required this.command,
  });

  String get name {
    final first = command.trim().split(RegExp(r'\s+')).first;
    final slash = first.lastIndexOf('/');
    return slash >= 0 ? first.substring(slash + 1) : first;
  }

  String get memoryText {
    final mb = rssKb / 1024;
    return mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(1)} GB'
        : '${mb.toStringAsFixed(0)} MB';
  }
}

class ProcessSnapshot {
  final List<ProcessInfo> processes;
  final Set<int> protectedPids;
  final int? total;
  final String? error;

  const ProcessSnapshot({
    this.processes = const [],
    this.protectedPids = const {},
    this.total,
    this.error,
  });
}

// ───────────────────────────────────────────────────────────────────────────
// Transfer queue
// ───────────────────────────────────────────────────────────────────────────

enum TransferDirection { upload, download }

extension TransferDirectionX on TransferDirection {
  String get label => this == TransferDirection.upload ? 'Unggah' : 'Unduh';
}

enum TransferStatus { queued, running, paused, done, failed, canceled }

extension TransferStatusX on TransferStatus {
  bool get active =>
      this == TransferStatus.queued ||
      this == TransferStatus.running ||
      this == TransferStatus.paused;
  bool get finished =>
      this == TransferStatus.done ||
      this == TransferStatus.failed ||
      this == TransferStatus.canceled;
}

/// Satu pekerjaan transfer SFTP. Field progress sengaja mutable supaya
/// [TransferQueue] bisa memperbarui tanpa membuat objek baru setiap chunk.
class TransferJob {
  final String id;
  final TransferDirection direction;
  final String name;
  final String localPath;
  final String remotePath;
  final int totalBytes;
  final DateTime createdAt;
  int transferredBytes;
  TransferStatus status;
  String? error;
  DateTime? finishedAt;
  bool cancelRequested;
  bool pauseRequested;
  int attempts;

  TransferJob({
    required this.id,
    required this.direction,
    required this.name,
    required this.localPath,
    required this.remotePath,
    required this.totalBytes,
    required this.createdAt,
    this.transferredBytes = 0,
    this.status = TransferStatus.queued,
    this.error,
    this.finishedAt,
    this.cancelRequested = false,
    this.pauseRequested = false,
    this.attempts = 0,
  });

  double get progress => totalBytes <= 0
      ? (status == TransferStatus.done ? 1 : 0)
      : (transferredBytes / totalBytes).clamp(0, 1).toDouble();

  String get sizeText {
    String format(int bytes) {
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
      return '$bytes B';
    }

    return totalBytes > 0
        ? '${format(transferredBytes)} / ${format(totalBytes)}'
        : format(transferredBytes);
  }
}

// ───────────────────────────────────────────────────────────────────────────
// VPS Doctor
// ───────────────────────────────────────────────────────────────────────────

enum DoctorSeverity { ok, info, warning, critical }

extension DoctorSeverityX on DoctorSeverity {
  int get weight => switch (this) {
        DoctorSeverity.ok => 0,
        DoctorSeverity.info => 1,
        DoctorSeverity.warning => 2,
        DoctorSeverity.critical => 3,
      };

  String get label => switch (this) {
        DoctorSeverity.ok => 'Sehat',
        DoctorSeverity.info => 'Info',
        DoctorSeverity.warning => 'Perhatian',
        DoctorSeverity.critical => 'Kritis',
      };
}

class DoctorFinding {
  final String id;
  final String title;
  final String detail;
  final DoctorSeverity severity;

  /// Perintah opsional yang bisa dijalankan pengguna sebagai tindak lanjut.
  final String? actionLabel;
  final String? actionCommand;

  const DoctorFinding({
    required this.id,
    required this.title,
    required this.detail,
    required this.severity,
    this.actionLabel,
    this.actionCommand,
  });
}

class DoctorReport {
  final List<DoctorFinding> findings;
  final DateTime checkedAt;
  final Duration duration;
  final String? error;

  const DoctorReport({
    this.findings = const [],
    required this.checkedAt,
    this.duration = Duration.zero,
    this.error,
  });

  int get criticalCount => findings
      .where((f) => f.severity == DoctorSeverity.critical)
      .length;
  int get warningCount =>
      findings.where((f) => f.severity == DoctorSeverity.warning).length;
  int get okCount =>
      findings.where((f) => f.severity == DoctorSeverity.ok).length;

  /// 0–100. Setiap temuan kritis memotong 25 poin, peringatan 10 poin.
  int get score {
    final penalty = criticalCount * 25 + warningCount * 10;
    return (100 - penalty).clamp(0, 100);
  }

  DoctorSeverity get overall => criticalCount > 0
      ? DoctorSeverity.critical
      : warningCount > 0
          ? DoctorSeverity.warning
          : DoctorSeverity.ok;
}

// ───────────────────────────────────────────────────────────────────────────
// SSL & domain monitor
// ───────────────────────────────────────────────────────────────────────────

class DomainCheck {
  final String host;
  final int port;
  final int? statusCode;
  final String? redirectTo;
  final String? issuer;
  final DateTime? validFrom;
  final DateTime? validTo;
  final String? error;
  final DateTime checkedAt;
  final bool hsts;

  const DomainCheck({
    required this.host,
    this.port = 443,
    this.statusCode,
    this.redirectTo,
    this.issuer,
    this.validFrom,
    this.validTo,
    this.error,
    required this.checkedAt,
    this.hsts = false,
  });

  int? get daysLeft {
    final end = validTo;
    if (end == null) return null;
    return end.difference(DateTime.now()).inDays;
  }

  bool get reachable => statusCode != null && error == null;

  bool get certificateValid =>
      validTo != null && validTo!.isAfter(DateTime.now());

  DoctorSeverity get severity {
    if (error != null) return DoctorSeverity.warning;
    if (validTo == null) return DoctorSeverity.warning;
    if (!certificateValid) return DoctorSeverity.critical;
    final days = daysLeft ?? 0;
    if (days <= 7) return DoctorSeverity.critical;
    if (days <= 30) return DoctorSeverity.warning;
    return DoctorSeverity.ok;
  }

  String get label => port == 443 ? host : '$host:$port';
}

/// Domain yang dipantau, disimpan per server.
class MonitoredDomain {
  final String host;
  final int port;

  const MonitoredDomain({required this.host, this.port = 443});

  String get key => '$host:$port';

  String get label => port == 443 ? host : '$host:$port';

  Map<String, dynamic> toJson() => {'host': host, 'port': port};

  factory MonitoredDomain.fromJson(Map<String, dynamic> json) =>
      MonitoredDomain(
        host: json['host'] as String? ?? '',
        port: (json['port'] as num?)?.toInt() ?? 443,
      );
}

// ───────────────────────────────────────────────────────────────────────────
// Security panel
// ───────────────────────────────────────────────────────────────────────────

class SecurityReport {
  final bool firewallInstalled;
  final bool firewallActive;
  final String firewallDetail;
  final bool fail2banInstalled;
  final bool fail2banActive;
  final String fail2banDetail;
  final int failedLogins24h;
  final List<String> failedLoginSamples;
  final List<String> lastLogins;
  final List<String> openPorts;
  final String sshRootLogin;
  final String sshPasswordAuth;
  final int pendingUpdates;
  final bool rebootRequired;
  final DateTime checkedAt;
  final String? error;

  const SecurityReport({
    this.firewallInstalled = false,
    this.firewallActive = false,
    this.firewallDetail = '',
    this.fail2banInstalled = false,
    this.fail2banActive = false,
    this.fail2banDetail = '',
    this.failedLogins24h = 0,
    this.failedLoginSamples = const [],
    this.lastLogins = const [],
    this.openPorts = const [],
    this.sshRootLogin = 'unknown',
    this.sshPasswordAuth = 'unknown',
    this.pendingUpdates = 0,
    this.rebootRequired = false,
    required this.checkedAt,
    this.error,
  });

  int get riskScore {
    var score = 100;
    if (!firewallActive) score -= 20;
    if (!fail2banActive) score -= 10;
    if (sshRootLogin.toLowerCase() == 'yes') score -= 20;
    if (sshPasswordAuth.toLowerCase() == 'yes') score -= 10;
    if (failedLogins24h > 100) score -= 15;
    if (pendingUpdates > 0) score -= 10;
    if (rebootRequired) score -= 5;
    return score.clamp(0, 100);
  }

  List<String> get warnings {
    final list = <String>[];
    if (!firewallActive) {
      list.add(firewallInstalled
          ? 'Firewall terpasang tetapi tidak aktif.'
          : 'Tidak ada firewall (ufw) yang terdeteksi.');
    }
    if (!fail2banActive) {
      list.add(fail2banInstalled
          ? 'Fail2ban terpasang tetapi tidak berjalan.'
          : 'Fail2ban tidak terpasang — brute force SSH tidak dibatasi.');
    }
    if (sshRootLogin.toLowerCase() == 'yes') {
      list.add('Login root lewat SSH masih diizinkan.');
    }
    if (sshPasswordAuth.toLowerCase() == 'yes') {
      list.add('Autentikasi password SSH masih aktif; pertimbangkan SSH key.');
    }
    if (failedLogins24h > 100) {
      list.add('${failedLogins24h} percobaan login gagal dalam 24 jam.');
    }
    if (pendingUpdates > 0) {
      list.add('$pendingUpdates paket keamanan menunggu pembaruan.');
    }
    if (rebootRequired) list.add('Server meminta reboot setelah pembaruan.');
    return list;
  }
}

// ───────────────────────────────────────────────────────────────────────────
// Local audit log
// ───────────────────────────────────────────────────────────────────────────

class AuditEvent {
  final DateTime time;
  final String action;
  final String detail;
  final String? server;
  final String risk;

  const AuditEvent({
    required this.time,
    required this.action,
    required this.detail,
    this.server,
    this.risk = 'safe',
  });

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'action': action,
        'detail': detail,
        'server': server,
        'risk': risk,
      };

  factory AuditEvent.fromJson(Map<String, dynamic> json) => AuditEvent(
        time:
            DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        action: json['action'] as String? ?? '',
        detail: json['detail'] as String? ?? '',
        server: json['server'] as String?,
        risk: json['risk'] as String? ?? 'safe',
      );
}

// ───────────────────────────────────────────────────────────────────────────
// Docker deeper
// ───────────────────────────────────────────────────────────────────────────

class ContainerFile {
  final String name;
  final String path;
  final bool isDir;
  final int? size;

  const ContainerFile({
    required this.name,
    required this.path,
    required this.isDir,
    this.size,
  });
}

class ComposeFileContent {
  final String path;
  final String content;

  const ComposeFileContent({required this.path, required this.content});
}
