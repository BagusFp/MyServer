import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import 'key_service.dart';

/// Koneksi SSH tunggal yang dipakai seluruh layar.
/// Kredensial tidak pernah ditulis ke log maupun UI setelah tersimpan.
class SshService {
  SSHClient? _client;
  ServerProfile? _profile;
  final List<SSHForwardChannel> _forwards = [];
  final List<StreamSubscription<dynamic>> _tunnelSubs = [];

  /// Dipanggil otomatis saat koneksi putus (errno 103 / connection abort).
  Future<bool> Function()? onReconnect;

  bool get isConnected => _client != null;
  ServerProfile? get profile => _profile;

  SSHClient get _required {
    final client = _client;
    if (client == null) throw StateError('Belum terhubung ke server.');
    return client;
  }

  /// Akses client mentah untuk SFTP / perintah streaming.
  SSHClient get rawClient => _required;

  /// Null kalau belum terhubung; dipakai untuk mendeteksi koneksi baru.
  SSHClient? get clientOrNull => _client;

  static bool _isConnectionError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('connection') ||
        text.contains('socket') ||
        text.contains('abort') ||
        text.contains('errno = 103') ||
        text.contains('broken pipe') ||
        text.contains('closed');
  }

  /// Server SSH membatasi jumlah kanal bersamaan (OpenSSH `MaxSessions`,
  /// default 10). Kalau aplikasi membuka terlalu banyak sesi sekaligus,
  /// server menolak dengan `SSHChannel OpenError(2: open failed)`.
  /// Batasi perintah pendek yang berjalan bersamaan dan beri jeda retry.
  static const _maxConcurrentCommands = 3;
  static const _maxChannelRetries = 3;
  int _activeCommands = 0;
  final List<Completer<void>> _commandWaiters = [];

  static bool _isChannelOpenError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('open failed') ||
        text.contains('open error') ||
        text.contains('resource shortage') ||
        text.contains('administratively prohibited') ||
        (text.contains('channel') && text.contains('open'));
  }

  Future<T> _withCommandSlot<T>(Future<T> Function() action) async {
    while (_activeCommands >= _maxConcurrentCommands) {
      final waiter = Completer<void>();
      _commandWaiters.add(waiter);
      await waiter.future;
    }
    _activeCommands++;
    try {
      return await action();
    } finally {
      _activeCommands--;
      if (_commandWaiters.isNotEmpty) {
        _commandWaiters.removeAt(0).complete();
      }
    }
  }

  Future<T> _retry<T>(Future<T> Function() action) async {
    var attempt = 0;
    while (true) {
      try {
        return await action();
      } catch (error) {
        if (_isChannelOpenError(error) && attempt < _maxChannelRetries) {
          attempt++;
          await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
          continue;
        }
        final callback = onReconnect;
        if (_isConnectionError(error) &&
            callback != null &&
            await callback()) {
          return action();
        }
        rethrow;
      }
    }
  }

  Future<void> connect(
    ServerProfile profile, {
    required Future<bool> Function(String type, String fingerprint) verifyHost,
  }) async {
    disconnect();

    final socket = await SSHSocket.connect(profile.host, profile.port);
    final prefs = await SharedPreferences.getInstance();
    final known = prefs.getStringList('known_hosts') ?? <String>[];

    Future<bool> accept(String type, Uint8List fingerprint) async {
      final fp = utf8.decode(fingerprint, allowMalformed: true);
      final savedKey = '${profile.host}:${profile.port}';
      for (final entry in known) {
        if (entry.startsWith('$savedKey ')) {
          return entry.substring(savedKey.length + 1) == fp;
        }
      }
      final approved = await verifyHost(type, fp);
      if (approved) {
        await prefs.setStringList('known_hosts', [
          ...known.where((e) => !e.startsWith('$savedKey ')),
          '$savedKey $fp',
        ]);
      }
      return approved;
    }

    final identities = profile.useKey ? await KeyService().identities() : const <SSHIdentity>[];
    final client = SSHClient(
      socket,
      username: profile.username,
      identities: identities,
      onPasswordRequest: () => profile.password,
      onVerifyHostKey: accept,
      handshakeTimeout: const Duration(seconds: 20),
      authTimeout: const Duration(seconds: 20),
    );

    try {
      await client.authenticated;
    } catch (_) {
      client.close();
      rethrow;
    }

    _client = client;
    _profile = profile;
  }

  Future<String> run(String command, {bool includeStderr = false}) =>
      _withCommandSlot(
        () => _retry(() async {
          final output = await _required
              .run(command, stderr: includeStderr)
              .timeout(const Duration(seconds: 25));
          return utf8.decode(output, allowMalformed: true).trim();
        }),
      );

  /// Perintah lama (apt upgrade, opencode run, analisis file AI) dengan
  /// timeout besar. Analisis dokumen bisa memakan waktu lebih dari 10 menit.
  Future<String> runLong(
    String command, {
    Duration timeout = const Duration(minutes: 20),
  }) =>
      _withCommandSlot(
        () => _retry(() async {
          final output =
              await _required.run(command, stderr: true).timeout(timeout);
          return utf8.decode(output, allowMalformed: true).trim();
        }),
      );

  /// Ganti password user SSH sekarang (root tidak perlu password lama).
  Future<String> changePassword(String newPassword) async {
    final session = await _required.execute('passwd ${_profile!.username}');
    session.stdin.add(utf8.encode('$newPassword\n$newPassword\n'));
    await session.stdin.close();
    final stdout = await _collect(session.stdout);
    final stderr = await _collect(session.stderr);
    await session.done.timeout(const Duration(seconds: 30));
    return '$stdout$stderr'.trim();
  }

  /// Jalankan perintah sebagai root lewat sudo. Password dikirim lewat stdin
  /// (bukan argv) agar tidak terlihat di daftar proses.
  Future<String> runSudo(
    String command, {
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final profile = _profile!;
    if (profile.username == 'root') return runLong(command, timeout: timeout);
    return _withCommandSlot(
      () => _retry(() async {
        final quoted = _shellQuote(command);
        if (profile.password.isEmpty) {
          final out = await _required
              .run('sudo -n bash -c $quoted 2>&1', stderr: true)
              .timeout(timeout);
          final text = utf8.decode(out, allowMalformed: true).trim();
          if (text.toLowerCase().contains('a password is required')) {
            return 'Sudo butuh password: isi password SSH di profil server '
                'atau izinkan NOPASSWD di sudoers.\n$text';
          }
          return text;
        }
        final session = await _required.execute('sudo -S -p "" bash -c '
            '$quoted 2>&1');
        session.stdin.add(utf8.encode('${profile.password}\n'));
        await session.stdin.close();
        final stdout = await _collect(session.stdout).timeout(timeout);
        final stderr = await _collect(session.stderr).timeout(timeout);
        try {
          await session.done.timeout(const Duration(seconds: 8));
        } catch (_) {}
        final result = '$stdout$stderr'.trim();
        return result;
      }),
    );
  }

  /// Buka kanal perintah yang tetap hidup (mis. `journalctl -f`,
  /// `tail -F`, `docker logs -f`). Pemanggil wajib menutup hasilnya.
  Future<RemoteCommand> streamCommand(
    String command, {
    bool includeStderr = true,
  }) =>
      _retry(() async {
        final session = await _required.execute(command);
        final controller = StreamController<String>();
        final subscriptions = <StreamSubscription<Uint8List>>[];

        void forward(Uint8List chunk) {
          if (controller.isClosed) return;
          controller.add(utf8.decode(chunk, allowMalformed: true));
        }

        subscriptions.add(session.stdout.listen(
          forward,
          onError: controller.addError,
        ));
        if (includeStderr) {
          subscriptions.add(session.stderr.listen(
            forward,
            onError: controller.addError,
          ));
        }
        unawaited(session.done.then((_) {
          if (!controller.isClosed) controller.close();
        }));

        return RemoteCommand(
          stream: controller.stream,
          close: () async {
            for (final sub in subscriptions) {
              await sub.cancel();
            }
            if (!controller.isClosed) await controller.close();
            try {
              session.close();
            } catch (_) {}
          },
        );
      });

  /// Jalankan perintah systemd. Untuk user non-root, password dikirim lewat
  /// stdin (bukan argv) agar tidak terlihat di `ps`.
  Future<String> systemctl(String action, String unit) async {
    final command = 'systemctl $action ${_shellQuote(unit)} 2>&1';
    final profile = _profile!;
    if (profile.username == 'root') return run(command);

    final session = await _required.execute('sudo -S -p "" $command');
    session.stdin.add(utf8.encode('${profile.password}\n'));
    await session.stdin.close();
    final stdout = await _collect(session.stdout);
    final stderr = await _collect(session.stderr);
    await session.done;
    final result = '$stdout$stderr'.trim();
    return result.isEmpty ? 'Perintah dijalankan.' : result;
  }

  Future<String> readLog(String unit, {int lines = 80}) async {
    return run(
      'journalctl -u ${_shellQuote(unit)} -n $lines --no-pager 2>&1 || tail -n $lines /var/log/syslog 2>&1',
      includeStderr: true,
    );
  }

  Future<SSHSession> openShell({SSHPtyConfig? pty}) =>
      _retry(() => _required.shell(pty: pty));

  /// Membuka port lokal yang diteruskan ke port di VPS (seperti `ssh -L`).
  Future<TunnelHandle> openTunnel(String remoteHost, int remotePort) =>
      _retry(() async {
    _required;
    final server = await ServerSocket.bind('127.0.0.1', 0);

    Future<SSHForwardChannel> openForward() async {
      var attempt = 0;
      while (true) {
        final client = _client;
        if (client == null) throw StateError('Koneksi SSH terputus.');
        try {
          return await client.forwardLocal(remoteHost, remotePort);
        } catch (error) {
          if (_isChannelOpenError(error) && attempt < _maxChannelRetries) {
            attempt++;
            await Future<void>.delayed(Duration(milliseconds: 150 * attempt));
            continue;
          }
          rethrow;
        }
      }
    }

    void onSocket(Socket socket) async {
      SSHForwardChannel? forward;
      StreamSubscription<Uint8List>? inputSub;
      StreamSubscription<Uint8List>? outputSub;

      void cleanup() {
        if (inputSub != null) _tunnelSubs.remove(inputSub);
        if (outputSub != null) _tunnelSubs.remove(outputSub);
        if (forward != null) _forwards.remove(forward);
      }

      try {
        forward = await openForward();
        _forwards.add(forward);
        inputSub = socket.listen(
          (data) {
            try {
              forward!.sink.add(data);
            } catch (_) {}
          },
          onError: (_) {
            forward?.sink.close();
            cleanup();
          },
          onDone: () {
            forward?.sink.close();
            cleanup();
          },
          cancelOnError: true,
        );
        outputSub = forward.stream.listen(
          (data) {
            try {
              socket.add(data);
            } catch (_) {
              forward?.close();
            }
          },
          onError: (_) {
            socket.destroy();
            cleanup();
          },
          onDone: () {
            socket.close();
            cleanup();
          },
          cancelOnError: true,
        );
        _tunnelSubs.addAll([inputSub, outputSub]);
      } catch (_) {
        cleanup();
        socket.destroy();
      }
    }

    final serverSub = server.listen(onSocket);
    return TunnelHandle(server, serverSub);
  });

  static String quote(String value) => _shellQuote(value);

  static String _shellQuote(String value) {
    if (RegExp(r'^[A-Za-z0-9_.@:\-/]+$').hasMatch(value)) return value;
    return "'${value.replaceAll("'", "'\\''")}'";
  }

  static Future<String> _collect(Stream<Uint8List> stream) async {
    final buffer = StringBuffer();
    await for (final chunk in stream) {
      buffer.write(utf8.decode(chunk, allowMalformed: true));
    }
    return buffer.toString();
  }

  void disposeTunnels() {
    for (final sub in _tunnelSubs) {
      sub.cancel();
    }
    _tunnelSubs.clear();
    for (final forward in _forwards) {
      forward.close();
    }
    _forwards.clear();
  }

  void disconnect() {
    disposeTunnels();
    _client?.close();
    _client = null;
    _profile = null;
  }
}

/// Kanal perintah yang masih berjalan. [close] harus dipanggil saat UI
/// berhenti menonton agar channel SSH tidak bocor.
class RemoteCommand {
  final Stream<String> stream;
  final Future<void> Function() _close;
  bool _closed = false;

  RemoteCommand({required this.stream, required Future<void> Function() close})
      : _close = close;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _close();
  }
}

class TunnelHandle {
  final ServerSocket _server;
  final StreamSubscription<Socket> _subscription;

  TunnelHandle(this._server, this._subscription);

  int get port => _server.port;
  String get url => 'http://127.0.0.1:$port/';

  void close() {
    _subscription.cancel();
    _server.close();
  }
}
