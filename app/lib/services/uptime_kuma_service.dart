import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'ssh_service.dart';

enum KumaStatus { up, down, pending, maintenance, unknown }

enum KumaUnavailableReason {
  permissionDenied,
  notFound,
  noStatusPage,
  serviceStopped,
  parseError,
}

class KumaMonitor {
  final int id;
  final String name;
  final String type;
  final KumaStatus status;
  final int? pingMs;
  final double? uptime24h;
  final String message;

  const KumaMonitor({
    required this.id,
    required this.name,
    required this.type,
    required this.status,
    this.pingMs,
    this.uptime24h,
    this.message = '',
  });
}

class KumaSnapshot {
  final List<KumaMonitor> monitors;
  final String source;
  final String serviceState;
  final KumaUnavailableReason? unavailableReason;
  final String? dbPath;
  final DateTime fetchedAt;

  const KumaSnapshot({
    required this.monitors,
    required this.source,
    this.serviceState = 'unknown',
    this.unavailableReason,
    this.dbPath,
    required this.fetchedAt,
  });

  int get upCount => monitors.where((m) => m.status == KumaStatus.up).length;
  int get downCount => monitors.where((m) => m.status == KumaStatus.down).length;
  bool get hasMonitors => monitors.isNotEmpty;
}

/// Mengambil ringkasan monitor Uptime Kuma secara read-only lewat SSH:
/// 1) Query read-only ke SQLite `/srv/uptime-kuma/data/kuma.db` (python3 / sqlite3)
/// 2) Fallback ke Status Page API lokal (`http://127.0.0.1:3001`) bila DB tidak bisa dibaca user SSH.
class UptimeKumaService {
  final SshService _ssh;

  UptimeKumaService(this._ssh);

  static const _fetchCommand = r'''
SVC=$(systemctl is-active uptime-kuma.service 2>/dev/null || echo unknown)
echo "KUMA_SVC:$SVC"

DB=""
for p in /srv/uptime-kuma/data/kuma.db /opt/uptime-kuma/data/kuma.db "$HOME/uptime-kuma/data/kuma.db"; do
  if [ -e "$p" ]; then
    DB="$p"
    break
  fi
done

if [ -n "$DB" ]; then
  echo "KUMA_DB_PATH:$DB"
  if [ -r "$DB" ]; then
    if command -v python3 >/dev/null 2>&1; then
      python3 - "$DB" <<'PY' 2>/dev/null && exit 0
import json, sqlite3, sys
db = sys.argv[1]
conn = None
for uri in (f"file:{db}?mode=ro", f"file:{db}?mode=ro&immutable=1"):
    try:
        conn = sqlite3.connect(uri, uri=True, timeout=3)
        conn.execute("SELECT 1 FROM monitor LIMIT 1").fetchone()
        break
    except Exception:
        if conn is not None:
            conn.close()
        conn = None
if conn is None:
    sys.exit(1)
cur = conn.cursor()
rows = cur.execute(
    "SELECT id, name, type FROM monitor WHERE active = 1 ORDER BY id ASC"
).fetchall()
monitors = []
for mid, name, mtype in rows:
    hb = cur.execute(
        "SELECT status, ping, msg FROM heartbeat WHERE monitor_id = ? ORDER BY id DESC LIMIT 1",
        (mid,),
    ).fetchone()
    status = hb[0] if hb else None
    ping = hb[1] if hb else None
    msg = (hb[2] or "") if hb else ""
    tot, up = cur.execute(
        "SELECT COUNT(*), COALESCE(SUM(CASE WHEN status = 1 THEN 1 ELSE 0 END), 0) "
        "FROM heartbeat WHERE monitor_id = ? AND time >= datetime('now', '-24 hours')",
        (mid,),
    ).fetchone()
    if not tot:
        tot, up = cur.execute(
            "SELECT COUNT(*), COALESCE(SUM(CASE WHEN status = 1 THEN 1 ELSE 0 END), 0) "
            "FROM (SELECT status FROM heartbeat WHERE monitor_id = ? ORDER BY id DESC LIMIT 100)",
            (mid,),
        ).fetchone()
    uptime = round((up * 100.0) / tot, 2) if tot else None
    monitors.append({
        "id": mid,
        "name": name or f"Monitor #{mid}",
        "type": mtype or "",
        "status": status,
        "ping": ping,
        "uptime24h": uptime,
        "msg": msg,
    })
conn.close()
print("KUMA_SQLITE_JSON:" + json.dumps({"monitors": monitors}, ensure_ascii=False))
PY
    fi
    if command -v sqlite3 >/dev/null 2>&1; then
      OUT=$(sqlite3 -readonly -separator $'\x1f' "$DB" "
        SELECT
          m.id,
          COALESCE(m.name, ''),
          COALESCE(m.type, ''),
          COALESCE((SELECT h.status FROM heartbeat h WHERE h.monitor_id = m.id ORDER BY h.id DESC LIMIT 1), -1),
          COALESCE((SELECT h.ping FROM heartbeat h WHERE h.monitor_id = m.id ORDER BY h.id DESC LIMIT 1), ''),
          COALESCE((
            SELECT ROUND(SUM(CASE WHEN h2.status = 1 THEN 100.0 ELSE 0.0 END) / COUNT(*), 2)
            FROM heartbeat h2
            WHERE h2.monitor_id = m.id AND h2.time >= datetime('now', '-24 hours')
          ), ''),
          COALESCE((SELECT REPLACE(REPLACE(h.msg, char(10), ' '), char(13), ' ') FROM heartbeat h WHERE h.monitor_id = m.id ORDER BY h.id DESC LIMIT 1), '')
        FROM monitor m
        WHERE m.active = 1
        ORDER BY m.id ASC;
      " 2>/dev/null)
      if [ $? -eq 0 ]; then
        echo "__KUMA_TSV_START__"
        printf "%s\n" "$OUT"
        echo "__KUMA_TSV_END__"
        exit 0
      fi
    fi
    echo "KUMA_DB_STATE:read_error"
  else
    echo "KUMA_DB_STATE:permission_denied"
  fi
else
  echo "KUMA_DB_STATE:not_found"
fi

if command -v curl >/dev/null 2>&1; then
  ENTRY=$(curl -fsS --max-time 4 http://127.0.0.1:3001/api/entry-page 2>/dev/null || true)
  SLUG=$(printf "%s" "$ENTRY" | sed -n 's/.*"entryPage"[[:space:]]*:[[:space:]]*"statusPage-\([^"]*\)".*/\1/p')
  if [ -n "$SLUG" ]; then
    echo "__KUMA_SP_CFG__"
    curl -fsS --max-time 4 "http://127.0.0.1:3001/api/status-page/$SLUG" 2>/dev/null || true
    echo ""
    echo "__KUMA_SP_HB__"
    curl -fsS --max-time 4 "http://127.0.0.1:3001/api/status-page/heartbeat/$SLUG" 2>/dev/null || true
    echo ""
    echo "__KUMA_SP_END__"
  fi
fi
''';

