import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/core/l10n.dart';
import 'package:serversaku/services/app_control_service.dart';
import 'package:serversaku/services/app_store_service.dart';
import 'package:serversaku/services/backup_service.dart';
import 'package:serversaku/services/push_alert_service.dart';
import 'package:serversaku/services/ssl_auto_service.dart';

void main() {
  group('Backup Center', () {
    test('parse snapshot restic dan urutkan terbaru', () {
      const raw = '''
[
  {"id":"abc123","short_id":"abc123","time":"2026-01-01T02:30:00Z",
   "paths":["/var/www"],"hostname":"vps"},
  {"id":"def456","short_id":"def456","time":"2026-03-01T02:30:00Z",
   "paths":["/etc/nginx","/home"],"hostname":"vps"}
]
''';
      final snapshots = BackupService.parseSnapshots(raw);
      expect(snapshots, hasLength(2));
      expect(snapshots.first.id, 'def456');
      expect(snapshots.first.paths, ['/etc/nginx', '/home']);
      expect(snapshots.last.dateLabel, contains('2026-01-01'));
    });

    test('JSON rusak tidak melempar', () {
      expect(BackupService.parseSnapshots('bukan json'), isEmpty);
      expect(BackupService.parseSnapshots(''), isEmpty);
    });

    test('env restic tidak membocorkan baris tambahan', () {
      const config = BackupConfig(
        repo: '/var/backups/saku',
        paths: '/var/www /etc/nginx',
      );
      final env = BackupService.buildEnv(config, 'rahasia');
      expect(env, contains('RESTIC_REPOSITORY=/var/backups/saku'));
      expect(env, contains('RESTIC_PASSWORD=rahasia'));
      expect(env.trim().split('\n'), hasLength(2));
    });

    test('cron memakai jadwal dan path yang benar', () {
      const config = BackupConfig(
        repo: '/var/backups/saku',
        paths: '/var/www /etc/nginx',
        hour: 3,
        minute: 5,
      );
      final cron = BackupService.buildCron(config);
      expect(cron, contains('5 3 * * * root'));
      expect(cron, contains('restic backup /var/www /etc/nginx'));
      expect(cron, contains('/var/log/serversaku-backup.log'));
    });
  });

  group('SSL Automation', () {
    test('parse server_name dan buang entri internal', () {
      const raw = '''
example.com www.example.com;
 *.example.org;
_;
localhost;
# komentar;
''';
      final domains = SslAutoService.parseDomains(raw);
      expect(domains, contains('example.com'));
      expect(domains, contains('www.example.com'));
      expect(domains, contains('example.org'));
      expect(domains, isNot(contains('localhost')));
      expect(domains, isNot(contains('_')));
    });

    test('parse sertifikat certbot beserta domain', () {
      const raw = '''
Saving debug log to /var/log/letsencrypt/letsencrypt.log

  Certificate Name: example.com
    Serial Number: 123
    Domains: example.com www.example.com
    Expiry Date: 2026-06-01 12:00:00+00:00 (VALID: 80 days)
    Certificate Path: /etc/letsencrypt/live/example.com/fullchain.pem

  Certificate Name: api.example.org
    Domains: api.example.org
    Expiry Date: 2026-05-01 08:00:00+00:00 (VALID: 40 days)
    Certificate Path: /etc/letsencrypt/live/api.example.org/fullchain.pem
''';
      final certs = SslAutoService.parseCertificates(raw);
      expect(certs, hasLength(2));
      expect(certs.first.name, 'example.com');
      expect(certs.first.domains, contains('www.example.com'));
      expect(certs.first.expiryLabel, startsWith('2026-06-01'));
    });
  });

  group('App Control Center', () {
    test('semua aplikasi katalog punya kontrol default', () {
      for (final app in AppStoreService.catalog) {
        final control = AppControlService.controlFor(app);
        expect(control.appId, app.id);
      }
    });

    test('parse status service dan versi', () {
      final nginx = AppStoreService.catalog.firstWhere((a) => a.id == 'nginx');
      final control = AppControlService.controlFor(nginx);
      const output = '''
I:1
V:nginx version: nginx/1.24.0
UNIT:nginx.service
S:ActiveState=active
S:SubState=running
S:MainPID=4242
S:ActiveEnterTimestamp=Sun 2026-01-01 10:00:00 UTC
S:MemoryCurrent=10485760
C:1
P:tcp LISTEN 0 511 0.0.0.0:80 users:(("nginx",pid=1))
''';
      final runtime = AppControlService.parseRuntime(nginx, control, output);
      expect(runtime.installed, isTrue);
      expect(runtime.version, contains('1.24.0'));
      expect(runtime.unit, 'nginx.service');
      expect(runtime.services, hasLength(1));
      expect(runtime.services.first.active, isTrue);
      expect(runtime.services.first.memoryLabel, '10 MB');
      expect(runtime.configExists, isTrue);
      expect(runtime.ports.single, contains(':80'));
    });

  });

  group('Push alert', () {
    test('konfigurasi per kanal dan roundtrip JSON', () {
      const ntfy = PushConfig(
        enabled: true,
        channel: 'ntfy',
        ntfy: 'https://ntfy.sh/saku',
      );
      expect(ntfy.configured, isTrue);
      final restored = PushConfig.fromJson(ntfy.toJson());
      expect(restored.channel, 'ntfy');
      expect(restored.ntfy, ntfy.ntfy);
      expect(restored.enabled, isTrue);

      expect(
        const PushConfig(channel: 'telegram').configured,
        isFalse,
      );
      expect(
        const PushConfig(
          channel: 'telegram',
          telegramToken: 'token',
          telegramChat: '42',
        ).configured,
        isTrue,
      );
      expect(const PushConfig(channel: 'webhook').configured, isFalse);
    });
  });

  group('Terjemahan baru', () {
    test('kunci UI baru tersedia di ID dan EN', () {
      const keys = [
        'store.manage',
        'agent.chooseTitle',
        'hermes.install',
        'backup.title',
        'sslauto.title',
        'push.title',
        'settings.group.ai',
      ];
      for (final key in keys) {
        L10n.current = AppLanguage.id;
        final id = L10n.t(key);
        L10n.current = AppLanguage.en;
        final en = L10n.t(key);
        expect(id, isNot(key));
        expect(en, isNot(key));
      }
      L10n.current = AppLanguage.id;
    });
  });
}
