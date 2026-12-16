import 'dart:convert';

import 'ssh_service.dart';

/// Satu vhost Nginx yang terdeteksi dari server.
class NginxSite {
  final String name;
  final String path;
  final bool enabled;
  final List<String> domains;
  final List<int> ports;
  final String? proxyTarget;
  final String? root;
  final bool managed;

  const NginxSite({
    required this.name,
    required this.path,
    required this.enabled,
    this.domains = const [],
    this.ports = const [],
    this.proxyTarget,
    this.root,
    this.managed = true,
  });

  bool get isProxy => proxyTarget != null;

  String get displayName =>
      domains.isNotEmpty ? domains.first : name;

  String get kind => isProxy ? 'proxy' : 'static';
}

/// Kelola vhost Nginx: baca, aktif/nonaktif, tambah reverse proxy, reload.
/// Hanya menyentuh konfigurasi standar (`sites-available`, `conf.d`).
class NginxService {
  final SshService ssh;
  NginxService(this.ssh);

  static final _domain = RegExp(
    r'^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
    r'(\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
  );

  static final _upstream = RegExp(
    r'^(https?://)?[A-Za-z0-9._-]+(:[0-9]{1,5})?(/[^\s]*)?$',
  );

  static bool isValidDomain(String value) =>
      _domain.hasMatch(value.trim());

  static bool isValidUpstream(String value) {
    final text = value.trim();
    if (!_upstream.hasMatch(text)) return false;
    final match = RegExp(r':([0-9]{1,5})').firstMatch(
      text.replaceFirst(RegExp(r'^https?://'), ''),
    );
    if (match == null) return true;
    final port = int.tryParse(match.group(1)!) ?? 0;
    return port >= 1 && port <= 65535;
  }

  Future<bool> available() async {
    try {
      final out = await ssh.run(
        'command -v nginx >/dev/null 2>&1 && echo 1 || echo 0',
      );
      return out.trim() == '1';
    } catch (_) {
      return false;
    }
  }

  static const _scanScript = r'''
for f in /etc/nginx/sites-available/*; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  if [ -e "/etc/nginx/sites-enabled/$b" ]; then e=1; else e=0; fi
  echo "__SAKU_FILE__|$e|$f"
  grep -hE "^[[:space:]]*(server_name|listen|proxy_pass|root)[[:space:]]" "$f" 2>/dev/null | head -40
  echo "__SAKU_END__"
done
for f in /etc/nginx/sites-enabled/*; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  [ -f "/etc/nginx/sites-available/$b" ] && continue
  echo "__SAKU_FILE__|1|$f"
  grep -hE "^[[:space:]]*(server_name|listen|proxy_pass|root)[[:space:]]" "$f" 2>/dev/null | head -40
  echo "__SAKU_END__"
done
for f in /etc/nginx/conf.d/*.conf /etc/nginx/conf.d/*.conf.disabled /www/server/panel/vhost/nginx/*.conf; do
  [ -f "$f" ] || continue
  case "$f" in
    *.conf.disabled) e=0 ;;
    *) e=1 ;;
  esac
  echo "__SAKU_FILE__|$e|$f"
  grep -hE "^[[:space:]]*(server_name|listen|proxy_pass|root)[[:space:]]" "$f" 2>/dev/null | head -40
  echo "__SAKU_END__"
done
true
''';

  Future<List<NginxSite>> sites() async {
    final out = await ssh.runSudo(
      _scanScript,
      timeout: const Duration(seconds: 60),
    );
    return parseSites(out);
  }

