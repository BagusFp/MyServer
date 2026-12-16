import 'dart:async';
import 'dart:convert';

import '../data/models.dart';
import '../data/ops_models.dart';
import 'ssh_service.dart';

enum LogSourceKind { system, journal, file, command }

/// Sumber log yang bisa dibuka dari layar Log viewer.
class LogSource {
  final String id;
  final String label;
  final String subtitle;
  final LogSourceKind kind;
  final String target;

  const LogSource({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.kind,
    required this.target,
  });

  bool get supportsFollow => kind != LogSourceKind.command;
  bool get isSystem => kind == LogSourceKind.system;

  static const system = LogSource(
    id: 'system',
    label: 'Semua log sistem',
    subtitle: 'journalctl',
    kind: LogSourceKind.system,
    target: '',
  );

  factory LogSource.journal(ServiceDef service) => LogSource(
        id: 'unit:${service.unit}',
        label: service.name,
        subtitle: service.unit,
        kind: LogSourceKind.journal,
        target: service.unit,
      );

  factory LogSource.command(ServiceDef service) => LogSource(
        id: 'cmd:${service.unit}',
        label: service.name,
        subtitle: service.unit,
        kind: LogSourceKind.command,
        target: service.logCommand,
      );

  factory LogSource.file(String path) {
    final parts = path.split('/').where((e) => e.isNotEmpty).toList();
    final name = parts.isEmpty ? null : parts.last;
    return LogSource(
      id: 'file:$path',
      label: name == null ? path : name,
      subtitle: path,
      kind: LogSourceKind.file,
      target: path,
    );
  }

  /// Bangun daftar sumber dari layanan yang sudah dipindai. Unit divalidasi
  /// supaya nama dari storage tidak bisa menyisipkan perintah shell.
  static List<LogSource> fromServices(List<ServiceDef> services) {
    final list = <LogSource>[system];
    final seen = <String>{};
    for (final service in services) {
      final source = service.isCustom && service.logCommand.isNotEmpty
          ? LogSource.command(service)
          : (RegExp(r'^[A-Za-z0-9_.@:-]+$').hasMatch(service.unit)
              ? LogSource.journal(service)
              : null);
      if (source == null || !seen.add(source.id)) continue;
      list.add(source);
    }
    return list;
  }
}

class LogService {
  final SshService ssh;

  LogService(this.ssh);

  static String _safePath(String path) {
    if (!path.startsWith('/') ||
        !RegExp(r'^[A-Za-z0-9_./@:+-]+$').hasMatch(path)) {
      throw ArgumentError('Path log tidak valid.');
    }
    return path;
  }

  String _snapshotCommand(LogSource source, int lines) {
    switch (source.kind) {
      case LogSourceKind.system:
        return "journalctl -n $lines --no-pager -o short-iso 2>&1";
      case LogSourceKind.journal:
        return 'journalctl -u ${SshService.quote(source.target)} -n $lines '
            '--no-pager -o short-iso 2>&1';
      case LogSourceKind.file:
        return 'tail -n $lines -- ${SshService.quote(_safePath(source.target))} '
            '2>&1';
      case LogSourceKind.command:
        return '${source.target} 2>&1';
    }
  }

  Future<List<LogLine>> snapshot(LogSource source, {int lines = 400}) async {
    final raw = await ssh.runLong(
      _snapshotCommand(source, lines.clamp(20, 2000)),
      timeout: const Duration(seconds: 40),
    );
    return raw
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .map(LogLine.parse)
        .toList();
  }

  Future<RemoteCommand> follow(LogSource source) {
    final command = switch (source.kind) {
      LogSourceKind.system =>
        'journalctl -f -n 0 --no-pager -o short-iso 2>&1',
      LogSourceKind.journal =>
        'journalctl -u ${SshService.quote(source.target)} -f -n 0 '
            '--no-pager -o short-iso 2>&1',
      LogSourceKind.file =>
        'tail -n 0 -F -- ${SshService.quote(_safePath(source.target))} 2>&1',
      LogSourceKind.command => throw StateError(
          'Sumber ini tidak mendukung live tail. Gunakan muat ulang.',
        ),
    };
    return ssh.streamCommand(command);
  }
}

class DockerService {
  final SshService ssh;

  DockerService(this.ssh);

  static final _name = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$');
  static final _project = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$');

  Future<String> _run(
    String command, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final output = await ssh.runLong(command, timeout: timeout);
    final lower = output.toLowerCase();
    if (ssh.profile?.username != 'root' &&
        (lower.contains('permission denied') ||
            lower.contains('got permission denied') ||
            lower.contains('a password is required'))) {
      return ssh.runSudo(command, timeout: timeout);
    }
    return output;
  }

