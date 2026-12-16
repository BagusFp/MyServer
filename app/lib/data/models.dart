import 'package:flutter/material.dart';

class ServerProfile {
  final String name;
  final String host;
  final int port;
  final String username;
  final String password;
  final bool useKey;

  /// Grup bebas untuk mengelompokkan VPS (mis. Produksi, Klien, Staging).
  final String group;

  /// Warna label profil (tangerine, pine, blue, pink, yellow).
  final String colorKey;

  /// Model AI default untuk server ini (`provider/model`), kosong = otomatis.
  final String defaultModel;

  const ServerProfile({
    required this.name,
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    this.useKey = false,
    this.group = 'Umum',
    this.colorKey = 'tangerine',
    this.defaultModel = '',
  });

  ServerProfile copyWith({
    String? name,
    String? host,
    int? port,
    String? username,
    String? password,
    bool? useKey,
    String? group,
    String? colorKey,
    String? defaultModel,
  }) {
    return ServerProfile(
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      password: password ?? this.password,
      useKey: useKey ?? this.useKey,
      group: group ?? this.group,
      colorKey: colorKey ?? this.colorKey,
      defaultModel: defaultModel ?? this.defaultModel,
    );
  }

  String get address => port == 22 ? host : '$host:$port';

  Map<String, dynamic> toJson() => {
        'name': name,
        'host': host,
        'port': port,
        'username': username,
        'password': password,
        'useKey': useKey,
        'group': group,
        'colorKey': colorKey,
        'defaultModel': defaultModel,
      };

  factory ServerProfile.fromJson(Map<String, dynamic> json) => ServerProfile(
        name: json['name'] as String? ?? 'VPS Saya',
        host: json['host'] as String? ?? '',
        port: (json['port'] as num?)?.toInt() ?? 22,
        username: json['username'] as String? ?? 'root',
        password: json['password'] as String? ?? '',
        useKey: json['useKey'] as bool? ?? false,
        group: json['group'] as String? ?? 'Umum',
        colorKey: json['colorKey'] as String? ?? 'tangerine',
        defaultModel: json['defaultModel'] as String? ?? '',
      );
}

/// Warna label untuk kartu profil server.
Color colorForProfile(String key) {
  switch (key) {
    case 'pine':
      return const Color(0xFF2F6153);
    case 'blue':
      return const Color(0xFF55C7F4);
    case 'pink':
      return const Color(0xFFFF97B8);
    case 'yellow':
      return const Color(0xFFFFD84D);
    default:
      return const Color(0xFFF08A3C);
  }
}

class ServiceDef {
  final String name;
  final String unit;
  final String description;
  final String iconKey;

  /// Kosong = memakai systemctl. Diisi untuk proses non-systemd (mis. OpenCode).
  final String checkCommand;
  final String startCommand;
  final String stopCommand;
  final String restartCommand;
  final String logCommand;

  const ServiceDef({
    required this.name,
    required this.unit,
    required this.description,
    required this.iconKey,
    this.checkCommand = '',
    this.startCommand = '',
    this.stopCommand = '',
    this.restartCommand = '',
    this.logCommand = '',
  });

  bool get isCustom => checkCommand.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'name': name,
        'unit': unit,
        'description': description,
        'iconKey': iconKey,
        'checkCommand': checkCommand,
        'startCommand': startCommand,
        'stopCommand': stopCommand,
        'restartCommand': restartCommand,
        'logCommand': logCommand,
      };

  factory ServiceDef.fromJson(Map<String, dynamic> json) => ServiceDef(
        name: json['name'] as String? ?? 'Layanan',
        unit: json['unit'] as String? ?? '',
        description: json['description'] as String? ?? '',
        iconKey: json['iconKey'] as String? ?? 'server',
        checkCommand: json['checkCommand'] as String? ?? '',
        startCommand: json['startCommand'] as String? ?? '',
        stopCommand: json['stopCommand'] as String? ?? '',
        restartCommand: json['restartCommand'] as String? ?? '',
        logCommand: json['logCommand'] as String? ?? '',
      );
}

