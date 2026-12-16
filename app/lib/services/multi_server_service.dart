import '../data/models.dart';
import '../data/store.dart';
import 'server_probe.dart';
import 'ssh_service.dart';

/// Membuka koneksi SSH terpisah untuk setiap profil tersimpan, mengambil
/// metrik, lalu menutupnya lagi. Dipakai layar "Semua VPS".
class MultiServerService {
  final AppStore store;

  MultiServerService(this.store);

  Future<List<ServerSnapshot>> scan(
    List<ServerProfile> profiles, {
    int concurrency = 3,
    void Function(ServerSnapshot snapshot)? onEach,
  }) async {
    final results = <ServerSnapshot>[];
    for (var i = 0; i < profiles.length; i += concurrency) {
      final batch = profiles.skip(i).take(concurrency).toList();
      final snapshots = await Future.wait(batch.map(_probe));
      for (final snapshot in snapshots) {
        results.add(snapshot);
        onEach?.call(snapshot);
      }
    }
    return results;
  }

  Future<ServerSnapshot> _probe(ServerProfile profile) async {
    final ssh = SshService();
    try {
      await ssh.connect(profile, verifyHost: (_, __) async => false);
      final metrics = await ServerProbe(ssh).metrics();
      ssh.disconnect();
      final key = '${profile.host}:${profile.port}';
      try {
        await store.addHealth(
          key,
          HealthPoint(
            time: DateTime.now(),
            cpu: metrics.cpuPercent,
            mem: metrics.memPercent,
            disk: metrics.diskPercent,
          ),
        );
      } catch (_) {}
      return ServerSnapshot(
        profile: profile,
        metrics: metrics,
        time: DateTime.now(),
      );
    } catch (e) {
      ssh.disconnect();
      return ServerSnapshot(
        profile: profile,
        error: _friendly(e),
        time: DateTime.now(),
      );
    }
  }

  static String _friendly(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('auth') || text.contains('password')) {
      return 'Login ditolak. Periksa kredensial.';
    }
    if (text.contains('socket') ||
        text.contains('connection') ||
        text.contains('timeout') ||
        text.contains('refused')) {
      return 'Tidak bisa terhubung.';
    }
    if (text.contains('host key') || text.contains('verification')) {
      return 'Host key belum dipercaya. Buka server ini sekali dari layar login.';
    }
    return '$error';
  }
}