  Future<KumaSnapshot> fetch() async {
    final raw = await _ssh.run(_fetchCommand);
    return parseOutput(raw);
  }

  @visibleForTesting
  static KumaSnapshot parseOutput(String raw, {DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    final serviceState = _lineValue(raw, 'KUMA_SVC:') ?? 'unknown';
    final dbPath = _lineValue(raw, 'KUMA_DB_PATH:');
    final dbState = _lineValue(raw, 'KUMA_DB_STATE:');

    final jsonLine = _lineValue(raw, 'KUMA_SQLITE_JSON:');
    if (jsonLine != null) {
      try {
        final decoded = jsonDecode(jsonLine) as Map<String, dynamic>;
        final list = (decoded['monitors'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_monitorFromSqliteJson)
            .toList();
        return KumaSnapshot(
          monitors: list,
          source: 'sqlite',
          serviceState: serviceState,
          dbPath: dbPath,
          fetchedAt: timestamp,
        );
      } catch (_) {
        return KumaSnapshot(
          monitors: const [],
          source: 'unavailable',
          serviceState: serviceState,
          unavailableReason: KumaUnavailableReason.parseError,
          dbPath: dbPath,
          fetchedAt: timestamp,
        );
      }
    }

    final tsvBlock = _between(raw, '__KUMA_TSV_START__', '__KUMA_TSV_END__');
    if (tsvBlock != null) {
      final monitors = <KumaMonitor>[];
      for (final line in tsvBlock.split('\n')) {
        if (line.trim().isEmpty) continue;
        final parts = line.split('\x1f');
        if (parts.length < 4) continue;
        final id = int.tryParse(parts[0].trim()) ?? 0;
        final name = parts[1].trim();
        final type = parts[2].trim();
        final statusCode = int.tryParse(parts[3].trim());
        final ping =
            parts.length > 4 ? double.tryParse(parts[4].trim())?.round() : null;
        final uptime =
            parts.length > 5 ? double.tryParse(parts[5].trim()) : null;
        final msg = parts.length > 6 ? parts[6].trim() : '';
        monitors.add(KumaMonitor(
          id: id,
          name: name.isEmpty ? 'Monitor #$id' : name,
          type: type,
          status: _statusFromCode(statusCode),
          pingMs: ping,
          uptime24h: uptime?.clamp(0, 100).toDouble(),
          message: msg,
        ));
      }
      return KumaSnapshot(
        monitors: monitors,
        source: 'sqlite',
        serviceState: serviceState,
        dbPath: dbPath,
        fetchedAt: timestamp,
      );
    }

    final spCfg = _between(raw, '__KUMA_SP_CFG__', '__KUMA_SP_HB__');
    final spHb = _between(raw, '__KUMA_SP_HB__', '__KUMA_SP_END__');
    if (spCfg != null && spCfg.isNotEmpty && spHb != null && spHb.isNotEmpty) {
      try {
        final monitors = _parseStatusPage(spCfg, spHb);
        return KumaSnapshot(
          monitors: monitors,
          source: 'status_page',
          serviceState: serviceState,
          dbPath: dbPath,
          fetchedAt: timestamp,
        );
      } catch (_) {
        // Jatuh ke unavailable di bawah bila respons status page rusak.
      }
    }

    final reason = switch (dbState) {
      'permission_denied' => KumaUnavailableReason.permissionDenied,
      'not_found' when serviceState == 'active' =>
        KumaUnavailableReason.noStatusPage,
      'not_found' => KumaUnavailableReason.notFound,
      _ => serviceState != 'active' && serviceState != 'unknown'
          ? KumaUnavailableReason.serviceStopped
          : KumaUnavailableReason.noStatusPage,
    };

    return KumaSnapshot(
      monitors: const [],
      source: 'unavailable',
      serviceState: serviceState,
      unavailableReason: reason,
      dbPath: dbPath,
      fetchedAt: timestamp,
    );
  }

  static KumaMonitor _monitorFromSqliteJson(Map<String, dynamic> map) {
    final id = (map['id'] as num?)?.toInt() ?? 0;
    final name = (map['name'] as String?)?.trim() ?? '';
    final type = (map['type'] as String?)?.trim() ?? '';
    final statusCode = (map['status'] as num?)?.toInt();
    final ping = (map['ping'] as num?)?.round();
    final uptime = (map['uptime24h'] as num?)?.toDouble();
    final msg = (map['msg'] as String?)?.trim() ?? '';
    return KumaMonitor(
      id: id,
      name: name.isEmpty ? 'Monitor #$id' : name,
      type: type,
      status: _statusFromCode(statusCode),
      pingMs: ping,
      uptime24h: uptime?.clamp(0, 100).toDouble(),
      message: msg,
    );
  }

  static List<KumaMonitor> _parseStatusPage(
    String configRaw,
    String heartbeatRaw,
  ) {
    final cfg = jsonDecode(configRaw) as Map<String, dynamic>;
    final hb = jsonDecode(heartbeatRaw) as Map<String, dynamic>;
    final heartbeatList = hb['heartbeatList'] as Map<String, dynamic>? ?? {};
    final uptimeList = hb['uptimeList'] as Map<String, dynamic>? ?? {};
    final groups = cfg['publicGroupList'] as List<dynamic>? ?? const [];

    final seen = <int>{};
    final result = <KumaMonitor>[];
    for (final group in groups.whereType<Map<String, dynamic>>()) {
      final list = group['monitorList'] as List<dynamic>? ?? const [];
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final id = (item['id'] as num?)?.toInt();
        if (id == null || !seen.add(id)) continue;
        final name = (item['name'] as String?)?.trim() ?? 'Monitor #$id';
        final type = (item['type'] as String?)?.trim() ?? '';
        final beats = heartbeatList['$id'] as List<dynamic>? ?? const [];
        final last = beats.isNotEmpty && beats.last is Map<String, dynamic>
            ? beats.last as Map<String, dynamic>
            : null;
        final statusCode = (last?['status'] as num?)?.toInt();
        final ping = (last?['ping'] as num?)?.round();
        final msg = (last?['msg'] as String?)?.trim() ?? '';
        final ratio = (uptimeList['${id}_24'] as num?)?.toDouble();
        result.add(KumaMonitor(
          id: id,
          name: name,
          type: type,
          status: _statusFromCode(statusCode),
          pingMs: ping,
          uptime24h: ratio != null ? (ratio * 100).clamp(0, 100).toDouble() : null,
          message: msg,
        ));
      }
    }
    return result;
  }

  static KumaStatus _statusFromCode(int? code) => switch (code) {
        1 => KumaStatus.up,
        0 => KumaStatus.down,
        2 => KumaStatus.pending,
        3 => KumaStatus.maintenance,
        _ => KumaStatus.unknown,
      };

  static String? _lineValue(String raw, String prefix) {
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith(prefix)) {
        return trimmed.substring(prefix.length).trim();
      }
    }
    return null;
  }

  static String? _between(String raw, String start, String end) {
    final a = raw.indexOf(start);
    if (a < 0) return null;
    final from = a + start.length;
    final b = raw.indexOf(end, from);
    if (b < 0) return null;
    return raw.substring(from, b).trim();
  }
}

