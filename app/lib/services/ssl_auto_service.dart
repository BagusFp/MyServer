import 'ssh_service.dart';

class SslCert {
  final String name;
  final List<String> domains;
  final String expiry;
  final String path;

  const SslCert({
    required this.name,
    required this.domains,
    required this.expiry,
    this.path = '',
  });

  String get expiryLabel {
    final parsed = DateTime.tryParse(
      expiry.replaceFirst('+00:00', 'Z').split(' (').first.trim(),
    );
    if (parsed == null) return expiry;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${parsed.year}-${two(parsed.month)}-${two(parsed.day)} '
        '${two(parsed.hour)}:${two(parsed.minute)}';
  }
}

class SslDomain {
  final String domain;
  final String? certExpiry;

  const SslDomain({required this.domain, this.certExpiry});

  bool get secured => certExpiry != null;
}

class SslOverview {
  final bool certbotInstalled;
  final bool timerActive;
  final List<SslDomain> domains;
  final List<SslCert> certificates;
  final String? error;

  const SslOverview({
    this.certbotInstalled = false,
    this.timerActive = false,
    this.domains = const [],
    this.certificates = const [],
    this.error,
  });
}

/// Otomasi Let's Encrypt lewat Certbot + Nginx.
class SslAutoService {
  final SshService ssh;
  SslAutoService(this.ssh);

  static List<String> parseDomains(String raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final token in raw.split(RegExp(r'[\s,;]+'))) {
      var value = token.trim();
      if (value.isEmpty) continue;
      if (value.contains('#')) continue;
      value = value.replaceAll(RegExp(r'^\*\.'), '');
      if (value == '_' || value == 'localhost') continue;
      if (!value.contains('.') || !value.contains(RegExp(r'[a-zA-Z]'))) {
        continue;
      }
      if (value.contains('/') || value.contains('{')) continue;
      if (seen.add(value)) result.add(value);
    }
    return result;
  }

  static List<SslCert> parseCertificates(String raw) {
    final certs = <SslCert>[];
    String name = '';
    final domains = <String>[];
    var expiry = '';
    var path = '';

    void flush() {
      if (name.isEmpty) return;
      certs.add(SslCert(
        name: name,
        domains: List.unmodifiable(domains),
        expiry: expiry,
        path: path,
      ));
      name = '';
      domains.clear();
      expiry = '';
      path = '';
    }

    for (final line in raw.split('\n')) {
      final text = line.trim();
      if (text.startsWith('Certificate Name:')) {
        flush();
        name = text.substring('Certificate Name:'.length).trim();
      } else if (text.startsWith('Domains:')) {
        domains.addAll(parseDomains(
          text.substring('Domains:'.length),
        ));
      } else if (text.startsWith('Expiry Date:')) {
        expiry = text.substring('Expiry Date:'.length).trim();
      } else if (text.startsWith('Certificate Path:')) {
        path = text.substring('Certificate Path:'.length).trim();
      }
    }
    flush();
    return certs;
  }

  Future<SslOverview> inspect() async {
    const script = '''
if command -v certbot >/dev/null 2>&1; then echo 'B:1'; else echo 'B:0'; fi
if systemctl is-active --quiet certbot.timer 2>/dev/null; then echo 'T:1'; else echo 'T:0'; fi
echo 'D:BEGIN'
for f in /etc/nginx/sites-enabled/* /etc/nginx/conf.d/*.conf; do
  [ -f "\$f" ] || continue
  grep -hE '^[[:space:]]*server_name[[:space:]]' "\$f" 2>/dev/null
done
echo 'D:END'
echo 'C:BEGIN'
certbot certificates 2>/dev/null
echo 'C:END'
''';
    String out;
    try {
      out = await ssh.runSudo(script, timeout: const Duration(seconds: 60));
    } catch (e) {
      return SslOverview(error: '$e');
    }
    var installed = false;
    var timer = false;
    final domainText = StringBuffer();
    final certText = StringBuffer();
    var inDomains = false;
    var inCerts = false;
    for (final raw in out.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('B:')) {
        installed = line.substring(2).trim() == '1';
      } else if (line.startsWith('T:')) {
        timer = line.substring(2).trim() == '1';
      } else if (line.contains('D:BEGIN')) {
        inDomains = true;
      } else if (line.contains('D:END')) {
        inDomains = false;
      } else if (line.contains('C:BEGIN')) {
        inCerts = true;
      } else if (line.contains('C:END')) {
        inCerts = false;
      } else if (inDomains) {
        final body = line.replaceFirst(RegExp(r'^\s*server_name\s+'), '');
        if (body != line) domainText.writeln(body);
      } else if (inCerts) {
        certText.writeln(line);
      }
    }
    final certs = parseCertificates(certText.toString());
    final domainNames = parseDomains(domainText.toString());
    final byDomain = <String, String>{};
    for (final cert in certs) {
      for (final domain in cert.domains) {
        byDomain[domain] = cert.expiry;
      }
    }
    final domains = <SslDomain>[];
    for (final name in domainNames) {
      domains.add(SslDomain(domain: name, certExpiry: byDomain[name]));
    }
    domains.sort((a, b) => a.domain.compareTo(b.domain));
    return SslOverview(
      certbotInstalled: installed,
      timerActive: timer,
      domains: domains,
      certificates: certs,
    );
  }

  Future<String> issue({
    required String domain,
    String email = '',
  }) async {
    final clean = domain.trim();
    if (clean.isEmpty) throw StateError('Domain kosong.');
    final args = <String>[
      'certbot',
      '--nginx',
      '-d',
      SshService.quote(clean),
      '--non-interactive',
      '--agree-tos',
      '--redirect',
    ];
    if (email.trim().isNotEmpty) {
      args.addAll(['-m', SshService.quote(email.trim())]);
    } else {
      args.add('--register-unsafely-without-email');
    }
    args.add('2>&1');
    final out = await ssh.runSudo(
      args.join(' '),
      timeout: const Duration(minutes: 5),
    );
    if (out.contains('Failed') || out.contains('Error')) {
      throw StateError(out.trim());
    }
    return out.trim().isEmpty ? 'Sertifikat $clean siap.' : out.trim();
  }

  Future<String> renew({bool dryRun = false}) async {
    final out = await ssh.runSudo(
      'certbot renew ${dryRun ? '--dry-run ' : ''}--non-interactive 2>&1',
      timeout: const Duration(minutes: 10),
    );
    if (out.contains('Failed') && !out.contains('0 renew failure')) {
      throw StateError(out.trim());
    }
    return out.trim().isEmpty ? 'Perpanjangan selesai.' : out.trim();
  }
}
