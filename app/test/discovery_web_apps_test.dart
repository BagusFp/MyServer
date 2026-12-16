import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/data/models.dart';
import 'package:serversaku/services/discovery_service.dart';

void main() {
  group('DiscoveryService.parseWebApps', () {
    const ports = '''
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
tcp   LISTEN 0      511        127.0.0.1:3000      0.0.0.0:*    users:(("node",pid=1,fd=1))
tcp   LISTEN 0      511           0.0.0.0:8080      0.0.0.0:*    users:(("docker-proxy",pid=2,fd=1))
tcp   LISTEN 0      4096         127.0.0.1:5432      0.0.0.0:*    users:(("postgres",pid=3,fd=1))
tcp   LISTEN 0      4096         127.0.0.1:9000      0.0.0.0:*
tcp   LISTEN 0      128             [::]:3001         [::]:*      users:(("next-server",pid=4,fd=1))
''';

    const domains = '''
apache:app.example.com
certbot:app.example.com
certbot:www.example.com
nginx:www.example.com
nginx:*.wild.example.com
nginx:_
nginx:localhost
nginx:not-a-domain
nginx:1.2.3.4
certbot:mail.example.com
cloudflared:tunnel.example.com
''';

    final apps = DiscoveryService.parseWebApps(ports, domains);

    WebAppDef byUrl(String url) => apps.firstWhere((a) => a.url == url);

    test('menggabungkan domain dari semua sumber dengan prioritas terbaik', () {
      expect(byUrl('https://app.example.com').sourceKey, 'apache');
      expect(byUrl('https://www.example.com').sourceKey, 'nginx');
      expect(byUrl('https://mail.example.com').sourceKey, 'certbot');
      expect(byUrl('https://tunnel.example.com').sourceKey, 'cloudflared');
    });

    test('menormalkan wildcard dan mengabaikan entri tidak valid', () {
      expect(byUrl('https://wild.example.com').sourceKey, 'nginx');
      expect(apps.any((a) => a.url.contains('localhost')), isFalse);
      expect(apps.any((a) => a.url.contains('1.2.3.4')), isFalse);
      expect(apps.any((a) => a.url.contains('not-a-domain')), isFalse);
      expect(apps.any((a) => a.url.contains('_')), isFalse);
    });

    test('membaca kolom address ss dengan benar dan melewati port infra', () {
      final portsFound =
          apps.where((a) => a.remotePort != null).map((a) => a.remotePort).toSet();
      expect(portsFound, containsAll(<int>{3000, 8080, 3001, 9000}));
      expect(portsFound, isNot(contains(5432)));
      expect(portsFound, isNot(contains(631)));
    });

    test('aplikasi port memakai tunnel ke 127.0.0.1', () {
      final node = apps.firstWhere((a) => a.remotePort == 3000);
      expect(node.remoteHost, '127.0.0.1');
      expect(node.sourceKey, 'port');
      expect(node.isTunneled, isTrue);
    });

    test('memprioritaskan HTTPS Tailscale Serve dan melewati port ephemeral/duplikat', () {
      const tsServe = '''
{
  "Web": {
    "bfp.tail81f624.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:80" } }
    },
    "bfp.tail81f624.ts.net:8443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:3001" } }
    },
    "bfp.tail81f624.ts.net:9443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:20128" } }
    }
  }
}
''';
      const homelabPorts = '''
tcp   LISTEN 0      511        0.0.0.0:3001        0.0.0.0:*    users:(("node",pid=1,fd=1))
tcp   LISTEN 0      511        0.0.0.0:20128       0.0.0.0:*    users:(("node",pid=2,fd=1))
tcp   LISTEN 0      128      127.0.0.1:51257       0.0.0.0:*    users:(("hermes",pid=3,fd=1))
''';
      final discovered = DiscoveryService.parseWebApps(
        homelabPorts,
        '',
        tailscaleServeRaw: tsServe,
      );

      final kuma = discovered.firstWhere(
        (a) => a.url == 'https://bfp.tail81f624.ts.net:8443',
      );
      expect(kuma.name, 'Uptime Kuma');
      expect(kuma.sourceKey, 'tailscale');
      expect(kuma.isTunneled, isFalse);

      final router = discovered.firstWhere(
        (a) => a.url == 'https://bfp.tail81f624.ts.net:9443',
      );
      expect(router.name, '9Router');
      expect(router.sourceKey, 'tailscale');
      expect(router.isTunneled, isFalse);

      expect(
        discovered.any((a) => a.url == 'https://bfp.tail81f624.ts.net'),
        isTrue,
      );
      // Port 3001 & 20128 tidak diduplikasi sebagai tunnel; port 51257 dilewati.
      expect(discovered.any((a) => a.remotePort == 3001), isFalse);
      expect(discovered.any((a) => a.remotePort == 20128), isFalse);
      expect(discovered.any((a) => a.remotePort == 51257), isFalse);
    });
  });
}
