import 'ssh_service.dart';

/// Permission mengikuti user SSH di server (root vs non-root, sudo, grup).
/// Bukan role app lokal: sumber kebenaran adalah server.
class ServerPermissions {
  final String user;
  final int uid;
  final List<String> groups;
  final bool isRoot;
  final bool hasSudo; // binary sudo ada
  final bool canSudoNopass; // sudo -n true berhasil
  final bool connected;

  const ServerPermissions({
    this.user = '',
    this.uid = -1,
    this.groups = const [],
    this.isRoot = false,
    this.hasSudo = false,
    this.canSudoNopass = false,
    this.connected = false,
  });

  const ServerPermissions.unknown() : this();

  /// Bisa menjalankan aksi sistem (edit system file, service, dll.).
  bool get canEditSystem => isRoot || canSudo;
  bool get canSudo => isRoot || canSudoNopass;
  bool get canManageServices => isRoot || canSudo;
  bool get canManageDocker => isRoot || canSudo || groups.contains('docker');
  bool get canInstallPackages => isRoot || canSudo;
  bool get canModifySystemFiles => isRoot || canSudo;

  /// Label peran singkat.
  String get role => isRoot ? 'root' : (canSudo ? 'sudo' : 'user');

  String get label => connected ? '$user ($role)' : 'tidak terhubung';

}

class PermissionsService {
  final SshService ssh;
  const PermissionsService(this.ssh);

  Future<ServerPermissions> detect() async {
    if (!ssh.isConnected) return const ServerPermissions.unknown();
    try {
      final user = (await ssh.run('id -un')).trim();
      final uidRaw = (await ssh.run('id -u')).trim();
      final uid = int.tryParse(uidRaw) ?? -1;
      final groupsRaw = (await ssh.run('id -Gn')).trim();
      final groups =
          groupsRaw.split(RegExp(r'\s+')).where((g) => g.isNotEmpty).toList();
      final hasSudo =
          (await ssh.run('command -v sudo >/dev/null 2>&1 && echo yes || echo no'))
                  .trim() ==
              'yes';
      final canSudoNopass =
          (await ssh.run('sudo -n true 2>/dev/null && echo yes || echo no'))
                  .trim() ==
              'yes';
      return ServerPermissions(
        user: user,
        uid: uid,
        groups: groups,
        isRoot: uid == 0,
        hasSudo: hasSudo,
        canSudoNopass: canSudoNopass,
        connected: true,
      );
    } catch (_) {
      return const ServerPermissions.unknown();
    }
  }
}
