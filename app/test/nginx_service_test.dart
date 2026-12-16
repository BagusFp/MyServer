import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/services/database_service.dart';
import 'package:serversaku/services/nginx_service.dart';

void main() {
  group('NginxService.parseSites', () {
    test('membaca vhost proxy yang aktif beserta domain dan port', () {
      const output = '''
__SAKU_FILE__|1|/etc/nginx/sites-available/app
    listen 80;
    listen [::]:443 ssl;
    server_name app.example.com www.app.example.com;
    proxy_pass http://127.0.0.1:3000;
__SAKU_END__
''';
      final sites = NginxService.parseSites(output);
      expect(sites, hasLength(1));
      final site = sites.single;
      expect(site.name, 'app');
      expect(site.enabled, isTrue);
      expect(site.managed, isTrue);
      expect(site.isProxy, isTrue);
      expect(site.proxyTarget, 'http://127.0.0.1:3000');
      expect(site.displayName, 'app.example.com');
      expect(site.domains, contains('www.app.example.com'));
      expect(site.ports, containsAll([80, 443]));
    });

    test('menandai conf.d nonaktif dan root statis', () {
      const output = '''
__SAKU_FILE__|0|/etc/nginx/conf.d/site.conf.disabled
    server_name site.test;
    root /var/www/site;
__SAKU_END__
''';
      final site = NginxService.parseSites(output).single;
      expect(site.name, 'site');
      expect(site.enabled, isFalse);
      expect(site.isProxy, isFalse);
      expect(site.root, '/var/www/site');
      expect(site.managed, isTrue);
    });

    test('menandai vhost panel sebagai tidak terkelola', () {
      const output = '''
__SAKU_FILE__|1|/www/server/panel/vhost/nginx/panel.conf
    server_name panel.test;
    proxy_pass http://127.0.0.1:8888;
__SAKU_END__
''';
      final site = NginxService.parseSites(output).single;
      expect(site.managed, isFalse);
      expect(site.enabled, isTrue);
    });

    test('mengurutkan vhost aktif lebih dulu', () {
      const output = '''
__SAKU_FILE__|0|/etc/nginx/sites-available/off
    server_name off.test;
__SAKU_END__
__SAKU_FILE__|1|/etc/nginx/sites-available/on
    server_name on.test;
__SAKU_END__
''';
      final sites = NginxService.parseSites(output);
      expect(sites.map((site) => site.name), ['on', 'off']);
    });

    test('mengabaikan baris kosong dan output tanpa penanda', () {
      expect(NginxService.parseSites(''), isEmpty);
      expect(NginxService.parseSites('server_name ignored.test;'), isEmpty);
    });
  });

  group('NginxService validasi', () {
    test('menerima domain dan upstream yang wajar', () {
      expect(NginxService.isValidDomain('app.example.com'), isTrue);
      expect(NginxService.isValidUpstream('127.0.0.1:3000'), isTrue);
      expect(NginxService.isValidUpstream('http://localhost:8080/api'), isTrue);
    });

    test('menolak domain dan upstream yang tidak valid', () {
      expect(NginxService.isValidDomain('not a domain'), isFalse);
      expect(NginxService.isValidUpstream('127.0.0.1:99999'), isFalse);
      expect(NginxService.isValidUpstream('bad host'), isFalse);
    });
  });

  group('DbQueryResult.parse', () {
    test('membaca tabel tab-separated', () {
      final result = DbQueryResult.parse('id\tname\n1\tbudi\n2\tsari');
      expect(result.columns, ['id', 'name']);
      expect(result.rows, [
        ['1', 'budi'],
        ['2', 'sari'],
      ]);
      expect(result.isEmpty, isFalse);
    });

    test('menyimpan output tanpa kolom sebagai pesan', () {
      final result = DbQueryResult.parse('Query OK, 1 row affected');
      expect(result.columns, isEmpty);
      expect(result.message, contains('Query OK'));
    });

    test('mengembalikan hasil kosong untuk output kosong', () {
      expect(DbQueryResult.parse('  \n ').isEmpty, isTrue);
    });
  });
}
