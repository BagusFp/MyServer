import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/core/theme.dart';
import 'package:serversaku/services/uptime_kuma_service.dart';

void main() {
  group('UptimeKumaService.parseOutput', () {
    test('parses sqlite JSON payload with UP/DOWN/PENDING/MAINTENANCE', () {
      const raw = '''
KUMA_SVC:active
KUMA_DB_PATH:/srv/uptime-kuma/data/kuma.db
KUMA_SQLITE_JSON:{"monitors":[{"id":1,"name":"Nextcloud","type":"http","status":1,"ping":18.4,"uptime24h":99.85,"msg":"200 - OK"},{"id":2,"name":"9Router","type":"http","status":0,"ping":null,"uptime24h":82.5,"msg":"Connection refused"},{"id":3,"name":"Tailscale","type":"ping","status":2,"ping":4,"uptime24h":100,"msg":""},{"id":4,"name":"Maintenance","type":"http","status":3,"ping":null,"uptime24h":100,"msg":""}]}
''';
      final snap = UptimeKumaService.parseOutput(raw);
      expect(snap.source, 'sqlite');
      expect(snap.serviceState, 'active');
      expect(snap.monitors, hasLength(4));
      expect(snap.upCount, 1);
      expect(snap.downCount, 1);

      expect(snap.monitors[0].name, 'Nextcloud');
      expect(snap.monitors[0].status, KumaStatus.up);
      expect(snap.monitors[0].pingMs, 18);
      expect(snap.monitors[0].uptime24h, 99.85);

      expect(snap.monitors[1].status, KumaStatus.down);
      expect(snap.monitors[1].pingMs, isNull);
      expect(snap.monitors[2].status, KumaStatus.pending);
      expect(snap.monitors[3].status, KumaStatus.maintenance);
    });

    test('parses sqlite3 TSV fallback payload', () {
      const raw = 'KUMA_SVC:active\n'
          'KUMA_DB_PATH:/srv/uptime-kuma/data/kuma.db\n'
          '__KUMA_TSV_START__\n'
          '1\x1fNextcloud\x1fhttp\x1f1\x1f12\x1f99.5\x1fOK\n'
          '__KUMA_TSV_END__\n';
      final snap = UptimeKumaService.parseOutput(raw);
      expect(snap.source, 'sqlite');
      expect(snap.monitors, hasLength(1));
      expect(snap.monitors.first.name, 'Nextcloud');
      expect(snap.monitors.first.status, KumaStatus.up);
      expect(snap.monitors.first.pingMs, 12);
      expect(snap.monitors.first.uptime24h, 99.5);
    });

    test('parses local status page fallback payload', () {
      const raw = '''
KUMA_SVC:active
KUMA_DB_PATH:/srv/uptime-kuma/data/kuma.db
KUMA_DB_STATE:permission_denied
__KUMA_SP_CFG__
{"publicGroupList":[{"name":"Homelab","monitorList":[{"id":7,"name":"9Router","type":"http"}]}]}
__KUMA_SP_HB__
{"heartbeatList":{"7":[{"status":1,"ping":9,"msg":"200 OK"}]},"uptimeList":{"7_24":0.999}}
__KUMA_SP_END__
''';
      final snap = UptimeKumaService.parseOutput(raw);
      expect(snap.source, 'status_page');
      expect(snap.monitors, hasLength(1));
      expect(snap.monitors.first.name, '9Router');
      expect(snap.monitors.first.status, KumaStatus.up);
      expect(snap.monitors.first.pingMs, 9);
      expect(snap.monitors.first.uptime24h, closeTo(99.9, 0.01));
    });

    test('reports permissionDenied when DB is unreadable and no status page', () {
      const raw = '''
KUMA_SVC:active
KUMA_DB_PATH:/srv/uptime-kuma/data/kuma.db
KUMA_DB_STATE:permission_denied
''';
      final snap = UptimeKumaService.parseOutput(raw);
      expect(snap.source, 'unavailable');
      expect(snap.unavailableReason, KumaUnavailableReason.permissionDenied);
      expect(snap.dbPath, '/srv/uptime-kuma/data/kuma.db');
    });
  });

  group('AppThemes.cyberTeal', () {
    test('is registered and used as default preset', () {
      expect(AppThemes.all.first.id, 'cyber_teal');
      expect(AppThemes.byId('cyber_teal'), AppThemes.cyberTeal);
      expect(AppThemes.byId(null), AppThemes.cyberTeal);
      expect(AppThemes.byId('unknown_id'), AppThemes.cyberTeal);
    });
  });
}
