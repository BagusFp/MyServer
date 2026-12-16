import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'ssh_service.dart';

class RemoteEntry {
  final String name;
  final String path;
  final bool isDir;
  final int? size;

  const RemoteEntry({
    required this.name,
    required this.path,
    required this.isDir,
    this.size,
  });
}

/// Rincian file dari metadata SFTP, dipakai menu Properties.
class RemoteFileInfo {
  final int? size;
  final int? uid;
  final int? gid;
  final String mode;
  final String permissions;
  final String kind;
  final DateTime? modified;
  final DateTime? accessed;

  const RemoteFileInfo({
    this.size,
    this.uid,
    this.gid,
    this.mode = '',
    this.permissions = '',
    this.kind = 'unknown',
    this.modified,
    this.accessed,
  });

  int? get modifiedEpoch =>
      modified == null ? null : modified!.millisecondsSinceEpoch ~/ 1000;
}

/// Isi file teks beserta stempel versi untuk deteksi konflik saat menyimpan.
class RemoteTextFile {
  final String path;
  final String text;
  final int size;
  final int? modifiedEpoch;

  const RemoteTextFile({
    required this.path,
    required this.text,
    required this.size,
    this.modifiedEpoch,
  });
}

/// Dilempar saat file di server berubah setelah dibuka di editor.
class RemoteConflictException implements Exception {
  final RemoteFileInfo current;

  const RemoteConflictException(this.current);

  @override
  String toString() =>
      'File sudah berubah di server (${current.size ?? 0} byte, '
      'mtime ${current.modifiedEpoch ?? 0}).';
}

class RemoteFileService {
  static const uploadDir = '/root/serversaku_uploads';
  static const outputDir = '/root/serversaku_outputs';

  final SshService ssh;
  final Future<bool> Function()? reconnect;

  RemoteFileService(this.ssh, {this.reconnect});

  /// Satu SFTP client dipakai ulang. Membuka client baru di setiap operasi
  /// menghabiskan channel SSH (OpenSSH membatasi ~10 sesi) sampai muncul
  /// `SSHChannelOpenError(2: open failed)`.
  SftpClient? _sftp;
  SSHClient? _sftpOwner;

