import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/app_version.dart';
import '../services/config_transfer.dart';
import '../services/key_service.dart';
import '../services/hermes_api.dart';
import '../services/hermes_store.dart';
import '../services/pin_service.dart';
import '../services/platform_service.dart';
import '../services/ssh_service.dart';
import '../state/app_state.dart';
import 'hermes_settings_screen.dart';
import 'settings/server_settings_screen.dart';
import 'theme_preview_screen.dart';
import '../core/confirm.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _keys = KeyService();
  final _search = TextEditingController();
  bool _hasKey = false;
  String _query = '';
  String _version = '';
  String _buildNumber = '';
  final _hermesStore = HermesStore();
  HermesStatus? _hermes;

  @override
  void initState() {
    super.initState();
    _loadKey();
    _loadVersion();
    _loadAiAgents();
  }

  Future<void> _loadAiAgents() async {
    final state = context.read<AppState>();
    final serverId = state.serverKey ?? state.profile?.host;
    final cached = await _hermesStore.loadStatus(serverId);
    if (!mounted) return;
    if (cached != null && cached.installed) {
      setState(() => _hermes = cached);
      return;
    }
    if (!state.isConnected) return;
    final api = HermesApi(state.ssh);
    final status = await api.status();
    if (status.installed) {
      await _hermesStore.saveStatus(serverId, status);
    }
    if (!mounted) return;
    setState(() => _hermes = status);
  }

  Future<void> _installHermes() async {
    final state = context.read<AppState>();
    if (!state.isConnected) {
      snack(context, L10n.t('common.failed', {'error': 'Tidak ada server terhubung'}));
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const HermesSettingsScreen()),
    );
    if (mounted) _loadAiAgents();
  }

  Future<void> _loadVersion() async {
    await AppVersion.load();
    if (!mounted) return;
    setState(() {
      _version = AppVersion.version;
      _buildNumber = AppVersion.buildNumber;
    });
  }

  /// Versi runtime dari pubspec.yaml + build number.
  String get _appVersion {
    final v = _version.isEmpty ? '…' : _version;
    final b = _buildNumber.isEmpty ? '' : '+$_buildNumber';
    return '$v$b';
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadKey() async {
    final has = await _keys.hasKey();
    if (mounted) setState(() => _hasKey = has);
  }

  Future<void> _installKey() async {
    try {
      final line = await _keys.publicKeyLine();
      final quoted = SshService.quote(line);
      final output = await context.read<AppState>().ssh.run(
            'mkdir -p ~/.ssh && chmod 700 ~/.ssh && '
            '(grep -qF $quoted ~/.ssh/authorized_keys 2>/dev/null || echo $quoted >> ~/.ssh/authorized_keys); '
            'chmod 600 ~/.ssh/authorized_keys; echo OK',
          );
      if (!mounted) return;
      snack(context, 'SSH key terpasang $output');
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Gagal: $e');
    }
  }

  Future<void> _copyPublicKey() async {
    try {
      final line = await _keys.publicKeyLine();
      await Clipboard.setData(ClipboardData(text: line));
      if (mounted) {
        snack(context, 'Public key disalin.');
      }
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Gagal: $e');
    }
  }

  Future<void> _pickTheme() async {
    final state = context.read<AppState>();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final current = state.themeId;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.t('theme.pickTitle'),
                  style: ctx.theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  L10n.t('theme.pickHint'),
                  style: ctx.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.1,
                  children: [
                    for (final preset in AppThemes.all)
                      _ThemeTile(
                        preset: preset,
                        selected: preset.id == current,
                        onTap: () {
                          Navigator.pop(ctx);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ThemePreviewScreen(themeId: preset.id),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
              ),
            ),
          ),
        );
      },
    );
  }

  static const _accentOptions = <Color>[
    Palette.tangerine,
    Color(0xFF2C7DA0),
    Palette.pine,
    Palette.rose,
    Palette.lavender,
    Palette.mint,
    Color(0xFFE86FA6),
    Color(0xFFF4C542),
    Color(0xFF4C6FBF),
    Color(0xFF2AA84A),
    Color(0xFF8E6CEF),
    Color(0xFF00A6A6),
  ];

  Future<void> _pickAccent() async {
    final state = context.read<AppState>();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final current = state.customAccent;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.t('settings.accent'),
                  style: ctx.theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  L10n.t('settings.accentSub'),
                  style: ctx.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _AccentDot(
                      color: state.dark ? Palette.cream : Palette.ink,
                      label: L10n.t('theme.followPreset'),
                      selected: current == null,
                      onTap: () async {
                        await state.setCustomAccent(null);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                    for (final color in _accentOptions)
                      _AccentDot(
                        color: color,
                        label: _hex(color),
                        selected: current == color.toARGB32(),
                        onTap: () async {
                          await state.setCustomAccent(color.toARGB32());
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _hex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  Future<void> _pickFont() async {
    final state = context.read<AppState>();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.t('settings.font'),
                  style: ctx.theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  L10n.t('settings.fontSub'),
                  style: ctx.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final id in AppFonts.all)
                  RadioListTile<String>(
                    value: id,
                    groupValue: state.fontPair,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      L10n.t('font.$id'),
                      style: AppFonts.display(id).copyWith(fontSize: 15),
                    ),
                    subtitle: Text(
                      'The quick brown fox · 1234567890',
                      style: AppFonts.body(id).copyWith(
                        fontSize: 11.5,
                        color: ctx.theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    onChanged: (value) async {
                      if (value == null) return;
                      await state.setFontPair(value);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickLanguage() async {    final state = context.read<AppState>();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: ctx.surface,
        title: Text(L10n.t('settings.language')),
        children: [
          RadioListTile<String>(
            value: 'id',
            groupValue: state.language,
            title: const Text('Bahasa Indonesia'),
            onChanged: (v) => Navigator.pop(ctx, v),
          ),
          RadioListTile<String>(
            value: 'en',
            groupValue: state.language,
            title: const Text('English'),
            onChanged: (v) => Navigator.pop(ctx, v),
          ),
        ],
      ),
    );
    if (picked != null) await state.setLanguage(picked);
  }

  Future<void> _pickBackupTime() async {
    final state = context.read<AppState>();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: state.backupHour, minute: state.backupMinute),
      helpText: L10n.t('settings.backupSchedule'),
    );
    if (picked == null) return;
    await state.setBackupTime(picked.hour, picked.minute);
  }

  Future<void> _ensureOutputFolder() async {
    final ok = await PlatformService.ensureOutputFolder();
    if (!mounted) return;
    snack(context, ok
            ? L10n.t('ai.outputFolderReady')
            : L10n.t('ai.outputSaveFailed'));
  }

Future<void> _editServerNote() async {
    final state = context.read<AppState>();
    final key = state.serverKey ?? '';
    final controller = TextEditingController(
      text: await state.store.loadServerNote(key),
    );
    if (!mounted) return;
    final saved = await confirmRisk(context, title: L10n.t('ai.noteTitle'), cancelLabel: L10n.t('common.cancel'), confirmLabel: L10n.t('common.save'), destructive: false, bodyWidget: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(L10n.t('ai.noteHint'), style: context.theme.textTheme.bodySmall), const SizedBox(height: 12), TextField(controller: controller, autofocus: true, maxLines: 5, maxLength: 1200, decoration: InputDecoration(hintText: 'Production VPS, jangan restart nginx…', fillColor: context.surfaceAlt)),]),);
    if (saved != true || !mounted) return;
    await state.store.saveServerNote(key, controller.text);
    if (!mounted) return;
    snack(context, L10n.t('ai.noteSaved'));
  }

  Future<void> _changePassword() async {
    final first = TextEditingController();
    final second = TextEditingController();
    final saved = await confirmRisk(context, title: 'Ganti password SSH', cancelLabel: 'Batal', confirmLabel: 'Simpan', destructive: false, bodyWidget: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: first, obscureText: true, decoration: const InputDecoration(labelText: 'Password baru')), const SizedBox(height: 12), TextField(controller: second, obscureText: true, decoration: const InputDecoration(labelText: 'Ulangi password baru')),]),);
    if (saved != true || !mounted) return;
    if (first.text.isEmpty || first.text != second.text) {
      if (mounted) {
        snack(context, 'Password tidak sama / kosong.');
      }
      return;
    }
    final state = context.read<AppState>();
    try {
      final output = await state.ssh.changePassword(first.text);
      final profile = state.profile?.copyWith(password: first.text);
      if (profile != null) await state.store.saveProfile(profile);
      if (!mounted) return;
      snack(context, output.isEmpty ? 'Password berhasil diganti.' : output,);
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Gagal: $e');
    }
  }

  List<_SettingsGroup> _groups(AppState state) {
    return [
      _SettingsGroup(
        title: L10n.t('settings.group.server'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.serverSettings'),
            subtitle: L10n.t('settings.serverSettingsSub'),
            icon: Icons.tune_rounded,
            color: Palette.tangerineDeep,
            keywords: 'server profile nama grup warna model',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => const ServerSettingsScreen()),
            ),
          ),
          _SettingsEntry(
            title: L10n.t('settings.serverNote'),
            subtitle: L10n.t('settings.serverNoteSub'),
            icon: Icons.note_alt_rounded,
            color: Palette.pine,
            keywords: 'catatan konteks ai note server prompt',
            onTap: _editServerNote,
          ),
          _SettingsEntry(
            title: L10n.t('settings.rediscover'),
            subtitle: L10n.t('settings.rediscoverSub'),
            icon: Icons.radar_rounded,
            color: Palette.tangerineDeep,
            keywords: 'scan discovery layanan web',
            onTap: () async {
              await state.rediscover();
              if (!mounted) return;
              snack(context, 'Deteksi ulang selesai.');
            },
          ),
          _SettingsEntry(
            title: L10n.t('ops.title'),
            subtitle: L10n.t('ops.subtitle'),
            icon: Icons.monitor_heart_rounded,
            color: Palette.sky,
            keywords: 'alat server tools log docker proses process terminal',
            onTap: () => Navigator.of(context).pushNamed('/ops'),
          ),
          _SettingsEntry(
            title: L10n.t('settings.disconnect'),
            subtitle: '${state.profile?.username ?? '-'}@${state.profile?.address ?? '-'}',
            icon: Icons.logout_rounded,
            color: Palette.rose,
            keywords: 'putus ganti server logout',
            onTap: () {
              state.disconnect();
              Navigator.of(context).pushReplacementNamed('/connect');
            },
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('settings.group.appearance'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.theme'),
            subtitle: L10n.t('theme.${state.themeId}'),
            icon: Icons.auto_awesome_rounded,
            color: Palette.lavender,
            keywords: 'tema theme warna palet palette warna latar',
            onTap: _pickTheme,
          ),
          _SettingsEntry(
            title: L10n.t('settings.accent'),
            subtitle: state.customAccent == null
                ? L10n.t('theme.followPreset')
                : _hex(Color(state.customAccent!)),
            icon: Icons.color_lens_rounded,
            color: Palette.rose,
            keywords: 'aksen accent warna utama custom',
            onTap: _pickAccent,
          ),
          _SettingsEntry(
            title: L10n.t('settings.font'),
            subtitle: L10n.t('font.${state.fontPair}'),
            icon: Icons.text_fields_rounded,
            color: Palette.lavender,
            keywords: 'font huruf tipografi typography',
            onTap: _pickFont,
          ),
          _SettingsEntry(
            title: L10n.t('settings.dark'),
            icon: state.dark
                ? Icons.dark_mode_rounded
                : Icons.light_mode_rounded,
            color: Palette.pine,
            keywords: 'gelap terang tema dark light',
            switchValue: state.dark,
            onSwitch: state.setDark,
          ),
          _SettingsEntry(
            title: L10n.t('settings.dynamicColor'),
            subtitle: L10n.t('settings.dynamicColorSub'),
            icon: Icons.palette_rounded,
            color: Palette.tangerineDeep,
            keywords: 'warna dinamis material you wallpaper',
            switchValue: state.dynamicColor,
            onSwitch: state.setDynamicColor,
          ),
          _SettingsEntry(
            title: L10n.t('settings.language'),
            subtitle: L10n.languageName,
            icon: Icons.translate_rounded,
            color: Palette.tangerineDeep,
            keywords: 'bahasa language indonesia english',
            onTap: _pickLanguage,
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('settings.group.security'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.pinLock'),
            subtitle: L10n.t('settings.pinSub'),
            icon: Icons.pin_rounded,
            color: Palette.rose,
            keywords: 'pin kunci lock keamanan',
            onTap: () => Navigator.of(context).pushNamed('/settings/pin'),
          ),
          _SettingsEntry(
            title: L10n.t('settings.sshKey'),
            subtitle: _hasKey
                ? L10n.t('settings.sshKeyOn')
                : L10n.t('settings.sshKeyOff'),
            icon: Icons.vpn_key_rounded,
            color: Palette.tangerineDeep,
            keywords: 'ssh key ed25519',
            trailing: _StatusDot(active: _hasKey),
          ),
          _SettingsEntry(
            title: L10n.t('settings.installKey'),
            subtitle: L10n.t('settings.installKeySub'),
            icon: Icons.upload_rounded,
            color: Palette.pine,
            keywords: 'pasang install key authorized_keys',
            onTap: _hasKey ? _installKey : null,
          ),
          _SettingsEntry(
            title: L10n.t('settings.copyKey'),
            icon: Icons.copy_rounded,
            color: Palette.pine,
            keywords: 'salin copy public key',
            onTap: _hasKey ? _copyPublicKey : null,
          ),
          _SettingsEntry(
            title: L10n.t('settings.password'),
            subtitle: L10n.t('settings.passwordSub'),
            icon: Icons.password_rounded,
            color: Palette.pine,
            keywords: 'ganti password ssh',
            onTap: _changePassword,
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('panel.control'),
        entries: [
          _SettingsEntry(
            title: L10n.t('panel.permissions'),
            subtitle: state.permissions.label,
            icon: Icons.verified_user_rounded,
            color: Palette.pine,
            keywords: 'permission role root sudo user izin akses',
            trailing: IconButton(
              tooltip: L10n.t('common.refresh'),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              onPressed: state.isConnected ? () => state.refreshPermissions() : null,
            ),
            onTap: state.isConnected ? () => state.refreshPermissions() : null,
          ),
          _SettingsEntry(
            title: L10n.t('panel.roleRoot'),
            subtitle: state.permissions.isRoot
                ? L10n.t('panel.roleRootOn')
                : L10n.t('panel.roleRootOff'),
            icon: state.permissions.isRoot
                ? Icons.admin_panel_settings_rounded
                : Icons.person_rounded,
            color: Palette.tangerineDeep,
            keywords: 'root admin role permission',
            onTap: state.isConnected ? () => state.refreshPermissions() : null,
          ),
          _SettingsEntry(
            title: L10n.t('panel.roleSudo'),
            subtitle: state.permissions.canSudo
                ? L10n.t('panel.roleSudoOn')
                : L10n.t('panel.roleSudoOff'),
            icon: Icons.key_rounded,
            color: Palette.sky,
            keywords: 'sudo permission',
            onTap: state.isConnected ? () => state.refreshPermissions() : null,
          ),
          _SettingsEntry(
            title: L10n.t('settings.sshKey'),
            subtitle: state.profile?.useKey == true
                ? L10n.t('settings.sshKeyOn')
                : L10n.t('settings.sshKeyOff'),
            icon: Icons.vpn_key_rounded,
            color: Palette.pine,
            keywords: 'ssh key key auth',
            trailing: _StatusDot(active: state.profile?.useKey == true && _hasKey),
          ),
          _SettingsEntry(
            title: L10n.t('panel.pinLockout'),
            subtitle: L10n.t('panel.pinLockoutSub', {'n': '${PinService.maxAttempts}'}),
            icon: Icons.lock_clock_rounded,
            color: Palette.rose,
            keywords: 'rate limit lockout pin',
          ),
          _SettingsEntry(
            title: L10n.t('panel.importLockout'),
            subtitle: L10n.t('panel.importLockoutSub', {'n': '${ConfigTransfer.maxImportAttempts}'}),
            icon: Icons.shield_rounded,
            color: Palette.tangerineDeep,
            keywords: 'rate limit lockout impor',
          ),
          _SettingsEntry(
            title: L10n.t('panel.audit'),
            subtitle: L10n.t('panel.auditSub'),
            icon: Icons.history_rounded,
            color: Palette.tangerineDeep,
            keywords: 'audit log',
            onTap: () => Navigator.of(context).pushNamed('/audit'),
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('settings.group.ai'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.aiHermes'),
            subtitle: _hermes?.installed == true
                ? L10n.t('settings.aiHermesInstalled',
                    {'version': _hermes!.version})
                : L10n.t('settings.aiHermesMissing'),
            icon: Icons.smart_toy_rounded,
            color: Palette.lavender,
            keywords: 'hermes agent nousresearch install pasang ai',
            trailing: _hermes?.installed == true
                ? const Icon(Icons.chevron_right_rounded)
                : const Icon(Icons.download_rounded),
            onTap: _installHermes,
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('settings.group.data'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.widget'),
            subtitle: L10n.t('settings.widgetSub'),
            icon: Icons.widgets_rounded,
            color: Palette.pine,
            keywords: 'widget layar utama server interval',
            onTap: () => Navigator.of(context).pushNamed('/settings/widget'),
          ),
          _SettingsEntry(
            title: L10n.t('settings.notifications'),
            subtitle: L10n.t('settings.notificationsSub'),
            icon: Icons.notifications_active_rounded,
            color: Palette.pine,
            keywords: 'notifikasi alert cpu disk memori jam tenang',
            onTap: () =>
                Navigator.of(context).pushNamed('/settings/notifications'),
          ),
          _SettingsEntry(
            title: L10n.t('push.title'),
            subtitle: L10n.t('push.subtitle'),
            icon: Icons.send_rounded,
            color: Palette.tangerineDeep,
            keywords: 'push alert ntfy telegram webhook',
            onTap: () => Navigator.of(context).pushNamed('/settings/push'),
          ),
          _SettingsEntry(
            title: 'Monitoring latar belakang',
            subtitle:
                'Interval ${state.monitorIntervalMinutes} menit • '
                'ambang CPU ${state.cpuThreshold}%, disk ${state.diskThreshold}%',
            icon: Icons.monitor_heart_rounded,
            color: Palette.sky,
            keywords: 'monitoring latar belakang background interval ambang '
                'threshold cpu disk memori ssl alert',
            onTap: () =>
                Navigator.of(context).pushNamed('/settings/monitoring'),
          ),
          _SettingsEntry(
            title: 'Audit log lokal',
            subtitle: 'Riwayat aksi berisiko di perangkat ini',
            icon: Icons.history_rounded,
            color: Palette.tangerineDeep,
            keywords: 'audit log riwayat aktivitas keamanan lokal',
            onTap: () => Navigator.of(context).pushNamed('/audit'),
          ),
          _SettingsEntry(
            title: L10n.t('settings.outputFolder'),
            subtitle: L10n.t('ai.outputFolder'),
            icon: Icons.folder_rounded,
            color: Palette.pine,
            keywords: 'folder download output ai file hasil',
            onTap: _ensureOutputFolder,
          ),
          _SettingsEntry(
            title: L10n.t('settings.backupSchedule'),
            subtitle:
                '${state.backupHour.toString().padLeft(2, '0')}:${state.backupMinute.toString().padLeft(2, '0')}',
            icon: Icons.schedule_rounded,
            color: Palette.tangerineDeep,
            keywords: 'backup jadwal waktu',
            onTap: _pickBackupTime,
          ),
        ],
      ),
      _SettingsGroup(
        title: L10n.t('settings.group.maintenance'),
        entries: [
          _SettingsEntry(
            title: L10n.t('settings.diagnostics'),
            subtitle: L10n.t('settings.diagnosticsSub'),
            icon: Icons.monitor_heart_rounded,
            color: Palette.pine,
            keywords: 'diagnostik log latensi opencode storage',
            onTap: () => Navigator.of(context).pushNamed('/settings/diagnostics'),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final query = _query.trim().toLowerCase();
    final groups = _groups(state)
        .map((group) => group.filter(query))
        .where((group) => group.entries.isNotEmpty)
        .toList();

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: context.background,
            surfaceTintColor: Colors.transparent,
            title: Text(L10n.t('settings.title')),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(58),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: L10n.t('settings.searchHint'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: L10n.t('common.close'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
              ),
            ),
          ),
          if (query.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                child: _ServerHero(state: state),
              ),
            ),
          if (groups.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.search_off_rounded,
                          size: 48, color: Palette.inkSoft),
                      const SizedBox(height: 10),
                      Text(L10n.t('settings.noResults')),
                    ],
                  ),
                ),
              ),
            )
          else
            for (final group in groups) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: SectionHeader(
                    title: group.title,
                    action: group.action,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SoftCard(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Column(
                      children: [
                        for (var i = 0; i < group.entries.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          group.entries[i].build(context),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 40),
              child: Text(
                L10n.t('settings.footer', {'version': _appVersion}),
                textAlign: TextAlign.center,
                style: context.theme.textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServerHero extends StatelessWidget {
  const _ServerHero({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final profile = state.profile;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colorForProfile(profile?.colorKey ?? 'tangerine'),
                  shape: BoxShape.circle,
                  border: Border.all(color: Palette.neoBorder, width: 2.5),
                ),
                child: const Icon(Icons.dns_rounded, color: Palette.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile?.name ?? 'VPS',
                        style: context.theme.textTheme.titleMedium),
                    Text(
                      '${profile?.username ?? '-'}@${profile?.address ?? '-'}'
                      '  •  ${profile?.group ?? 'Umum'}',
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: L10n.t('settings.serverSettings'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const ServerSettingsScreen()),
                ),
                icon: const Icon(Icons.edit_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeroPill(
                icon: Icons.smart_toy_rounded,
                label: profile?.defaultModel.isEmpty ?? true
                    ? L10n.t('ai.noModel')
                    : profile!.defaultModel,
              ),
              const SizedBox(width: 8),
              _HeroPill(
                icon: Icons.schedule_rounded,
                label:
                    '${state.backupHour.toString().padLeft(2, '0')}:${state.backupMinute.toString().padLeft(2, '0')}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: context.isDark ? Palette.surfaceDarkAlt : Palette.cream,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Palette.neoBorder, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: active ? Palette.neoGreen : Palette.creamDeep,
        shape: BoxShape.circle,
        border: Border.all(color: Palette.neoBorder, width: 1.5),
      ),
    );
  }
}

class _SettingsGroup {
  _SettingsGroup({
    required this.title,
    required this.entries,
    this.action,
  });

  final String title;
  final List<_SettingsEntry> entries;
  final Widget? action;

  _SettingsGroup filter(String query) {
    if (query.isEmpty) return this;
    final matched = entries
        .where((entry) =>
            entry.title.toLowerCase().contains(query) ||
            (entry.subtitle ?? '').toLowerCase().contains(query) ||
            entry.keywords.toLowerCase().contains(query))
        .toList();
    return _SettingsGroup(title: title, entries: matched, action: action);
  }
}

class _SettingsEntry {
  _SettingsEntry({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.color,
    this.keywords = '',
    this.onTap,
    this.trailing,
    this.switchValue,
    this.onSwitch,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final String keywords;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;

  Widget build(BuildContext context) {
    if (onSwitch != null && switchValue != null) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, color: color),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        value: switchValue!,
        onChanged: onSwitch,
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
      enabled: onTap != null || trailing != null,
    );
  }
}

/// Kartu pilihan tema dengan pratinjau gradasi dan ceklis.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? preset.seed : context.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: preset.brandGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: selected
                    ? const Icon(Icons.check_rounded,
                        size: 18, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  L10n.t('theme.${preset.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: context.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? context.text : context.border,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    size: 22,
                    color: color.computeLuminance() > 0.6
                        ? Palette.ink
                        : Colors.white,
                  )
                : null,
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: selected ? context.text : context.textSoft,
            ),
          ),
        ],
      ),
    );
  }
}