class WebAppDef {
  final String name;
  final String description;
  final String iconKey;
  final String url;
  final String remoteHost;
  final int? remotePort;

  /// Sumber deteksi: `nginx`, `apache`, `litespeed`, `caddy`, `certbot`,
  /// `port`, atau kosong untuk entri manual. Dipakai UI untuk label sumber.
  final String sourceKey;

  const WebAppDef({
    required this.name,
    required this.description,
    required this.iconKey,
    required this.url,
    this.remoteHost = '127.0.0.1',
    this.remotePort,
    this.sourceKey = '',
  });

  bool get isTunneled => remotePort != null && remotePort! > 0;

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'iconKey': iconKey,
        'url': url,
        'remoteHost': remoteHost,
        'remotePort': remotePort,
        'sourceKey': sourceKey,
      };

  factory WebAppDef.fromJson(Map<String, dynamic> json) => WebAppDef(
        name: json['name'] as String? ?? 'Web App',
        description: json['description'] as String? ?? '',
        iconKey: json['iconKey'] as String? ?? 'globe',
        url: json['url'] as String? ?? '',
        remoteHost: json['remoteHost'] as String? ?? '127.0.0.1',
        remotePort: (json['remotePort'] as num?)?.toInt(),
        sourceKey: json['sourceKey'] as String? ?? '',
      );
}

class ServerMetrics {
  final String hostname;
  final String os;
  final String uptime;
  final String ip;
  final double cpuPercent;
  final int memTotalMb;
  final int memUsedMb;
  final double diskPercent;
  final String diskSummary;
  final String load;

  const ServerMetrics({
    this.hostname = '—',
    this.os = '—',
    this.uptime = '—',
    this.ip = '—',
    this.cpuPercent = 0,
    this.memTotalMb = 0,
    this.memUsedMb = 0,
    this.diskPercent = 0,
    this.diskSummary = '—',
    this.load = '—',
  });

  double get memPercent =>
      memTotalMb > 0 ? (memUsedMb / memTotalMb * 100).clamp(0, 100).toDouble() : 0;

  String get memoryText =>
      memTotalMb > 0 ? '${_mb(memUsedMb)} / ${_mb(memTotalMb)}' : '—';

  static String _mb(int value) =>
      value >= 1024 ? '${(value / 1024).toStringAsFixed(1)} GB' : '$value MB';

  bool get isEmpty => hostname == '—';
}

Color colorFor(String key) {
  switch (key) {
    case 'bot':
    case 'sparkles':
      return const Color(0xFFE07A2F);
    case 'globe':
      return const Color(0xFF2F8F6B);
    case 'database':
      return const Color(0xFF6C63A8);
    case 'code':
      return const Color(0xFF3E7CB1);
    case 'terminal':
      return const Color(0xFFC75D5D);
    case 'cloud':
      return const Color(0xFF4C9AA6);
    default:
      return const Color(0xFFB26A2C);
  }
}

IconData iconFor(String key) {
  switch (key) {
    case 'bot':
      return Icons.smart_toy_rounded;
    case 'sparkles':
      return Icons.auto_awesome_rounded;
    case 'globe':
      return Icons.public_rounded;
    case 'database':
      return Icons.storage_rounded;
    case 'terminal':
      return Icons.terminal_rounded;
    case 'cloud':
      return Icons.cloud_rounded;
    case 'shield':
      return Icons.shield_rounded;
    case 'code':
      return Icons.code_rounded;
    case 'chart':
      return Icons.show_chart_rounded;
    case 'check':
      return Icons.fact_check_rounded;
    case 'pulse':
      return Icons.monitor_heart_rounded;
    case 'info':
      return Icons.info_outline_rounded;
    case 'trash':
      return Icons.delete_sweep_rounded;
    case 'refresh':
      return Icons.refresh_rounded;
    case 'network':
      return Icons.lan_rounded;
    case 'folder':
      return Icons.folder_rounded;
    case 'backup':
      return Icons.backup_rounded;
    case 'lock':
      return Icons.lock_rounded;
    case 'bolt':
      return Icons.bolt_rounded;
    case 'disk':
      return Icons.disc_full_rounded;
    default:
      return Icons.dns_rounded;
  }
}