  static String _container(String name) {
    if (!_name.hasMatch(name)) throw ArgumentError('Nama container tidak valid.');
    return SshService.quote(name);
  }

  Future<DockerOverview> overview() async {
    final probe = await _run(
      "command -v docker >/dev/null 2>&1 && echo yes || echo no",
      timeout: const Duration(seconds: 15),
    );
    if (!probe.trim().contains('yes')) {
      return const DockerOverview(
        available: false,
        error: 'Docker belum terpasang di server ini.',
      );
    }
    final info = await _run(
      "docker info --format '{{.ServerVersion}}' 2>&1",
      timeout: const Duration(seconds: 20),
    );
    if (info.toLowerCase().contains('cannot connect') ||
        info.toLowerCase().contains('permission denied')) {
      return DockerOverview(
        available: false,
        error: info.toLowerCase().contains('permission denied')
            ? 'Akun SSH ini tidak punya izin Docker. Tambahkan ke grup docker '
                'atau jalankan sebagai root.'
            : 'Daemon Docker tidak berjalan.',
      );
    }
    final results = await Future.wait<String>([
      _run("docker ps -a --format '{{json .}}' 2>&1"),
      _run("docker images --format '{{json .}}' 2>&1"),
      _composeProjects(),
    ]);
    final containers = <DockerContainer>[];
    for (final line in results[0].split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('{')) continue;
      try {
        final item = jsonDecode(trimmed) as Map<String, dynamic>;
        final state = (item['State'] ?? '').toString();
        final labels = (item['Labels'] ?? '').toString();
        final project = RegExp(r'(?:^|,)com\.docker\.compose\.project=([^,]+)')
            .firstMatch(labels)
            ?.group(1);
        containers.add(
          DockerContainer(
            id: (item['ID'] ?? '').toString(),
            name: ((item['Names'] ?? '') as String).split(',').first,
            image: (item['Image'] ?? '').toString(),
            state: state,
            status: (item['Status'] ?? '').toString(),
            ports: (item['Ports'] ?? '—').toString(),
            runningFor: (item['RunningFor'] ?? '').toString(),
            command: (item['Command'] ?? '').toString(),
            project: project ?? '',
          ),
        );
      } catch (_) {}
    }
    containers.sort((a, b) {
      if (a.running != b.running) return a.running ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    final images = <DockerImage>[];
    for (final line in results[1].split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('{')) continue;
      try {
        final item = jsonDecode(trimmed) as Map<String, dynamic>;
        images.add(
          DockerImage(
            repository: (item['Repository'] ?? '<none>').toString(),
            tag: (item['Tag'] ?? '<none>').toString(),
            id: (item['ID'] ?? '').toString(),
            size: (item['Size'] ?? '').toString(),
            createdSince: (item['CreatedSince'] ?? '').toString(),
          ),
        );
      } catch (_) {}
    }

    final compose = <DockerComposeProject>[];
    final composeRaw = results[2];
    for (final line in composeRaw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      try {
        final decoded = jsonDecode(trimmed);
        final items = decoded is List ? decoded : [decoded];
        for (final raw in items) {
          if (raw is! Map<String, dynamic>) continue;
          compose.add(
            DockerComposeProject(
              name: (raw['Name'] ?? '').toString(),
              status: (raw['Status'] ?? '').toString(),
              configFiles: (raw['ConfigFiles'] ?? '').toString(),
            ),
          );
        }
      } catch (_) {}
    }

    return DockerOverview(
      available: true,
      containers: containers,
      images: images,
      compose: compose,
    );
  }

  Future<String> _composeProjects() async {
    final output = await _run(
      "docker compose ls --format json 2>&1",
      timeout: const Duration(seconds: 25),
    );
    if (output.trim().startsWith('[')) {
      // docker compose ls mengeluarkan satu array JSON.
      return output
          .substring(output.indexOf('['))
          .trim();
    }
    final legacy = await _run(
      "docker-compose ls --format json 2>&1",
      timeout: const Duration(seconds: 20),
    );
    return legacy.trim().startsWith('[') ? legacy : '[]';
  }

