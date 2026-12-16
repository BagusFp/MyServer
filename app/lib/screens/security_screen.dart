import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/firewall_service.dart';
import '../services/monitor_services.dart';
import '../state/app_state.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  SecurityReport? _report;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final report = await SecurityService(state.ssh).run();
    if (!mounted) return;
    setState(() {
      _report = report;
      _loading = false;
    });
  }

  Color get _scoreColor {
    final score = _report?.riskScore ?? 0;
    if (score >= 80) return Palette.pine;
    if (score >= 55) return Palette.tangerineDeep;
    return Palette.rose;
  }

  void _toast(String text) {
    if (!mounted) return;
    snack(context, text);
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _toast('Disalin ke clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel keamanan'),
        actions: [
          IconButton(
            tooltip: 'Periksa ulang',
            onPressed: _loading ? null : _run,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _run,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const PageHeader(
              eyebrow: 'Firewall, SSH, brute force',
              title: 'Panel keamanan',
              subtitle: 'UFW, fail2ban, login gagal, port terbuka, update.',
              icon: Icons.shield_rounded,
              accent: Palette.rose,
            ),
            const SizedBox(height: 20),
            if (_loading)
              const SkeletonCard(lines: 3)
            else if (report?.error != null)
              SoftCard(
                padding: const EdgeInsets.all(16),
                color: Palette.rose.withValues(alpha: 0.10),
                child: Text(
                  report!.error!,
                  style: const TextStyle(color: Palette.rose),
                ),
              )
            else if (report != null) ...[
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      height: 78,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 78,
                            height: 78,
                            child: CircularProgressIndicator(
                              value: report.riskScore / 100,
                              strokeWidth: 8,
                              backgroundColor: context.border,
                              color: _scoreColor,
                            ),
                          ),
                          Text(
                            '${report.riskScore}',
                            style: context.theme.textTheme.titleLarge?.copyWith(
                              color: _scoreColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report.riskScore >= 80
                                ? 'Konfigurasi cukup aman'
                                : report.riskScore >= 55
                                    ? 'Ada celah yang perlu ditutup'
                                    : 'Risiko keamanan tinggi',
                            style: context.theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report.warnings.length} temuan • '
                            '${report.failedLogins24h} login gagal/24 jam',
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _FirewallPanel(),
              const SizedBox(height: 12),
              _StatusCard(
                title: 'Fail2ban',
                icon: Icons.block_rounded,
                active: report.fail2banActive,
                detail: report.fail2banDetail.isEmpty
                    ? 'Tidak ada data.'
                    : report.fail2banDetail,
                activeLabel: report.fail2banActive ? 'Berjalan' : 'Tidak aktif',
              ),
              const SizedBox(height: 18),
              SectionHeader(
                title: 'SSH hardening',
                subtitle: 'Nilai dari sshd_config / sshd -T.',
              ),
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    _InfoRow(
                      label: 'Login root',
                      value: report.sshRootLogin,
                      good: report.sshRootLogin.toLowerCase() != 'yes',
                    ),
                    const Divider(height: 1),
                    _InfoRow(
                      label: 'Password auth',
                      value: report.sshPasswordAuth,
                      good:
                          report.sshPasswordAuth.toLowerCase() != 'yes',
                    ),
                    const Divider(height: 1),
                    _InfoRow(
                      label: 'Update tertunda',
                      value: '${report.pendingUpdates} paket',
                      good: report.pendingUpdates == 0,
                    ),
                    const Divider(height: 1),
                    _InfoRow(
                      label: 'Reboot',
                      value: report.rebootRequired ? 'Diperlukan' : 'Tidak',
                      good: !report.rebootRequired,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SectionHeader(
                title: 'Login terakhir',
                subtitle: 'Diambil dari perintah last.',
              ),
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: report.lastLogins.isEmpty
                    ? Text(
                        L10n.t('common.empty'),
                        style: context.theme.textTheme.bodySmall,
                      )
                    : Column(
                        children: [
                          for (final line in report.lastLogins)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                children: [
                                  const Icon(Icons.login_rounded,
                                      size: 14, color: Palette.pine),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      line,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 18),
              SectionHeader(
                title: 'Port terbuka',
                subtitle: '${report.openPorts.length} listener terdeteksi.',
                action: IconButton(
                  tooltip: 'Salin',
                  onPressed: () => _copy(report.openPorts.join('\n')),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: report.openPorts.isEmpty
                    ? Text(
                        L10n.t('common.empty'),
                        style: context.theme.textTheme.bodySmall,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in report.openPorts.take(20))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                line,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 18),
              SectionHeader(
                title: 'Login gagal (24 jam)',
                subtitle: '${report.failedLogins24h} percobaan gagal.',
                action: IconButton(
                  tooltip: 'Salin',
                  onPressed: () =>
                      _copy(report.failedLoginSamples.join('\n')),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 8),
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: report.failedLoginSamples.isEmpty
                    ? Text(
                        'Tidak ada contoh login gagal.',
                        style: context.theme.textTheme.bodySmall,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in report.failedLoginSamples)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                line,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              if (report.warnings.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(title: 'Rekomendasi'),
                const SizedBox(height: 8),
                for (final warning in report.warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      padding: const EdgeInsets.all(13),
                      color: Palette.tangerine.withValues(alpha: 0.10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 17, color: Palette.tangerineDeep),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              warning,
                              style: context.theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Panel firewall interaktif: status UFW, daftar aturan, tambah aturan,
/// aktif/nonaktifkan, dan reset.
class _FirewallPanel extends StatefulWidget {
  const _FirewallPanel();

  @override
  State<_FirewallPanel> createState() => _FirewallPanelState();
}

class _FirewallPanelState extends State<_FirewallPanel> {
  FirewallStatus? _status;
  bool _loading = true;
  bool _busy = false;
  final TextEditingController _portCtrl = TextEditingController();
  final TextEditingController _protoCtrl = TextEditingController(text: 'tcp');
  final TextEditingController _filterCtrl = TextEditingController();
  String _query = '';

  /// Preset aturan firewall aman (selalu menyertakan izin SSH port 22).
  static const List<FirewallPreset> _presets = [
    FirewallPreset(
      id: 'sshOnly',
      labelKey: 'firewall.presetSshOnly',
      rules: ['allow 22', 'allow OpenSSH'],
    ),
    FirewallPreset(
      id: 'web',
      labelKey: 'firewall.presetWeb',
      rules: ['allow 22', 'allow OpenSSH', 'allow 80', 'allow 443'],
    ),
    FirewallPreset(
      id: 'webSmtp',
      labelKey: 'firewall.presetWebSmtp',
      rules: [
        'allow 22',
        'allow OpenSSH',
        'allow 80',
        'allow 443',
        'allow 25',
        'allow 587',
        'allow 465',
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _filterCtrl.addListener(() {
      setState(() => _query = _filterCtrl.text.trim().toLowerCase());
    });
    _refresh();
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _protoCtrl.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await _load();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _load() async {
    final status =
        await FirewallService(context.read<AppState>().ssh).check();
    if (!mounted) return;
    setState(() => _status = status);
  }

  List<FirewallRule> get _filteredRules {
    final rules = _status?.rules ?? const <FirewallRule>[];
    if (_query.isEmpty) return rules;
    return rules.where((r) {
      final hay = '${r.port}/${r.protocol} ${r.action} ${r.from ?? ''}'
          .toLowerCase();
      return hay.contains(_query);
    }).toList();
  }

  Future<void> _runOp(
    Future<String> Function() op, {
    bool risky = false,
  }) async {
    setState(() => _busy = true);
    try {
      await op();
      if (!mounted) return;
      if (risky) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
      snack(context, L10n.t('firewall.done'));
    } catch (_) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': 'koneksi'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _confirmDisable() async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('firewall.disable'),
      body: L10n.t('firewall.disableConfirm'),
      confirmLabel: L10n.t('firewall.disableShort'),
    );
    if (!ok || !mounted) return;
    await _runOp(
      () => FirewallService(context.read<AppState>().ssh).disable(),
      risky: true,
    );
  }

  Future<void> _confirmReset() async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('firewall.reset'),
      body: L10n.t('firewall.resetConfirm'),
      confirmLabel: L10n.t('common.run'),
    );
    if (!ok || !mounted) return;
    await _runOp(
      () => FirewallService(context.read<AppState>().ssh).resetSafe(),
      risky: true,
    );
  }

  Future<void> _applyAllow() async {
    final parsed = _parsePort();
    if (parsed == null) return;
    final (port, protocol) = parsed;
    await _runOp(
      () => FirewallService(context.read<AppState>().ssh).allow(
            port: port,
            protocol: protocol,
          ),
    );
  }

  Future<void> _applyDeny() async {
    final parsed = _parsePort();
    if (parsed == null) return;
    final (port, protocol) = parsed;
    // Pengaman SSH: konfirmasi ekstra sebelum menolak port 22.
    if (port == 22) {
      final ok = await confirmRisk(
        context,
        title: L10n.t('firewall.sshGuardTitle'),
        body: L10n.t('firewall.sshGuardBody'),
        confirmLabel: L10n.t('common.run'),
      );
      if (!ok || !mounted) return;
    }
    await _runOp(
      () => FirewallService(context.read<AppState>().ssh).deny(
            port: port,
            protocol: protocol,
          ),
      risky: true,
    );
  }

  (int, String)? _parsePort() {
    final port = int.tryParse(_portCtrl.text.trim());
    final proto = _protoCtrl.text.trim().toLowerCase();
    if (port == null || port < 1 || port > 65535) {
      snack(context, L10n.t('firewall.invalid'));
      return null;
    }
    return (port, proto.isEmpty ? 'tcp' : proto);
  }

  Future<void> _applyPreset(FirewallPreset preset) async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('firewall.presetApplyTitle'),
      body: L10n.t(preset.labelKey),
      confirmLabel: L10n.t('common.run'),
      destructive: false,
    );
    if (!ok || !mounted) return;
    await _runOp(
      () => FirewallService(context.read<AppState>().ssh).applyRules(
            preset.rules,
          ),
      risky: true,
    );
  }

  Color get _statusColor {
    final status = _status;
    if (status == null) return Palette.inkSoft;
    switch (status.backend) {
      case 'ufw':
      case 'firewalld':
        return status.active ? Palette.pine : Palette.rose;
      default:
        return Palette.inkSoft;
    }
  }

  String get _backendLabel {
    final status = _status;
    if (status == null) return '';
    switch (status.backend) {
      case 'ufw':
        return L10n.t('firewall.backendUfw');
      case 'firewalld':
        return L10n.t('firewall.backendFirewalld');
      default:
        return L10n.t('firewall.backendMissing');
    }
  }

  String get _activeLabel {
    final status = _status;
    if (status == null) return '';
    switch (status.backend) {
      case 'none':
        return L10n.t('firewall.disabled');
      case 'ufw':
      case 'firewalld':
        return status.active ? L10n.t('common.active') : L10n.t('firewall.inactive');
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = _filteredRules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading)
          const SkeletonCard(lines: 2)
        else if (_status == null)
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Text(L10n.t('common.empty')),
          )
        else ...[
          // ── Status + aksi ──
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Semantics(
                      label: L10n.t('firewall.title'),
                      child: IconBadge(
                        icon: Icons.local_fire_department_rounded,
                        color: _statusColor,
                        size: 40,
                        radius: 13,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            L10n.t('firewall.title'),
                            style: context.theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_backendLabel • ${L10n.t('firewall.installed')}',
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label: _activeLabel,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _activeLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: _statusColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _status!.detail,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _refresh(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(L10n.t('common.refresh')),
                      style: FilledButton.styleFrom(
                        backgroundColor: Palette.tangerine,
                      ),
                    ),
                    if (_status!.backend == 'ufw') ...[
                      FilledButton.icon(
                        onPressed: _busy ? null : () async {
                          await _runOp(
                            () => FirewallService(context.read<AppState>().ssh)
                                .enable(),
                          );
                        },
                        icon: const Icon(Icons.lock_rounded),
                        label: Text(L10n.t('firewall.enableShort')),
                        style: FilledButton.styleFrom(
                          backgroundColor: Palette.pine,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : _confirmDisable,
                        icon: const Icon(Icons.lock_open_rounded),
                        label: Text(L10n.t('firewall.disableShort')),
                        style: FilledButton.styleFrom(
                          backgroundColor: Palette.rose,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ── Presets aman ──
          if (_status!.backend == 'ufw') ...[
            SectionHeader(
              title: L10n.t('firewall.presets'),
              subtitle: L10n.t('firewall.presetsSub'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _presets)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Palette.tangerine,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _busy ? null : () => _applyPreset(preset),
                    child: Text(L10n.t(preset.labelKey)),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],

          // ── Daftar aturan + filter + jumlah ──
          SectionHeader(
            title: L10n.t('firewall.rules'),
            subtitle: L10n.t('firewall.rulesCount', {
              'n': '${_status!.rules.length}',
              'shown': '${rules.length}',
            }),
          ),
          const SizedBox(height: 8),
          if (_status!.rules.isNotEmpty) ...[
            TextField(
              controller: _filterCtrl,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                hintText: L10n.t('firewall.filter'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: rules.isEmpty
                ? Text(
                    L10n.t('firewall.empty'),
                    style: context.theme.textTheme.bodySmall,
                  )
                : Column(
                    children: [
                      for (final rule in rules)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                rule.action == 'allow'
                                    ? Icons.check_circle_rounded
                                    : Icons.block_rounded,
                                size: 15,
                                color: rule.action == 'allow'
                                    ? Palette.pine
                                    : Palette.rose,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${rule.port}/${rule.protocol} • ${rule.action.toUpperCase()}'
                                  '${rule.from != null && rule.from!.isNotEmpty ? ' • ${rule.from}' : ''}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 18),

          // ── Tambah aturan ──
          SectionHeader(
            title: L10n.t('firewall.add'),
            subtitle: L10n.t('firewall.addSub'),
          ),
          const SizedBox(height: 8),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Port',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _protoCtrl,
                  keyboardType: TextInputType.text,
                  decoration: InputDecoration(
                    labelText: 'Protocol (tcp/udp)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _applyAllow,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(L10n.t('firewall.allow')),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _applyDeny,
                      icon: const Icon(Icons.block_rounded),
                      label: Text(L10n.t('firewall.deny')),
                      style: FilledButton.styleFrom(backgroundColor: Palette.rose),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (_status!.backend == 'ufw') ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _confirmReset,
                child: Text(L10n.t('firewall.reset')),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// Definisi preset firewall.
class FirewallPreset {
  final String id;
  final String labelKey;
  final List<String> rules;

  const FirewallPreset({
    required this.id,
    required this.labelKey,
    required this.rules,
  });
}


class _StatusCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool active;
  final String detail;
  final String activeLabel;

  const _StatusCard({
    required this.title,
    required this.icon,
    required this.active,
    required this.detail,
    required this.activeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? Palette.pine : Palette.rose;
    return SoftCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: icon, color: color, size: 40, radius: 13),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: context.theme.textTheme.titleSmall),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  activeLabel,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: context.theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool good;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.good,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label),
      trailing: Text(
        value,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: good ? Palette.pine : Palette.rose,
        ),
      ),
    );
  }
}