const _opencodeStart =
    "pgrep -f 'opencode serve' >/dev/null || nohup /root/.opencode/bin/opencode serve --service >/root/.opencode/serve.log 2>&1 &";
const _opencodeStop = "pkill -f 'opencode serve' || true";
const _opencodeRestart =
    "$_opencodeStop; sleep 1; $_opencodeStart";

const defaultServices = <ServiceDef>[
  ServiceDef(
    name: 'OpenCode AI',
    unit: 'opencode-process',
    description: 'Serve AI coding • 127.0.0.1:49374',
    iconKey: 'bot',
    checkCommand: "pgrep -f 'opencode serve' >/dev/null && echo active || echo inactive",
    startCommand: _opencodeStart,
    stopCommand: _opencodeStop,
    restartCommand: _opencodeRestart,
    logCommand: 'tail -n 80 /root/.opencode/serve.log 2>/dev/null || echo "Tidak ada log."',
  ),
  ServiceDef(
    name: 'KopiInLombok API',
    unit: 'kopiinlombok-api.service',
    description: 'Express API + webhook • 127.0.0.1:8787',
    iconKey: 'code',
  ),
  ServiceDef(
    name: 'Nginx',
    unit: 'nginx',
    description: 'Web server & reverse proxy',
    iconKey: 'globe',
  ),
  ServiceDef(
    name: 'PostgreSQL',
    unit: 'postgresql@18-main.service',
    description: 'Database • 127.0.0.1:5432',
    iconKey: 'database',
  ),
  ServiceDef(
    name: 'PHP-FPM',
    unit: 'php8.5-fpm.service',
    description: 'PHP 8.5 FastCGI',
    iconKey: 'server',
  ),
  ServiceDef(
    name: 'SSH',
    unit: 'ssh',
    description: 'Akses terminal server',
    iconKey: 'terminal',
  ),
];

class ChatMessage {
  final bool isUser;
  final String text;
  final DateTime time;
  final String? model;

  const ChatMessage({
    required this.isUser,
    required this.text,
    required this.time,
    this.model,
  });

  Map<String, dynamic> toJson() => {
        'isUser': isUser,
        'text': text,
        'time': time.toIso8601String(),
        'model': model,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        isUser: json['isUser'] as bool? ?? false,
        text: json['text'] as String? ?? '',
        time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        model: json['model'] as String?,
      );
}

class ChatSession {
  final String id;
  final String title;
  final String modelKey;
  final String? remoteId;
  final DateTime updated;
  final List<ChatMessage> messages;

  /// Preset system prompt: default, sysadmin, short, steps.
  final String preset;

  /// Kedalaman penalaran yang dipilih user: low, medium, high.
  final String effort;

  /// Mode asisten usul perintah SSH (AI Command Copilot).
  final bool copilot;

  const ChatSession({
    required this.id,
    required this.title,
    required this.modelKey,
    required this.updated,
    this.remoteId,
    this.messages = const [],
    this.preset = 'default',
    this.effort = 'medium',
    this.copilot = false,
  });

  ChatSession copyWith({
    String? title,
    String? modelKey,
    String? remoteId,
    DateTime? updated,
    List<ChatMessage>? messages,
    String? preset,
    String? effort,
    bool? copilot,
  }) =>
      ChatSession(
        id: id,
        title: title ?? this.title,
        modelKey: modelKey ?? this.modelKey,
        remoteId: remoteId ?? this.remoteId,
        updated: updated ?? this.updated,
        messages: messages ?? this.messages,
        preset: preset ?? this.preset,
        effort: effort ?? this.effort,
        copilot: copilot ?? this.copilot,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'modelKey': modelKey,
        'remoteId': remoteId,
        'updated': updated.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'preset': preset,
        'effort': effort,
        'copilot': copilot,
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
        id: json['id'] as String? ?? '${DateTime.now().millisecondsSinceEpoch}',
        title: json['title'] as String? ?? 'Percakapan',
        modelKey: json['modelKey'] as String? ?? '',
        remoteId: json['remoteId'] as String?,
        updated: DateTime.tryParse(json['updated'] as String? ?? '') ??
            DateTime.now(),
        messages: (json['messages'] as List<dynamic>? ?? [])
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
        preset: json['preset'] as String? ?? 'default',
        effort: json['effort'] as String? ?? 'medium',
        copilot: json['copilot'] as bool? ?? false,
      );
}