  /// Parser dipisah supaya bisa diuji tanpa SSH.
  static List<NginxSite> parseSites(String output) {
    final sites = <NginxSite>[];
    String? path;
    var enabled = false;
    final domains = <String>{};
    final ports = <int>{};
    String? proxy;
    String? root;

    void flush() {
      if (path == null) return;
      final file = path!;
      var name = file.split('/').last;
      if (name.endsWith('.conf.disabled')) {
        name = name.substring(0, name.length - '.conf.disabled'.length);
      } else if (name.endsWith('.conf')) {
        name = name.substring(0, name.length - '.conf'.length);
      }
      final managed = file.startsWith('/etc/nginx/sites-available/') ||
          file.startsWith('/etc/nginx/sites-enabled/') ||
          file.startsWith('/etc/nginx/conf.d/');
      sites.add(NginxSite(
        name: name,
        path: file,
        enabled: enabled,
        domains: domains.toList(),
        ports: ports.toList()..sort(),
        proxyTarget: proxy,
        root: root,
        managed: managed,
      ));
      path = null;
      domains.clear();
      ports.clear();
      proxy = null;
      root = null;
    }

    for (final raw in output.split('\n')) {
      final line = raw.trim();
      if (line.startsWith('__SAKU_FILE__|')) {
        flush();
        final parts = line.split('|');
        if (parts.length >= 3) {
          enabled = parts[1] == '1';
          path = parts.sublist(2).join('|');
        }
        continue;
      }
      if (line == '__SAKU_END__') {
        flush();
        continue;
      }
      if (path == null) continue;
      final body = line.replaceAll(';', '').trim();
      if (body.startsWith('server_name ')) {
        for (final token in body.substring(12).split(RegExp(r'\s+'))) {
          final value = token.trim();
          if (value.isEmpty ||
              value == '_' ||
              value == 'localhost' ||
              value.contains(r'$')) {
            continue;
          }
          domains.add(value);
        }
      } else if (body.startsWith('listen ')) {
        final first = body.substring(7).split(RegExp(r'\s+')).first;
        final match = RegExp(r'(?:^|:|])([0-9]{1,5})$').firstMatch(first);
        if (match != null) {
          final port = int.tryParse(match.group(1)!);
          if (port != null && port > 0 && port <= 65535) ports.add(port);
        } else if (RegExp(r'^[0-9]{1,5}$').hasMatch(first)) {
          ports.add(int.parse(first));
        }
      } else if (body.startsWith('proxy_pass ')) {
        final value = body.substring(11).trim();
        if (value.isNotEmpty && !value.contains(r'$')) {
          proxy ??= value;
        }
      } else if (body.startsWith('root ')) {
        final value = body.substring(5).trim();
        if (value.isNotEmpty && !value.contains(r'$')) {
          root ??= value;
        }
      }
    }
    flush();
    sites.sort((a, b) {
      if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return sites;
  }

  /// `nginx -t && reload`. Melempar error berisi output bila konfigurasi salah.
  Future<String> reload() async {
    final out = await ssh.runSudo(
      'nginx -t 2>&1 && '
      '(systemctl reload nginx 2>&1 || nginx -s reload 2>&1) && echo __SAKU_OK__',
      timeout: const Duration(seconds: 90),
    );
    if (!out.contains('__SAKU_OK__')) {
      throw StateError(out.trim());
    }
    return out.replaceAll('__SAKU_OK__', '').trim();
  }

  Future<void> setEnabled(NginxSite site, bool enabled) async {
    if (!site.managed) {
      throw StateError('Situs panel harus diubah dari panelnya.');
    }
    final path = site.path;
    if (path.startsWith('/etc/nginx/sites-available/')) {
      final name = path.split('/').last;
      final link = '/etc/nginx/sites-enabled/$name';
      await ssh.runSudo(
        enabled ? 'ln -sfn "$path" "$link"' : 'rm -f "$link"',
      );
    } else if (path.startsWith('/etc/nginx/conf.d/')) {
      final target = path.endsWith('.disabled')
          ? path.substring(0, path.length - '.disabled'.length)
          : path;
      if (enabled) {
        if (path.endsWith('.disabled')) {
          await ssh.runSudo('mv "$path" "$target"');
        }
      } else {
        if (!path.endsWith('.disabled')) {
          await ssh.runSudo('mv "$path" "$path.disabled"');
        }
      }
    } else {
      throw StateError('Lokasi konfigurasi tidak didukung.');
    }
  }

  Future<void> delete(NginxSite site) async {
    if (!site.managed) {
      throw StateError('Situs panel harus dihapus dari panelnya.');
    }
    if (site.path.startsWith('/etc/nginx/sites-available/')) {
      final name = site.path.split('/').last;
      await ssh.runSudo(
        'rm -f "/etc/nginx/sites-enabled/$name" "${site.path}"',
      );
    } else {
      await ssh.runSudo('rm -f "${site.path}"');
    }
  }

  Future<void> addProxySite({
    required String domain,
    required String upstream,
    bool websocket = true,
  }) async {
    final host = domain.trim().toLowerCase();
    if (!isValidDomain(host)) {
      throw StateError('Domain tidak valid.');
    }
    if (!isValidUpstream(upstream)) {
      throw StateError('Upstream harus host:port atau URL http(s).');
    }
    var target = upstream.trim();
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      target = 'http://$target';
    }
    final slug = host.replaceAll(RegExp(r'[^a-z0-9.-]'), '-');
    final available = '/etc/nginx/sites-available/$slug';
    final enabled = '/etc/nginx/sites-enabled/$slug';

    final ws = websocket
        ? '''
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
'''
        : '';
    final block = '''
server {
    listen 80;
    listen [::]:80;
    server_name $host www.$host;

    location / {
        proxy_pass $target;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 3600s;
$ws    }
}
''';
    final encoded = base64.encode(utf8.encode(block));
    await ssh.runSudo(
      'mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled && '
      'printf %s \'$encoded\' | base64 -d > "$available" && '
      'ln -sfn "$available" "$enabled"',
    );
    try {
      await reload();
    } catch (error) {
      // Jangan tinggalkan konfigurasi rusak yang membuat Nginx gagal reload.
      await ssh.runSudo('rm -f "$enabled" "$available"').catchError(
            (_) => '',
          );
      rethrow;
    }
  }
}
