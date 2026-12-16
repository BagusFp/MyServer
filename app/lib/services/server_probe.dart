import '../data/models.dart';
import 'ssh_service.dart';

class ServerProbe {
  static const _markers = [
    '__HOST__',
    '__OS__',
    '__UP__',
    '__CPU__',
    '__MEM__',
    '__DISK__',
    '__LOAD__',
    '__IP__',
    '__STAT1__',
    '__STAT2__',
    '__END__',
  ];

  static const _metricCommand = r'''
echo __HOST__; hostname 2>/dev/null;
echo __OS__; uname -srm 2>/dev/null;
echo __UP__; uptime -p 2>/dev/null || uptime;
echo __CPU__; top -bn1 2>/dev/null | grep -m1 -i 'Cpu(s)' || true;
echo __MEM__; free -m 2>/dev/null | awk 'NR==2{print $2, $3, $7}';
echo __DISK__; df -h / 2>/dev/null | tail -1;
echo __LOAD__; uptime 2>/dev/null | sed -n 's/.*load average: //p';
echo __IP__; hostname -I 2>/dev/null | awk '{print $1}';
echo __STAT1__; grep '^cpu ' /proc/stat 2>/dev/null;
sleep 1;
echo __STAT2__; grep '^cpu ' /proc/stat 2>/dev/null;
echo __END__''';

  Future<ServerMetrics> metrics() async {
    final raw = await _ssh.run(_metricCommand);
    final sections = <String, String>{};
    for (var i = 0; i < _markers.length - 1; i++) {
      sections[_markers[i]] = _between(raw, _markers[i], _markers[i + 1]);
    }

    final hostname = _firstLine(sections['__HOST__'] ?? '');
    final os = _firstLine(sections['__OS__'] ?? '');
    final uptime = _firstLine(sections['__UP__'] ?? '');

    final cpu = _cpuPercent(sections);

    final memParts = (sections['__MEM__'] ?? '').split(RegExp(r'\s+'));
    final memTotal = _intAt(memParts, 0);
    final memUsedRaw = _intAt(memParts, 1);
    final memAvailable = _intAt(memParts, 2);
    final memUsed = memAvailable > 0 ? memTotal - memAvailable : memUsedRaw;

    final diskText = _firstLine(sections['__DISK__'] ?? '');
    final diskMatch = RegExp(r'(\d+)%').firstMatch(diskText);
    final diskPercent = diskMatch == null
        ? 0.0
        : (double.tryParse(diskMatch.group(1)!) ?? 0);

    return ServerMetrics(
      hostname: hostname.isEmpty ? '—' : hostname,
      os: os.isEmpty ? '—' : os,
      uptime: uptime.isEmpty ? '—' : uptime,
      ip: _firstLine(sections['__IP__'] ?? '').isEmpty
          ? '—'
          : _firstLine(sections['__IP__'] ?? ''),
      cpuPercent: cpu.clamp(0, 100).toDouble(),
      memTotalMb: memTotal,
      memUsedMb: memUsed,
      diskPercent: diskPercent,
      diskSummary: diskText.isEmpty ? '—' : diskText,
      load: _firstLine(sections['__LOAD__'] ?? '').isEmpty
          ? '—'
          : _firstLine(sections['__LOAD__'] ?? ''),
    );
  }

  /// Pakai selisih /proc/stat (paling akurat), fallback ke baris `top`.
  static double _cpuPercent(Map<String, String> sections) {
    final one = _parseCpuStat(_firstLine(sections['__STAT1__'] ?? ''));
    final two = _parseCpuStat(_firstLine(sections['__STAT2__'] ?? ''));
    if (one != null && two != null) {
      final total = two.$1 - one.$1;
      final idle = two.$2 - one.$2;
      if (total > 0) {
        return (100 * (1 - idle / total)).clamp(0, 100).toDouble();
      }
    }
    final cpuText = sections['__CPU__'] ?? '';
    final idle = RegExp(r'(\d+(?:\.\d+)?)\s*%\s*id').firstMatch(cpuText) ??
        RegExp(r'(\d+(?:\.\d+)?)\s+id').firstMatch(cpuText);
    if (idle == null) return 0;
    return (100 - (double.tryParse(idle.group(1)!) ?? 100)).clamp(0, 100).toDouble();
  }

  /// (total, idle+iowait) dari baris `cpu ...` di /proc/stat.
  static (int, int)? _parseCpuStat(String line) {
    if (!line.startsWith('cpu ')) return null;
    final parts = line.split(RegExp(r'\s+')).skip(1).toList();
    if (parts.length < 5) return null;
    final values = parts.map((e) => int.tryParse(e) ?? 0).toList();
    final total = values.fold<int>(0, (sum, value) => sum + value);
    final idle = values[3] + values[4];
    return (total, idle);
  }

  Future<Map<String, String>> serviceStatuses(List<ServiceDef> services) async {
    if (services.isEmpty) return {};
    final lines = <String>[];
    for (final service in services) {
      final key = _quote(service.unit);
      final check = service.checkCommand.isNotEmpty
          ? service.checkCommand
          : 'systemctl is-active ${_quote(service.unit)} 2>/dev/null';
      lines.add('printf "%s|" "$key"; $check 2>/dev/null || echo unknown;');
    }
    final raw = await _ssh.run(lines.join('\n'));
    final result = <String, String>{};
    for (final line in raw.split('\n')) {
      final parts = line.split('|');
      if (parts.length >= 2) {
        result[parts.first.trim()] = parts.sublist(1).join('|').trim();
      }
    }
    return result;
  }

  final SshService _ssh;
  ServerProbe(this._ssh);

  static String _quote(String value) {
    if (RegExp(r'^[A-Za-z0-9_.@:\-/]+$').hasMatch(value)) return value;
    return "'${value.replaceAll("'", "'\\''")}'";
  }

  static String _between(String text, String start, String end) {
    final a = text.indexOf(start);
    if (a < 0) return '';
    final from = a + start.length;
    final b = text.indexOf(end, from);
    return (b < 0 ? text.substring(from) : text.substring(from, b)).trim();
  }

  static String _firstLine(String text) {
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  static int _intAt(List<String> parts, int index) {
    if (index >= parts.length) return 0;
    return int.tryParse(parts[index]) ?? 0;
  }
}