class HealthPoint {
  final DateTime time;
  final double cpu;
  final double mem;
  final double disk;

  const HealthPoint({
    required this.time,
    required this.cpu,
    required this.mem,
    required this.disk,
  });

  Map<String, dynamic> toJson() => {
        't': time.millisecondsSinceEpoch,
        'cpu': cpu,
        'mem': mem,
        'disk': disk,
      };

  factory HealthPoint.fromJson(Map<String, dynamic> json) => HealthPoint(
        time: DateTime.fromMillisecondsSinceEpoch(
            (json['t'] as num?)?.toInt() ?? 0),
        cpu: (json['cpu'] as num?)?.toDouble() ?? 0,
        mem: (json['mem'] as num?)?.toDouble() ?? 0,
        disk: (json['disk'] as num?)?.toDouble() ?? 0,
      );
}

class ServerSnapshot {
  final ServerProfile profile;
  final ServerMetrics? metrics;
  final String? error;
  final DateTime time;

  const ServerSnapshot({
    required this.profile,
    this.metrics,
    this.error,
    required this.time,
  });

  bool get online => metrics != null && error == null;
}

class AlertItem {
  final String title;
  final String body;
  final DateTime time;
  final String? server;

  /// Jenis alert: service, metrics, disk, ssl, test, general.
  /// Dipakai untuk memilih aksi cepat di riwayat notifikasi.
  final String kind;

  /// Unit systemd yang bisa di-restart langsung dari alert layanan.
  final String? unit;

  const AlertItem({
    required this.title,
    required this.body,
    required this.time,
    this.server,
    this.kind = 'general',
    this.unit,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'time': time.toIso8601String(),
        'server': server,
        'kind': kind,
        'unit': unit,
      };

  factory AlertItem.fromJson(Map<String, dynamic> json) => AlertItem(
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        server: json['server'] as String?,
        kind: json['kind'] as String? ?? 'general',
        unit: json['unit'] as String?,
      );
}

/// Aksi yang dipilih dari tombol notifikasi atau riwayat alert.
class NotificationActionIntent {
  final String action;
  final String? unit;
  final String? server;
  final String? title;
  final String? body;

  /// Jenis alert: service, disk, ssl, cpu, memory, test, general.
  final String? kind;

  /// Kunci snooze yang dipakai AppState (`service:nginx`, `disk`, dst).
  final String? snoozeKey;

  const NotificationActionIntent({
    required this.action,
    this.unit,
    this.server,
    this.title,
    this.body,
    this.kind,
    this.snoozeKey,
  });
}

const defaultWebApps = <WebAppDef>[
  WebAppDef(
    name: 'OpenCode AI',
    description: 'UI agent coding (tunnel SSH)',
    iconKey: 'bot',
    url: '',
    remoteHost: '127.0.0.1',
    remotePort: 49374,
  ),
  WebAppDef(
    name: 'KopiInLombok',
    description: 'Direktori coffee shop Mataram',
    iconKey: 'globe',
    url: 'https://kopiinlombok.my.id',
  ),
  WebAppDef(
    name: 'ArlDumpsDev',
    description: 'Site arldumpsdev.com',
    iconKey: 'code',
    url: 'https://arldumpsdev.com',
  ),
  WebAppDef(
    name: 'Bimbel Ruang Tumbuh',
    description: 'bimbelruangtumbuh.my.id (PHP)',
    iconKey: 'sparkles',
    url: 'https://bimbelruangtumbuh.my.id',
  ),
];
