import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import 'ssh_service.dart';

class DiscoveredSetup {
  final List<ServiceDef> services;
  final List<WebAppDef> webApps;
  final String rawSummary;

  const DiscoveredSetup({
    required this.services,
    required this.webApps,
    this.rawSummary = '',
  });
}

/// Memindai VPS apa saja yang berjalan, lalu menyusun daftar layanan & web app.
/// Dipakai supaya APK bisa dipakai untuk VPS lain tanpa hardcode.
class DiscoveryService {
  static const _opencodeStart =
      "pgrep -f 'opencode serve' >/dev/null || nohup /root/.opencode/bin/opencode serve --service >/root/.opencode/serve.log 2>&1 &";
  static const _opencodeStop = "pkill -f 'opencode serve' || true";

  /// Port yang listen di VPS (web app lokal dibuka lewat tunnel SSH).
  static const _portsScan =
      'ss -tulpn 2>/dev/null | grep LISTEN | head -120';

  /// Konfigurasi HTTPS Tailscale Serve agar WebView bisa langsung membuka
  /// URL HTTPS tailnet tanpa tunnel SSH lokal.
  static const _tailscaleServeScan =
      'tailscale serve status --json 2>/dev/null || true';

  /// Kumpulkan domain dari sumber yang umum dipakai VPS/panel:
  /// Nginx (aaPanel, CyberPanel, CloudPanel), Apache, LiteSpeed,
  /// Caddy, dan sertifikat Let's Encrypt.
  static const _domainScan = r'''
{
  nginx -T 2>/dev/null | sed -n 's/^[[:space:]]*server_name[[:space:]]*//p' | sed 's/;$//' | tr ' ' '\n' | sed 's/^/nginx:/'
  grep -RhoE --include='*.conf' '^[[:space:]]*server_name[[:space:]]+[^;]+' /etc/nginx /www/server/panel/vhost/nginx /www/server/nginx/conf /usr/local/nginx/conf 2>/dev/null | sed -E 's/^[[:space:]]*server_name[[:space:]]+//' | tr ' ' '\n' | sed 's/^/nginx:/'
  grep -RhoE '^[[:space:]]*(ServerName|ServerAlias)[[:space:]]+[^[:space:]]+' /etc/apache2/sites-enabled /etc/apache2/conf-enabled /etc/httpd/conf /etc/httpd/conf.d 2>/dev/null | awk '{print "apache:" $2}'
  grep -RhoE '^[[:space:]]*vhDomain[[:space:]]+[^[:space:]]+' /usr/local/lsws/conf 2>/dev/null | awk '{print "litespeed:" $2}'
  grep -RhoE '^[[:space:]]*hostname:[[:space:]]*[^[:space:]]+' /etc/cloudflared ~/.cloudflared 2>/dev/null | awk '{print "cloudflared:" $2}'
  grep -RhoE '^[[:space:]]*domains[[:space:]]*=.*' /etc/letsencrypt/renewal 2>/dev/null | sed -E 's/^[^=]*=[[:space:]]*//' | tr ',' '\n' | tr -d ' ' | sed 's/^/certbot:/'
  awk '/^[[:space:]]*[A-Za-z0-9*][^[:space:]{]*\.[A-Za-z]{2,}.*\{/ {gsub(/,/," "); for (i=1;i<=NF;i++) if ($i ~ /\./) print "caddy:" $i}' /etc/caddy/Caddyfile 2>/dev/null
} 2>/dev/null | grep -v ':$' | sort -u | head -160
''';