  Future<SftpClient> _sftpClient() async {
    final client = ssh.rawClient;
    if (_sftp != null && identical(_sftpOwner, client)) return _sftp!;
    final previous = _sftp;
    _sftp = null;
    _sftpOwner = null;
    if (previous != null) {
      try {
        await previous.close();
      } catch (_) {}
    }
    SftpClient fresh;
    try {
      fresh = await client.sftp();
    } catch (e) {
      // Channel bisa sempat penuh karena sisa operasi lain; beri jeda singkat
      // lalu coba sekali lagi sebelum menyerah.
      if (!e.toString().toLowerCase().contains('channelopen')) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 400));
      fresh = await client.sftp();
    }
    _sftp = fresh;
    _sftpOwner = client;
    return fresh;
  }

  void _dropSftp() {
    final previous = _sftp;
    _sftp = null;
    _sftpOwner = null;
    if (previous != null) {
      previous.close().ignore();
    }
  }

  /// Putusnya koneksi (errno 103) biasanya transient. Sambung ulang lalu ulangi
  /// sekali supaya transfer tidak langsung gagal.
  Future<T> _retry<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      _dropSftp();
      final text = e.toString().toLowerCase();
      final connectionIssue = text.contains('connection') ||
          text.contains('socket') ||
          text.contains('abort') ||
          text.contains('errno = 103') ||
          text.contains('broken pipe') ||
          text.contains('channelopen');
      if (connectionIssue && reconnect != null && await reconnect!()) {
        return action();
      }
      rethrow;
    }
  }

  Future<void> prepareDirs() => _retry(() async {
        await ssh.run(
          'mkdir -p ${SshService.quote(uploadDir)} ${SshService.quote(outputDir)}',
        );
      });

  String? _homeDir;

  /// Dipanggil saat pindah server agar home directory dihitung ulang.
  void resetHome() => _homeDir = null;

  /// Direktori awal yang aman untuk file browser. `/root` tidak ada atau tidak
  /// bisa diakses saat login sebagai user biasa, jadi tanyakan `$HOME` ke server.
  Future<String> homeDir() async {
    final cached = _homeDir;
    if (cached != null) return cached;
    String home = '';
    try {
      home = (await ssh.run(r'printf "%s" "$HOME"')).trim();
    } catch (_) {}
    if (!home.startsWith('/')) home = '/';
    _homeDir = home;
    return home;
  }

  Future<List<RemoteEntry>> list(String rawPath) => _retry(() async {
        final normalized = _normal(rawPath);
        final path = normalized.isEmpty ? '/' : normalized;
        final sftp = await _sftpClient();
        final items = await sftp.listdir(path);
        final entries = items
            .where((e) => e.filename != '.' && e.filename != '..')
            .map(
              (e) => RemoteEntry(
                name: e.filename,
                path: path == '/' ? '/${e.filename}' : '$path/${e.filename}',
                isDir: e.attr.isDirectory,
                size: e.attr.size,
              ),
            )
            .toList();
        entries.sort((a, b) {
          if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        return entries;
      });

  Future<void> uploadFile(String localPath, String remoteDir) async {
    await prepareDirs();
    final name = localPath.split(RegExp(r'[\\/]')).last;
    await _retry(() async {
      final remote = '$remoteDir/${SshService.quote(name)}';
      final sftp = await _sftpClient();
      final file = await sftp.open(
        remote,
        mode: SftpFileOpenMode.create |
            SftpFileOpenMode.truncate |
            SftpFileOpenMode.write,
      );
      try {
        await file.write(File(localPath).openRead().cast());
      } finally {
        await file.close();
      }
    });
  }

  static const trashDir = '/root/.serversaku_trash';
  static const legacyTrashDir = '/root/serversaku_trash';
  static const trashDirs = [trashDir, legacyTrashDir];

  static String _normal(String path) =>
      path.trim().replaceAll(RegExp(r'/+$'), '');

  static bool isTrashRoot(String path) => trashDirs.contains(_normal(path));

  /// File/folder yang berada langsung di dalam trash atau di subfolder trash.
  static bool isInsideTrash(String path) {
    final value = _normal(path);
    if (value.isEmpty) return false;
    for (final dir in trashDirs) {
      if (value == dir) return true;
      if (value.startsWith('$dir/')) return true;
    }
    return false;
  }

  static bool isTrashPath(String path) =>
      isTrashRoot(path) || isInsideTrash(path);

  /// Pindahkan ke folder sampah supaya bisa dibatalkan.
  /// Mengembalikan path baru di dalam trash.
  Future<String> trash(String remotePath) => _retry(() async {
        final name = remotePath.split('/').last;
        final unique = '${DateTime.now().millisecondsSinceEpoch}_$name';
        await ssh.run(
          'mkdir -p ${SshService.quote(trashDir)} && '
          'mv ${SshService.quote(remotePath)} ${SshService.quote("$trashDir/$unique")}',
        );
        return '$trashDir/$unique';
      });

  /// Hapus semua isi trash tetapi pertahankan folder trashnya.
  Future<void> emptyTrash() => _retry(() async {
        for (final dir in trashDirs) {
          await ssh.run(
            'if [ -d ${SshService.quote(dir)} ]; then '
            'find ${SshService.quote(dir)} -mindepth 1 -delete; fi',
          );
        }
      });

  /// Metadata ringan lewat SFTP tanpa menjalankan perintah shell.
  Future<RemoteFileInfo> stat(String path) => _retry(() async {
        final attrs = await (await _sftpClient()).stat(path);
        final mode = attrs.mode;
        final raw = mode?.value.toRadixString(8) ?? '';
        final octal = raw.isEmpty
            ? ''
            : (raw.length >= 4
                ? raw.substring(raw.length - 4)
                : raw.padLeft(4, '0'));
        String flag(bool? enabled, String letter) =>
            enabled == true ? letter : '-';
        final permissions = mode == null
            ? ''
            : '${flag(mode.userRead, 'r')}${flag(mode.userWrite, 'w')}${flag(mode.userExecute, 'x')}'
                '${flag(mode.groupRead, 'r')}${flag(mode.groupWrite, 'w')}${flag(mode.groupExecute, 'x')}'
                '${flag(mode.otherRead, 'r')}${flag(mode.otherWrite, 'w')}${flag(mode.otherExecute, 'x')}';
        DateTime? date(int? seconds) => seconds == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
        return RemoteFileInfo(
          size: attrs.size,
          uid: attrs.userID,
          gid: attrs.groupID,
          mode: octal,
          permissions: permissions,
          kind: attrs.type?.name ?? 'unknown',
          modified: date(attrs.modifyTime),
          accessed: date(attrs.accessTime),
        );
      });

  /// Kembalikan file dari trash ke lokasi semula.
  Future<void> restore(String trashPath, String originalPath) => _retry(() async {
        final slash = originalPath.lastIndexOf('/');
        final parent = slash <= 0 ? '/' : originalPath.substring(0, slash);
        await ssh.run(
          'mkdir -p ${SshService.quote(parent)} && '
          'mv ${SshService.quote(trashPath)} ${SshService.quote(originalPath)}',
        );
      });

  Future<void> delete(String remotePath) => _retry(() async {
        await ssh.run('rm -rf ${SshService.quote(remotePath)}');
      });

  Future<void> rename(String remotePath, String newName) => _retry(() async {
        final slash = remotePath.lastIndexOf('/');
        final parent = slash <= 0 ? '/' : remotePath.substring(0, slash);
        final target = parent == '/' ? '/$newName' : '$parent/$newName';
        await ssh.run(
          'mv -f ${SshService.quote(remotePath)} ${SshService.quote(target)}',
        );
      });

  Future<void> chmod(String remotePath, String mode) => _retry(() async {
        if (!RegExp(r'^[0-7]{3,4}$').hasMatch(mode)) {
          throw ArgumentError('Mode chmod harus 3–4 digit oktal, mis. 644.');
        }
        await ssh.run('chmod $mode ${SshService.quote(remotePath)}');
      });

  static final _ownerPattern =
      RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]{0,31}(:[A-Za-z_][A-Za-z0-9_.-]{0,31})?$');
  static final _uidPattern = RegExp(r'^\d{1,6}(:\d{1,6})?$');

  /// Ganti pemilik file/folder. Menerima `user`, `user:group`, atau UID:GID.
  Future<void> chown(String remotePath, String owner) => _retry(() async {
        final value = owner.trim();
        if (!_ownerPattern.hasMatch(value) && !_uidPattern.hasMatch(value)) {
          throw ArgumentError('Pemilik harus user, user:group, atau uid:gid.');
        }
        final output = await ssh.run(
          'chown ${SshService.quote(value)} ${SshService.quote(remotePath)} 2>&1',
          includeStderr: true,
        );
        if (output.isNotEmpty &&
            !output.toLowerCase().contains('changed ownership')) {
          throw StateError(output);
        }
      });

  static String _validName(String name) {
    final value = name.trim();
    if (value.isEmpty ||
        value == '.' ||
        value == '..' ||
        value.contains('/') ||
        value.contains('\x00')) {
      throw ArgumentError('Nama tidak valid.');
    }
    return value;
  }

  Future<void> mkdir(String parent, String name) => _retry(() async {
        final target = parent == '/' ? '/${_validName(name)}' : '$parent/${_validName(name)}';
        await ssh.run('mkdir -p -- ${SshService.quote(target)}');
      });

  Future<void> createFile(String parent, String name) => _retry(() async {
        final target = parent == '/' ? '/${_validName(name)}' : '$parent/${_validName(name)}';
        final output = await ssh.run(
          'set -C; : > ${SshService.quote(target)} 2>/dev/null || '
          '(test -e ${SshService.quote(target)} && echo "File sudah ada." >&2)',
          includeStderr: true,
        );
        if (output.trim().isNotEmpty) throw StateError(output.trim());
      });

  /// Salin file/folder ke direktori tujuan mempertahankan atribut.
  Future<void> copy(String remotePath, String targetDir) => _retry(() async {
        await ssh.run(
          'cp -a -- ${SshService.quote(remotePath)} ${SshService.quote(targetDir)}/',
        );
      });

  /// Pindahkan file/folder ke direktori tujuan.
  Future<void> move(String remotePath, String targetDir) => _retry(() async {
        await ssh.run(
          'mv -- ${SshService.quote(remotePath)} ${SshService.quote(targetDir)}/',
        );
      });

  /// Baca file teks beserta stempel mtime/size untuk deteksi konflik.
  Future<RemoteTextFile> readTextFile(String remotePath) => _retry(() async {
        final info = await stat(remotePath);
        final text = await readText(remotePath);
        return RemoteTextFile(
          path: remotePath,
          text: text,
          size: info.size ?? utf8.encode(text).length,
          modifiedEpoch: info.modifiedEpoch,
        );
      });

  /// Simpan file teks. Kalau [expectedModified] diisi dan file di server sudah
  /// berubah, [RemoteConflictException] dilempar kecuali [force] true.
  Future<void> writeText(
    String remotePath,
    String text, {
    int? expectedModified,
    int? expectedSize,
    bool force = false,
  }) =>
      _retry(() async {
        if (text.length > 2 * 1024 * 1024) {
          throw ArgumentError('File terlalu besar untuk disimpan dari ponsel.');
        }
        if (!force && (expectedModified != null || expectedSize != null)) {
          final current = await stat(remotePath);
          final changedTime = expectedModified != null &&
              current.modifiedEpoch != null &&
              current.modifiedEpoch != expectedModified;
          final changedSize = expectedSize != null &&
              current.size != null &&
              current.size != expectedSize;
          if (changedTime || changedSize) {
            throw RemoteConflictException(current);
          }
        }
        final bytes = Uint8List.fromList(utf8.encode(text));
        final sftp = await _sftpClient();
        final file = await sftp.open(
          remotePath,
          mode: SftpFileOpenMode.create |
              SftpFileOpenMode.truncate |
              SftpFileOpenMode.write,
        );
        try {
          await file.write(Stream.value(bytes));
        } finally {
          await file.close();
        }
      });

  /// Cari file/folder di seluruh VPS (dibatasi 80 hasil).
  Future<List<RemoteEntry>> search(String root, String query) =>
      _retry(() async {
        final safeRoot = root.trim().isEmpty ? '/' : root.trim();
        final pattern = '*${query.trim()}*';
        final raw = await ssh.run(
          'find ${SshService.quote(safeRoot)} -iname ${SshService.quote(pattern)} '
          "-printf '%y|%s|%p\\n' 2>/dev/null | head -80",
        );
        final entries = <RemoteEntry>[];
        for (final line in raw.split('\n')) {
          final parts = line.split('|');
          if (parts.length < 3) continue;
          final path = parts.sublist(2).join('|');
          if (path.isEmpty) continue;
          entries.add(
            RemoteEntry(
              name: path.split('/').last,
              path: path,
              isDir: parts[0] == 'd',
              size: int.tryParse(parts[1]),
            ),
          );
        }
        return entries;
      });

  Future<Uint8List> readBytes(String remotePath) => _retry(() async {
        final sftp = await _sftpClient();
        final file = await sftp.open(remotePath);
        try {
          return Uint8List.fromList(await file.readBytes());
        } finally {
          await file.close();
        }
      });

  Future<void> uploadBytes(
    Uint8List bytes,
    String remoteDir,
    String name,
  ) async {
    await prepareDirs();
    await _retry(() async {
      final remote = '$remoteDir/${SshService.quote(name)}';
      final sftp = await _sftpClient();
      final file = await sftp.open(
        remote,
        mode: SftpFileOpenMode.create |
            SftpFileOpenMode.truncate |
            SftpFileOpenMode.write,
      );
      try {
        await file.write(Stream.value(bytes));
      } finally {
        await file.close();
      }
    });
  }

  Future<void> downloadFile(String remotePath, String localPath) =>
      _retry(() async {
        final sftp = await _sftpClient();
        final sink = File(localPath).openWrite();
        try {
          await sftp.download(remotePath, sink, closeDestination: true);
        } catch (_) {
          try {
            await sink.close();
          } catch (_) {}
          rethrow;
        }
      });

  Future<String> readText(String remotePath) => _retry(() async {
        final sftp = await _sftpClient();
        final file = await sftp.open(remotePath);
        try {
          return utf8.decode(await file.readBytes(), allowMalformed: true);
        } finally {
          await file.close();
        }
      });

  /// Daftar file hasil. Kalau [since] diisi, hanya file yang lebih baru dari
  /// waktu itu yang dikembalikan supaya file lama tidak ikut muncul lagi.
  Future<List<RemoteEntry>> outputs({DateTime? since}) async {    await prepareDirs();
    if (since == null) return list(outputDir);
    final epoch = since.subtract(const Duration(seconds: 2)).millisecondsSinceEpoch ~/ 1000;
    final raw = await _retry(() async {
      final stamp = await ssh.run("date -d @$epoch '+%Y-%m-%d %H:%M:%S'");
      return ssh.run(
        'find ${SshService.quote(outputDir)} -maxdepth 1 -type f '
        "-newermt ${SshService.quote(stamp.trim())} "
        "-printf '%f|%s\\n' 2>/dev/null",
      );
    });
    final entries = <RemoteEntry>[];
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final parts = trimmed.split('|');
      if (parts.length < 2) continue;
      final name = parts[0];
      if (name.isEmpty) continue;
      entries.add(
        RemoteEntry(
          name: name,
          path: '$outputDir/$name',
          isDir: false,
          size: int.tryParse(parts[1]),
        ),
      );
    }
    return entries;
  }

  // ── Streaming transfer (progress / resume) ───────────────────────────────

  /// Unggah file lokal sambil melaporkan progres. [offset] dipakai untuk
  /// melanjutkan unggahan yang terputus: byte sebelum [offset] tidak dikirim
  /// ulang dan file remote tidak di-truncate.
  Future<void> uploadStream(
    String localPath,
    String remotePath, {
    required void Function(int bytesWritten) onProgress,
    required bool Function() canceled,
    int offset = 0,
  }) =>
      _retry(() async {
        final sftp = await _sftpClient();
        final file = await sftp.open(
          remotePath,
          mode: offset > 0
              ? SftpFileOpenMode.create | SftpFileOpenMode.write
              : SftpFileOpenMode.create |
                  SftpFileOpenMode.truncate |
                  SftpFileOpenMode.write,
        );
        try {
          late final SftpFileWriter writer;
          final source =
              File(localPath).openRead(offset).map(Uint8List.fromList);
          writer = file.write(
            source,
            offset: offset,
            onProgress: (written) {
              onProgress(offset + written);
              if (canceled()) writer.abort().ignore();
            },
          );
          await writer.done;
        } finally {
          await file.close();
        }
      });

  /// Unduh file remote dengan progres. Kalau [offset] > 0 dan file lokal ada,
  /// unduhan dilanjutkan dari byte tersebut (append) alih-alih mulai dari nol.
  Future<void> downloadStream(
    String remotePath,
    String localPath, {
    required void Function(int bytesWritten) onProgress,
    required bool Function() canceled,
    int offset = 0,
  }) =>
      _retry(() async {
        final sftp = await _sftpClient();
        final file = await sftp.open(remotePath);
        final target = File(localPath);
        var resumeAt = offset;
        if (resumeAt > 0 && !await target.exists()) resumeAt = 0;
        final raf = await target.open(
          mode: resumeAt > 0 ? FileMode.append : FileMode.write,
        );
        try {
          await for (final chunk in file.read(
            offset: resumeAt,
            onProgress: (read) => onProgress(resumeAt + read),
          )) {
            if (canceled()) {
              throw const TransferCanceledException();
            }
            await raf.writeFrom(chunk);
          }
        } finally {
          await raf.close();
          await file.close();
        }
      });

  // ── Archive manager ──────────────────────────────────────────────────────

  static const archiveExtensions = [
    '.tar.gz',
    '.tar.bz2',
    '.tar.xz',
    '.tgz',
    '.tbz2',
    '.txz',
    '.tar',
    '.zip',
    '.7z',
    '.gz',
    '.bz2',
    '.xz',
  ];

  static String? archiveExtension(String name) {
    final lower = name.toLowerCase();
    for (final ext in archiveExtensions) {
      if (lower.endsWith(ext)) return ext;
    }
    return null;
  }

  static bool isArchive(String name) => archiveExtension(name) != null;

  static bool isZip(String name) => name.toLowerCase().endsWith('.zip');

  Future<List<String>> archiveEntries(String remotePath) => _retry(() async {
        final lower = remotePath.toLowerCase();
        final String raw;
        if (lower.endsWith('.zip')) {
          raw = await ssh.run(
            'unzip -Z1 -- ${SshService.quote(remotePath)} 2>&1 || '
            'unzip -l -- ${SshService.quote(remotePath)} 2>&1',
          );
        } else if (lower.endsWith('.tar.gz') ||
            lower.endsWith('.tgz') ||
            lower.endsWith('.tar')) {
          raw = await ssh.run(
            'tar -tf ${SshService.quote(remotePath)} 2>&1',
          );
        } else if (lower.endsWith('.tar.bz2') ||
            lower.endsWith('.tbz2')) {
          raw = await ssh.run(
            'tar -tjf ${SshService.quote(remotePath)} 2>&1',
          );
        } else if (lower.endsWith('.tar.xz') || lower.endsWith('.txz')) {
          raw = await ssh.run(
            'tar -tJf ${SshService.quote(remotePath)} 2>&1',
          );
        } else if (lower.endsWith('.7z')) {
          raw = await ssh.run(
            '7z l -ba -- ${SshService.quote(remotePath)} 2>&1',
          );
        } else {
          throw ArgumentError('Format arsip belum didukung untuk daftar isi.');
        }
        return raw
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .take(400)
            .toList();
      });

  /// Ekstrak arsip ke [targetDir] (dibuat kalau belum ada).
  Future<String> extractArchive(String remotePath, String targetDir) =>
      _retry(() async {
        final lower = remotePath.toLowerCase();
        final target = _safePath(targetDir);
        final String command;
        if (lower.endsWith('.zip')) {
          command = 'unzip -o -q -- ${SshService.quote(remotePath)} '
              '-d ${SshService.quote(target)}';
        } else if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
          command = 'tar -xzf ${SshService.quote(remotePath)} '
              '-C ${SshService.quote(target)}';
        } else if (lower.endsWith('.tar.bz2') ||
            lower.endsWith('.tbz2')) {
          command = 'tar -xjf ${SshService.quote(remotePath)} '
              '-C ${SshService.quote(target)}';
        } else if (lower.endsWith('.tar.xz') || lower.endsWith('.txz')) {
          command = 'tar -xJf ${SshService.quote(remotePath)} '
              '-C ${SshService.quote(target)}';
        } else if (lower.endsWith('.tar')) {
          command = 'tar -xf ${SshService.quote(remotePath)} '
              '-C ${SshService.quote(target)}';
        } else if (lower.endsWith('.7z')) {
          command = '7z x -y -o${SshService.quote(target)} '
              '-- ${SshService.quote(remotePath)}';
        } else if (lower.endsWith('.gz')) {
          final name = remotePath.split('/').last;
          final out = '$target/${name.substring(0, name.length - 3)}';
          command = 'gunzip -c -- ${SshService.quote(remotePath)} '
              '> ${SshService.quote(out)}';
        } else if (lower.endsWith('.bz2') || lower.endsWith('.xz')) {
          throw ArgumentError(
            'Arsip tunggal .bz2/.xz belum didukung. Gunakan .tar.*',
          );
        } else {
          throw ArgumentError('Format arsip tidak didukung.');
        }
        final output = await ssh.run(
          'mkdir -p -- ${SshService.quote(target)} && $command 2>&1',
          includeStderr: true,
        );
        if (output.isNotEmpty &&
            output.toLowerCase().contains('error') &&
            !output.toLowerCase().contains('warning')) {
          throw StateError(output);
        }
        return 'Diekstrak ke $target';
      });

  /// Kompres [paths] menjadi satu arsip di [targetArchive].
  Future<String> compressArchive(
    List<String> paths,
    String targetArchive, {
    bool zip = false,
  }) =>
      _retry(() async {
        if (paths.isEmpty) throw ArgumentError('Tidak ada file yang dipilih.');
        final target = targetArchive.trim();
        if (target.isEmpty) throw ArgumentError('Nama arsip kosong.');
        final slash = target.lastIndexOf('/');
        final parent = slash <= 0 ? '/' : target.substring(0, slash);
        final name = slash < 0 ? target : target.substring(slash + 1);
        if (name.isEmpty || name.contains('/')) {
          throw ArgumentError('Nama arsip tidak valid.');
        }
        final names = <String>[];
        for (final path in paths) {
          final clean = path.trim();
          if (clean.isEmpty) continue;
          names.add(clean.split('/').last);
        }
        if (names.isEmpty) throw ArgumentError('Tidak ada file yang dipilih.');
        final quotedNames = names.map(SshService.quote).join(' ');
        final out = parent == '/' ? '/$name' : '$parent/$name';
        final command = zip
            ? 'cd ${SshService.quote(parent)} && zip -r -q ${SshService.quote(name)} $quotedNames'
            : 'tar -czf ${SshService.quote(out)} -C ${SshService.quote(parent)} $quotedNames';
        final output = await ssh.run('$command 2>&1', includeStderr: true);
        if (output.isNotEmpty &&
            output.toLowerCase().contains('error') &&
            !output.toLowerCase().contains('warning')) {
          throw StateError(output);
        }
        return out;
      });

  static String _safePath(String path) {
    final value = path.trim();
    if (value.isEmpty) throw ArgumentError('Path kosong.');
    if (value.contains('\x00')) throw ArgumentError('Path tidak valid.');
    return value;
  }
}

/// Dilempar saat pengguna membatalkan transfer.
class TransferCanceledException implements Exception {
  const TransferCanceledException();

  @override
  String toString() => 'Transfer dibatalkan.';
}