  Future<Map<String, DockerContainer>> stats() async {
    final output = await _run(
      "docker stats --no-stream --format '{{json .}}' 2>&1",
      timeout: const Duration(seconds: 45),
    );
    final map = <String, DockerContainer>{};
    for (final line in output.split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('{')) continue;
      try {
        final item = jsonDecode(trimmed) as Map<String, dynamic>;
        final name = (item['Name'] ?? '').toString();
        if (name.isEmpty) continue;
        double? pct(String? raw) =>
            double.tryParse((raw ?? '').replaceAll('%', '').trim());
        map[name] = DockerContainer(
          id: '',
          name: name,
          image: '',
          state: '',
          status: '',
          ports: '',
          cpuPercent: pct(item['CPUPerc'] as String?),
          memPercent: pct(item['MemPerc'] as String?),
          memUsage: (item['MemUsage'] ?? '').toString(),
          netIO: (item['NetIO'] ?? '').toString(),
          blockIO: (item['BlockIO'] ?? '').toString(),
          pids: int.tryParse((item['PIDs'] ?? '').toString()),
        );
      } catch (_) {}
    }
    return map;
  }

  Future<String> action(String action, String name) async {
    const allowed = {'start', 'stop', 'restart', 'pause', 'unpause'};
    if (!allowed.contains(action)) {
      throw ArgumentError('Aksi Docker tidak dikenal.');
    }
    final output = await _run(
      'docker $action ${_container(name)} 2>&1',
      timeout: const Duration(seconds: 70),
    );
    return output.isEmpty ? '$name: $action selesai' : output;
  }

  Future<String> remove(String name) async {
    final output = await _run(
      'docker rm -f ${_container(name)} 2>&1',
      timeout: const Duration(seconds: 60),
    );
    return output.isEmpty ? '$name dihapus.' : output;
  }

  Future<String> logs(String name, {int lines = 400}) async {
    return _run(
      'docker logs --tail ${lines.clamp(20, 2000)} ${_container(name)} 2>&1',
      timeout: const Duration(seconds: 45),
    );
  }

  Future<RemoteCommand> followLogs(String name) {
    return ssh.streamCommand(
      'docker logs --tail 200 -f ${_container(name)} 2>&1',
    );
  }

  Future<String> pruneImages() => _run(
        'docker image prune -af 2>&1',
        timeout: const Duration(minutes: 2),
      );

  Future<String> pruneVolumes() => _run(
        'docker volume prune -f 2>&1',
        timeout: const Duration(minutes: 2),
      );

  Future<String> composeAction(String action, DockerComposeProject project) async {
    const allowed = {'up', 'down', 'restart'};
    if (!allowed.contains(action) || !_project.hasMatch(project.name)) {
      throw ArgumentError('Aksi compose tidak valid.');
    }
    final file = project.configFiles.split(',').first.trim();
    final flag = file.isNotEmpty && file.startsWith('/')
        ? '-f ${SshService.quote(file)} '
        : '';
    final suffix = action == 'up' ? '-d' : '';
    final output = await _run(
      'docker compose $flag-p ${SshService.quote(project.name)} '
      '$action $suffix 2>&1',
      timeout: const Duration(minutes: 4),
    );
    return output.isEmpty ? '${project.name}: $action selesai' : output;
  }

  // ── Compose editor ───────────────────────────────────────────────────────

  static String composePath(DockerComposeProject project) {
    final file = project.configFiles.split(',').first.trim();
    return file;
  }

  Future<ComposeFileContent> readCompose(DockerComposeProject project) async {
    final path = composePath(project);
    if (path.isEmpty || !path.startsWith('/')) {
      throw StateError('Path compose tidak diketahui untuk project ini.');
    }
    final content = await ssh.runLong(
      'cat -- ${SshService.quote(path)}',
      timeout: const Duration(seconds: 30),
    );
    return ComposeFileContent(path: path, content: content);
  }

  Future<String> writeCompose(String path, String content) async {
    if (!path.startsWith('/') || path.contains('\x00')) {
      throw ArgumentError('Path compose tidak valid.');
    }
    if (content.length > 512 * 1024) {
      throw ArgumentError('File compose terlalu besar.');
    }
    final encoded = base64Encode(utf8.encode(content));
    final command = 'printf %s ${SshService.quote(encoded)} | '
        'base64 -d > ${SshService.quote(path)}';
    final output = await _run('$command 2>&1', timeout: const Duration(seconds: 40));
    if (output.toLowerCase().contains('permission denied')) {
      return ssh.runSudo(command, timeout: const Duration(seconds: 40));
    }
    return output;
  }

  Future<String> validateCompose(String path) => _run(
        'docker compose -f ${SshService.quote(path)} config -q 2>&1',
        timeout: const Duration(seconds: 40),
      );

  // ── Container file browser ───────────────────────────────────────────────

  Future<List<ContainerFile>> containerFiles(
    String name,
    String path,
  ) async {
    final clean = path.trim().isEmpty ? '/' : path.trim();
    final script = 'ls -la -- "\$1" 2>&1';
    final output = await _run(
      'docker exec ${_container(name)} sh -c ${SshService.quote(script)} sh '
      '${SshService.quote(clean)}',
      timeout: const Duration(seconds: 40),
    );
    final row = RegExp(
      r'^([dl-])\S*\s+\d+\s+\S+\s+\S+\s+(\d+)\s+\S+\s+\S+\s+\S+\s+(.+)$',
    );
    final files = <ContainerFile>[];
    for (final line in output.split('\n')) {
      final match = row.firstMatch(line.trim());
      if (match == null) continue;
      final entryName = match.group(3)!.trim();
      if (entryName == '.' || entryName == '..') continue;
      final isDir = match.group(1) == 'd';
      final full = clean == '/'
          ? '/$entryName'
          : '${clean.replaceAll(RegExp(r'/+$'), '')}/$entryName';
      files.add(ContainerFile(
        name: entryName,
        path: full,
        isDir: isDir,
        size: int.tryParse(match.group(2)!),
      ));
    }
    files.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return files;
  }

  Future<String> readContainerFile(String name, String path) => _run(
        'docker exec ${_container(name)} cat -- ${SshService.quote(path)} 2>&1',
        timeout: const Duration(seconds: 45),
      );

  Future<String> writeContainerFile(
    String name,
    String path,
    String content,
  ) async {
    if (content.length > 512 * 1024) {
      throw ArgumentError('File terlalu besar untuk diedit dari ponsel.');
    }
    final encoded = base64Encode(utf8.encode(content));
    final script = 'base64 -d > "\$1"';
    final command = 'printf %s ${SshService.quote(encoded)} | '
        'docker exec -i ${_container(name)} sh -c ${SshService.quote(script)} '
        'sh ${SshService.quote(path)}';
    return _run(command, timeout: const Duration(seconds: 45));
  }

  Future<String> deleteContainerPath(String name, String path) => _run(
        'docker exec ${_container(name)} rm -rf -- ${SshService.quote(path)} 2>&1',
        timeout: const Duration(seconds: 45),
      );

  Future<String> createContainerDir(String name, String path) => _run(
        'docker exec ${_container(name)} mkdir -p -- ${SshService.quote(path)} 2>&1',
        timeout: const Duration(seconds: 40),
      );
}