  static const _ignoreUnits = {
    'acpid.service', 'apport.service', 'blk-availability.service',
    'chrony.service', 'chronyd.service', 'cloud-config.service',
    'cloud-final.service', 'cloud-init.service', 'cloud-init-local.service',
    'console-setup.service', 'cron.service', 'dbus.service', 'dmesg.service',
    'e2scrub_reap.service', 'finalrd.service', 'fwupd.service', 'getty@tty1.service',
    'gpu-manager.service', 'grub-initrd-fallback.service', 'grub2-common.service',
    'kdump-tools.service', 'keyboard-setup.service', 'lvm2-monitor.service',
    'ModemManager.service', 'multipathd.service', 'netplan-configure.service',
    'networkd-dispatcher.service', 'open-iscsi.service', 'open-vm-tools.service',
    'pollinate.service', 'polkit.service', 'rsyslog.service', 'serial-getty@ttyS0.service',
    'snapd.apparmor.service', 'snapd.autoimport.service', 'snapd.core-fixup.service',
    'snapd.seeded.service', 'snapd.service', 'snapd.system-shutdown.service',
    'ssh.service', 'sshd.service', 'ssl-cert.service', 'sysstat.service',
    'systemd-journald.service', 'systemd-logind.service', 'systemd-networkd.service',
    'systemd-networkd-wait-online.service', 'systemd-pstore.service',
    'systemd-resolved.service', 'systemd-udevd.service', 'tat_agent.service',
    'thermald.service', 'ua-reboot-cmds.service', 'ubuntu-advantage.service',
    'udisks2.service', 'ufw.service', 'unattended-upgrades.service',
    'upower.service', 'user@0.service', 'vgauth.service', 'vmtoolsd.service',
  };

  final SshService _ssh;
  DiscoveryService(this._ssh);

  Future<DiscoveredSetup> discover() async {
    final results = await Future.wait([
      _run('''systemctl list-units --type=service --state=running --no-pager --plain 2>/dev/null | awk '{print \$1}' | grep '\\.service\$' | head -80'''),
      _run(_portsScan),
      _run(_domainScan),
      _run('''ps -eo comm=,args= --sort=-%cpu 2>/dev/null | head -50'''),
      _run(_tailscaleServeScan),
    ]);

    final services = _servicesFromUnits(results[0], results[3]);
    final webApps = _webAppsFromPortsAndDomains(
      results[1],
      results[2],
      tailscaleServeRaw: results[4],
    );

    return DiscoveredSetup(
      services: services,
      webApps: webApps,
      rawSummary: '${services.length} layanan • ${webApps.length} web app',
    );
  }

  /// Pemindaian ringan khusus web app + domain. Dipakai watcher realtime
  /// supaya tidak ikut memindai systemd/proses setiap beberapa detik.
  Future<List<WebAppDef>> discoverWebApps() async {
    final results = await Future.wait([
      _run(_portsScan),
      _run(_domainScan),
      _run(_tailscaleServeScan),
    ]);
    return _webAppsFromPortsAndDomains(
      results[0],
      results[1],
      tailscaleServeRaw: results[2],
    );
  }

  /// Parser murni (tanpa SSH) supaya bisa diuji unit test.
  @visibleForTesting
  static List<WebAppDef> parseWebApps(
    String portsRaw,
    String domainsRaw, {
    String tailscaleServeRaw = '',
  }) =>
      _webAppsFromPortsAndDomains(
        portsRaw,
        domainsRaw,
        tailscaleServeRaw: tailscaleServeRaw,
      );

  Future<String> _run(String command) async {
    try {
      return await _ssh.run(command);
    } catch (_) {
      return '';
    }
  }

  List<ServiceDef> _servicesFromUnits(String unitsRaw, String processesRaw) {
    final result = <ServiceDef>[];
    for (final line in unitsRaw.split('\n')) {
      final unit = line.trim();
      if (unit.isEmpty || _ignoreUnits.contains(unit)) continue;
      final name = _prettyName(unit);
      result.add(ServiceDef(
        name: name,
        unit: unit,
        description: 'Unit systemd',
        iconKey: _iconFor(unit),
      ));
    }

    // Proses yang tidak punya unit systemd (misalnya OpenCode serve).
    if (processesRaw.toLowerCase().contains('opencode')) {
      result.insert(
        0,
        ServiceDef(
          name: 'OpenCode AI',
          unit: 'opencode-process',
          description: 'Proses AI coding',
          iconKey: 'bot',
          checkCommand: "pgrep -f 'opencode serve' >/dev/null && echo active || echo inactive",
          startCommand: _opencodeStart,
          stopCommand: _opencodeStop,
          restartCommand: "$_opencodeStop; sleep 1; $_opencodeStart",
          logCommand: 'tail -n 80 /root/.opencode/serve.log 2>/dev/null || echo "Tidak ada log."',
        ),
      );
    }

    // Potong supaya daftar tidak membengkak di VPS dengan banyak unit.
    return result.take(20).toList();
  }

  /// Port infrastruktur yang tidak perlu tampil sebagai web app.
  static const _skipPorts = {
    22, 25, 53, 80, 110, 143, 443, 465, 587, 993, 995,
    3306, 5432, 6379, 11211, 27017,
  };

  static final _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
  static final _domainRe = RegExp(
    r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$',
  );

  static List<WebAppDef> _webAppsFromPortsAndDomains(
    String portsRaw,
    String domainsRaw, {
    String tailscaleServeRaw = '',
  }) {
    final apps = <WebAppDef>[];
    final seen = <String>{};
    final proxiedLocalPorts = <int>{};

    // Prioritas 1: Tailscale Serve HTTPS (sertifikat valid, tanpa tunnel SSH).
    for (final tsApp in _tailscaleServeApps(tailscaleServeRaw, proxiedLocalPorts)) {
      if (seen.add(tsApp.url)) {
        apps.add(tsApp);
      }
    }

    // Domain → sumber dengan prioritas terbaik (Nginx > panel > certbot).
    final domainSources = <String, String>{};
    for (final raw in domainsRaw.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final colon = line.indexOf(':');
      final source = colon > 0 ? line.substring(0, colon) : 'server';
      var domain =
          (colon > 0 ? line.substring(colon + 1) : line).trim().toLowerCase();
      if (domain.endsWith('.')) {
        domain = domain.substring(0, domain.length - 1);
      }
      if (domain.startsWith('*.')) domain = domain.substring(2);
      if (!_isDomain(domain)) continue;
      final previous = domainSources[domain];
      if (previous == null ||
          _sourcePriority(source) < _sourcePriority(previous)) {
        domainSources[domain] = source;
      }
    }

    for (final entry in domainSources.entries) {
      final domain = entry.key;
      final url = 'https://$domain';
      if (seen.contains(domain) || seen.contains(url)) continue;
      seen.add(domain);
      seen.add(url);
      apps.add(WebAppDef(
        name: _prettyDomain(domain),
        description: '',
        iconKey: 'globe',
        url: url,
        sourceKey: entry.value,
      ));
    }

    for (final line in portsRaw.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 6 || !parts.contains('LISTEN')) continue;
      // Kolom `ss -tulpn`: netid state recv-q send-q LOCAL peer [process].
      final address = parts[4];
      final user = parts.length >= 7 ? parts[6] : '';
      final m = RegExp(r'^(\S+):(\d+)$').firstMatch(address);
      if (m == null) continue;
      final host = m.group(1)!;
      final port = int.tryParse(m.group(2)!) ?? 0;
      if (port < 1024 || _skipPorts.contains(port)) continue;
      if (proxiedLocalPorts.contains(port)) continue;
      if (!_isLocalBind(host)) continue;
      // Lewati port ephemeral loopback (mis. socket internal Hermes 127.0.0.1:51257).
      if (_isLoopbackOnly(host) && port >= 32768) continue;
      // Tanpa root, `ss` tidak selalu menampilkan nama proses.
      final processName =
          RegExp(r'\("([^"]+)"').firstMatch(user)?.group(1) ?? 'port';
      if (processName.toLowerCase().contains('hermes')) continue;
      if (seen.contains('port:$port')) continue;
      seen.add('port:$port');
      apps.add(WebAppDef(
        name: _knownPortName(port) ?? '${_prettyName(processName)} :$port',
        description: '',
        iconKey: _knownPortIcon(port) ??
            (processName == 'port' ? 'globe' : _iconFor(processName)),
        url: '',
        remoteHost: '127.0.0.1',
        remotePort: port,
        sourceKey: 'port',
      ));
    }