class ProcessService {
  final SshService ssh;

  ProcessService(this.ssh);

  static final _row = RegExp(
    r'^\s*(\d+)\s+(\d+)\s+(\S+)\s+([\d.,]+)\s+([\d.,]+)\s+(\d+)\s+(\S+)\s+(.+)$',
  );

  Future<ProcessSnapshot> snapshot() async {
    final results = await Future.wait<String>([
      ssh.runLong(
        'ps -eo pid=,ppid=,user=,pcpu=,pmem=,rss=,etime=,args= --sort=-pcpu',
        timeout: const Duration(seconds: 30),
      ),
      ssh.run(
        'pgrep -u "\$(id -u)" -x sshd 2>/dev/null | tr "\\n" ","; true',
      ),
      ssh.run('ps -e --no-headers 2>/dev/null | wc -l'),
    ]);
    final processes = <ProcessInfo>[];
    for (final line in results[0].split('\n')) {
      final match = _row.firstMatch(line);
      if (match == null) continue;
      final pid = int.tryParse(match.group(1)!) ?? 0;
      final command = match.group(8)!.trim();
      if (pid <= 0 || command.isEmpty) continue;
      processes.add(
        ProcessInfo(
          pid: pid,
          ppid: int.tryParse(match.group(2)!) ?? 0,
          user: match.group(3)!,
          cpu: double.tryParse(match.group(4)!.replaceAll(',', '.')) ?? 0,
          mem: double.tryParse(match.group(5)!.replaceAll(',', '.')) ?? 0,
          rssKb: int.tryParse(match.group(6)!) ?? 0,
          elapsed: match.group(7)!,
          command: command,
        ),
      );
      if (processes.length >= 600) break;
    }
    final protected = <int>{1};
    for (final chunk in results[1].split(',')) {
      final pid = int.tryParse(chunk.trim());
      if (pid != null) protected.add(pid);
    }
    return ProcessSnapshot(
      processes: processes,
      protectedPids: protected,
      total: int.tryParse(results[2].trim()),
    );
  }

  static const criticalNames = {
    'systemd',
    'init',
    'sshd',
    'ssh',
    'dockerd',
    'containerd',
    'udevd',
    'dbus-daemon',
    'journald',
  };

  static bool isCritical(ProcessInfo process) =>
      process.pid <= 1 ||
      criticalNames.contains(process.name.toLowerCase()) ||
      process.command.contains('[kworker');

  Future<String> kill(int pid, {bool force = false, bool confirm = false}) async {
    if (pid <= 1) throw ArgumentError('PID ini tidak boleh dihentikan.');
    if (!confirm) throw ArgumentError('Konfirmasi kill diperlukan.');
    final signal = force ? 'KILL' : 'TERM';
    final output = await ssh.run(
      'kill -$signal $pid 2>&1',
      includeStderr: true,
    );
    return output.isEmpty ? 'PID $pid dihentikan (SIG$signal).' : output;
  }
}