    return apps.take(32).toList();
  }

  static List<WebAppDef> _tailscaleServeApps(
    String raw,
    Set<int> proxiedLocalPorts,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('{')) return const [];
    Map<String, dynamic> root;
    try {
      root = jsonDecode(trimmed) as Map<String, dynamic>;
    } catch (_) {
      return const [];
    }
    final web = root['Web'];
    if (web is! Map<String, dynamic>) return const [];

    final result = <WebAppDef>[];
    for (final entry in web.entries) {
      final hostPort = entry.key.trim();
      final config = entry.value;
      if (config is! Map<String, dynamic>) continue;
      final handlers = config['Handlers'];
      if (handlers is! Map<String, dynamic>) continue;

      final hpMatch = RegExp(r'^([^:]+):(\d+)$').firstMatch(hostPort);
      final host = hpMatch?.group(1) ?? hostPort;
      final extPort = int.tryParse(hpMatch?.group(2) ?? '443') ?? 443;
      final baseUrl = extPort == 443 ? 'https://$host' : 'https://$host:$extPort';

      for (final h in handlers.entries) {
        final mountPath = h.key.trim();
        final handler = h.value;
        if (handler is! Map<String, dynamic>) continue;
        final proxy = (handler['Proxy'] as String? ?? '').trim();
        final localPort = _extractPort(proxy);
        if (localPort != null) proxiedLocalPorts.add(localPort);

        final pathSuffix =
            mountPath.isEmpty || mountPath == '/' ? '' : mountPath;
        final url = '$baseUrl$pathSuffix';
        final knownName = localPort != null ? _knownPortName(localPort) : null;
        final name = knownName ??
            (extPort == 443
                ? _prettyDomain(host)
                : '${_prettyDomain(host)} :$extPort');
        final icon = (localPort != null ? _knownPortIcon(localPort) : null) ??
            'globe';
        result.add(WebAppDef(
          name: name,
          description: proxy.isNotEmpty ? proxy : '',
          iconKey: icon,
          url: url,
          sourceKey: 'tailscale',
        ));
      }
    }
    return result;
  }

  static int? _extractPort(String proxy) {
    if (proxy.isEmpty) return null;
    final uri = Uri.tryParse(proxy);
    if (uri != null && uri.hasPort && uri.port > 0) return uri.port;
    final match = RegExp(r':(\d+)(?:/|$)').firstMatch(proxy);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  static String? _knownPortName(int port) => switch (port) {
        3001 => 'Uptime Kuma',
        20128 => '9Router',
        _ => null,
      };

  static String? _knownPortIcon(int port) => switch (port) {
        3001 => 'server',
        20128 => 'bot',
        _ => null,
      };

  static bool _isLoopbackOnly(String host) {
    final cleaned = host.replaceAll('[', '').replaceAll(']', '');
    return cleaned == '::1' || cleaned.startsWith('127.');
  }

  static bool _isDomain(String domain) {
    if (domain.isEmpty || domain == '_') return false;
    if (domain.contains('localhost')) return false;
    if (!domain.contains('.') || domain.length > 253) return false;
    if (_ipv4.hasMatch(domain)) return false;
    return _domainRe.hasMatch(domain);
  }

  /// Alamat bind yang tetap bisa dijangkau lewat `127.0.0.1` dari VPS.
  static bool _isLocalBind(String host) {
    if (host == '*' || host == '::' || host == '[::]' || host == '0.0.0.0') {
      return true;
    }
    final cleaned = host.replaceAll('[', '').replaceAll(']', '');
    return cleaned == '::1' || cleaned.startsWith('127.');
  }

  static int _sourcePriority(String source) => switch (source) {
        'nginx' => 0,
        'litespeed' => 1,
        'apache' => 2,
        'cloudflared' => 3,
        'caddy' => 4,
        'certbot' => 5,
        _ => 6,
      };

  static String _prettyName(String value) {
    final cleaned = value.replaceAll(RegExp(r'\.service$'), '').replaceAll('@', ' ');
    return cleaned
        .split(RegExp(r'[_\-]'))
        .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1))
        .join(' ');
  }

  static String _prettyDomain(String domain) {
    final first = domain.split('.').first;
    return first[0].toUpperCase() + first.substring(1);
  }

  static String _iconFor(String key) {
    final k = key.toLowerCase();
    if (k.contains('opencode') || k.contains('bot') || k.contains('ai')) return 'bot';
    if (k.contains('nginx') || k.contains('apache') || k.contains('http')) return 'globe';
    if (k.contains('postgres') || k.contains('mysql') || k.contains('maria')) return 'database';
    if (k.contains('node') || k.contains('api')) return 'code';
    if (k.contains('php')) return 'code';
    if (k.contains('ssh') || k.contains('term')) return 'terminal';
    if (k.contains('docker')) return 'cloud';
    return 'server';
  }
}
