import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';
import '../services/uptime_kuma_service.dart';
import 'tunnel_web_screen.dart';
import 'webview_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  ServerMetrics? _metrics;
  Map<String, String> _statuses = {};
  KumaSnapshot? _kuma;
  bool _kumaExpanded = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool retried = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      final metrics = await state.probe.metrics();
      final statusesFuture = state.probe.serviceStatuses(state.services);
      final kumaFuture = state.uptimeKuma.fetch().catchError(
            (_) => KumaSnapshot(
              monitors: const [],
              source: 'unavailable',
              unavailableReason: KumaUnavailableReason.parseError,
              fetchedAt: DateTime.now(),
            ),
          );
      final statuses = await statusesFuture;
      final kuma = await kumaFuture;
      await state.recordHealth(metrics);
      await state.refreshWidget(metrics: metrics);
      if (!mounted) return;
      setState(() {
        _metrics = metrics;
        _statuses = statuses;
        _kuma = kuma;
        _loading = false;
      });
    } catch (e) {
      if (!retried) {
        final reconnected = await state.reconnect();
        if (reconnected && mounted) {
          await _load(retried: true);
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _error = 'Gagal mengambil data: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openUptimeKuma() async {
    HapticFeedback.selectionClick();
    final webApps = context.read<AppState>().webApps;
    final direct = webApps.cast<WebAppDef?>().firstWhere(
          (a) =>
              a != null &&
              !a.isTunneled &&
              a.url.isNotEmpty &&
              (a.name.toLowerCase().contains('uptime kuma') ||
                  a.description.contains(':3001')),
          orElse: () => null,
        );
    if (direct != null) {
      final uri = Uri.tryParse(direct.url);
      if (uri != null) {
        try {
          final opened = await launchUrl(
            uri,
            mode: LaunchMode.inAppBrowserView,
          );
          if (opened) return;
        } catch (_) {}
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => direct != null
            ? WebViewScreen(app: direct)
            : const TunnelWebScreen(
                title: 'Uptime Kuma',
                remotePort: 3001,
              ),
      ),
    );
  }

  Future<void> _backup() async {
    HapticFeedback.mediumImpact();
    final confirmed = await confirmRisk(context, title: L10n.t('dash.backupTitle'), body: L10n.t('dash.backupBody'), confirmLabel: L10n.t('common.run'), destructive: false);
    if (confirmed != true || !mounted) return;
    try {
      final output = await context.read<AppState>().ssh.run(
            'bash /root/scripts/backup-db.sh 2>&1',
          );
      if (!mounted) return;
      snack(context, output.isEmpty ? 'Backup selesai.' : output.substring(0, output.length.clamp(0, 200)),);
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Backup gagal: $e');
    }
  }

  Future<void> _reboot() async {
    HapticFeedback.heavyImpact();
    final confirmed = await confirmRisk(context, title: L10n.t('dash.restartTitle'), body: L10n.t('dash.restartBody'), confirmLabel: L10n.t('dash.restartConfirm'));
    if (confirmed != true || !mounted) return;
    final state = context.read<AppState>();
    try {
      await state.ssh.run('reboot');
    } catch (_) {
      // Server bisa memutus koneksi lebih cepat sebelum perintah selesai.
    }
    if (!mounted) return;
    state.disconnect();
    Navigator.of(context).pushReplacementNamed('/connect');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final metrics = _metrics ?? const ServerMetrics();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Palette.tangerine.withValues(alpha: 0.18),
                  child: const Icon(Icons.dns_rounded, color: Palette.tangerineDeep),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        L10n.t('dash.hello',
                            {'name': state.profile?.username ?? 'admin'}),
                        style: context.theme.textTheme.titleMedium,
                      ),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: state.isConnected ? Palette.pine : Palette.rose,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${state.profile?.address ?? '—'} '
                              '${state.isConnected ? L10n.t('common.connected') : L10n.t('common.disconnected')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: state.dark
                      ? L10n.t('dash.lightMode')
                      : L10n.t('dash.darkMode'),
                  onPressed: () => state.setDark(!state.dark),
                  icon: Icon(state.dark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded),
                ),
                IconButton(
                  tooltip: L10n.t('settings.title'),
                  onPressed: () => Navigator.of(context).pushNamed('/settings'),
                  icon: const Icon(Icons.settings_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _HeroCard(metrics: metrics, loading: _loading),
            if (_error != null) ...[
              const SizedBox(height: 14),
              SoftCard(
                color: Palette.rose.withValues(alpha: 0.12),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Palette.rose),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error!)),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _load,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            SectionHeader(
              title: L10n.t('dash.health'),
              subtitle: L10n.t('dash.healthSub'),
              action: IconButton(
                tooltip: L10n.t('common.refresh'),
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.memory_rounded,
                          label: L10n.t('dash.cpu'),
                          value: _loading
                              ? '…'
                              : '${metrics.cpuPercent.toStringAsFixed(0)}%',
                          detail: metrics.load,
                          progress: metrics.cpuPercent,
                          color: Palette.tangerine,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.data_usage_rounded,
                          label: L10n.t('dash.memory'),
                          value: _loading
                              ? '…'
                              : '${metrics.memPercent.toStringAsFixed(0)}%',
                          detail: metrics.memoryText,
                          progress: metrics.memPercent,
                          color: Palette.pine,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.sd_storage_rounded,
                          label: L10n.t('dash.storage'),
                          value: _loading
                              ? '…'
                              : '${metrics.diskPercent.toStringAsFixed(0)}%',
                          detail: metrics.diskSummary == '—'
                              ? 'Root filesystem'
                              : metrics.diskSummary,
                          progress: metrics.diskPercent,
                          color: const Color(0xFF6C63A8),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.schedule_rounded,
                          label: L10n.t('dash.uptime'),
                          value: _loading
                              ? '…'
                              : _compactUptime(metrics.uptime),
                          detail: metrics.os,
                          progress: null,
                          color: Palette.tangerineDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            SectionHeader(
              title: L10n.t('dash.kuma'),
              subtitle: L10n.t('dash.kumaSub'),
              action: FilledButton.tonalIcon(
                onPressed: _openUptimeKuma,
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(L10n.t('dash.kumaOpen')),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _UptimeKumaCard(
              snapshot: _kuma,
              loading: _loading,
              expanded: _kumaExpanded,
              onToggleExpand: () =>
                  setState(() => _kumaExpanded = !_kumaExpanded),
              onOpenDashboard: _openUptimeKuma,
            ),
            const SizedBox(height: 22),
            SectionHeader(
              title: L10n.t('dash.quickActions'),
              subtitle: L10n.t('dash.quickSub'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.terminal_rounded,
                    label: L10n.t('dash.terminal'),
                    onTap: () => Navigator.of(context).pushNamed('/terminal'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.restart_alt_rounded,
                    label: L10n.t('dash.restart'),
                    color: Palette.rose,
                    onTap: _reboot,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SoftCard(
              onTap: _backup,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Palette.pine.withValues(alpha: 0.14),
                    child: const Icon(Icons.backup_rounded, color: Palette.pine),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(L10n.t('dash.backup'),
                            style: context.theme.textTheme.bodyLarge),
                        Text(L10n.t('dash.backupSub'),
                            style: context.theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              onTap: () => Navigator.of(context).pushNamed('/ops'),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const IconBadge(
                    icon: Icons.monitor_heart_rounded,
                    color: Palette.sky,
                    size: 42,
                    radius: 14,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(L10n.t('ops.title'),
                            style: context.theme.textTheme.bodyLarge),
                        Text(L10n.t('ops.subtitle'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Palette.sky.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'log • docker • ps',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Palette.sky,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              onTap: () => Navigator.of(context).pushNamed('/servers'),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Palette.tangerine.withValues(alpha: 0.16),
                    child: const Icon(Icons.dns_rounded,
                        color: Palette.tangerineDeep),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(L10n.t('dash.allServers'),
                            style: context.theme.textTheme.bodyLarge),
                        Text(L10n.t('dash.allServersSub'),
                            style: context.theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SectionHeader(
              title: L10n.t('dash.services'),
              subtitle: L10n.t('dash.servicesSub'),
              action: FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).pushNamed('/services'),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(L10n.t('nav.services')),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  for (final service in state.services.take(4))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: Palette.tangerine.withValues(alpha: 0.14),
                        child: Icon(iconFor(service.iconKey),
                            size: 20, color: Palette.tangerineDeep),
                      ),
                      title: Text(service.name,
                          style: context.theme.textTheme.bodyLarge),
                      trailing: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : StatusPill(_statuses[service.unit] ?? 'unknown'),
                    ),
                  if (state.services.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Belum ada layanan. Tambahkan di Pengaturan.'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _compactUptime(String raw) {
  final s = raw.trim();
  if (s.isEmpty || s == '—') return '—';
  final cleaned = s
      .replaceFirst(RegExp(r'^up\s+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*weeks?', caseSensitive: false), 'w')
      .replaceAll(RegExp(r'\s*days?', caseSensitive: false), 'd')
      .replaceAll(RegExp(r'\s*hours?', caseSensitive: false), 'h')
      .replaceAll(RegExp(r'\s*minutes?', caseSensitive: false), 'm')
      .replaceAll(RegExp(r'\s*seconds?', caseSensitive: false), 's')
      .replaceAll(',', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.isEmpty ? s : cleaned;
}

class _HeroCard extends StatelessWidget {
  final ServerMetrics metrics;
  final bool loading;

  const _HeroCard({required this.metrics, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Palette.themePreset.accentDeep.withValues(alpha: 0.30),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/images/hero_card.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0.25, -0.15),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      const Color(0xFF0B1117).withValues(alpha: 0.80),
                      const Color(0xFF0B1117).withValues(alpha: 0.46),
                      const Color(0xFF0B1117).withValues(alpha: 0.18),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.32),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.circle,
                                size: 8, color: Palette.neoGreen),
                            const SizedBox(width: 6),
                            Text(L10n.t('common.connected'),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12)),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.dns_rounded,
                          color: Colors.white70, size: 28),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(
                    metrics.hostname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.baloo2(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${metrics.ip}  •  ${metrics.os}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final double? progress;
  final Color color;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 12),
          Text(label, style: context.theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: context.theme.textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
          ),
          const SizedBox(height: 10),
          if (progress != null) MeterBar(progress!, color),
          const SizedBox(height: 8),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Palette.tangerine;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      child: Row(
        children: [
          Icon(icon, color: tint),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: context.theme.textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}

class _UptimeKumaCard extends StatelessWidget {
  final KumaSnapshot? snapshot;
  final bool loading;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onOpenDashboard;

  const _UptimeKumaCard({
    required this.snapshot,
    required this.loading,
    required this.expanded,
    required this.onToggleExpand,
    required this.onOpenDashboard,
  });

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    if (loading && snap == null) {
      return const SoftCard(
        padding: EdgeInsets.all(20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }

    if (snap == null || !snap.hasMonitors) {
      final reason = snap?.unavailableReason;
      final message = reason == KumaUnavailableReason.permissionDenied
          ? L10n.t('dash.kumaPermDenied', {
              'path': snap?.dbPath ?? '/srv/uptime-kuma/data/kuma.db',
            })
          : snap != null && snap.source != 'unavailable'
              ? L10n.t('dash.kumaEmpty')
              : L10n.t('dash.kumaNoSource');

      return SoftCard(
        onTap: onOpenDashboard,
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(
              icon: Icons.monitor_heart_outlined,
              color: context.accent,
              size: 42,
              radius: 14,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Uptime Kuma · 127.0.0.1:3001',
                          style: context.theme.textTheme.bodyLarge,
                        ),
                      ),
                      if (snap != null && snap.serviceState != 'unknown')
                        StatusPill(snap.serviceState),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(message, style: context.theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      );
    }

    final total = snap.monitors.length;
    final down = snap.downCount;
    final up = snap.upCount;
    final summaryColor = down > 0
        ? Palette.rose
        : (context.isDark ? Palette.neoGreen : Palette.pine);
    final summaryText = down > 0
        ? L10n.t('dash.kumaDownCount',
            {'down': '$down', 'up': '$up', 'total': '$total'})
        : L10n.t('dash.kumaAllUp', {'up': '$up', 'total': '$total'});
    final visible =
        expanded ? snap.monitors : snap.monitors.take(6).toList();

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color:
                      summaryColor.withValues(alpha: context.isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: summaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      summaryText,
                      style: TextStyle(
                        color: summaryColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                snap.source == 'sqlite' ? 'SQLite' : 'Status Page',
                style: context.theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _KumaMonitorRow(monitor: visible[i]),
          ],
          if (total > 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onToggleExpand,
                child: Text(
                  expanded
                      ? L10n.t('dash.kumaShowLess')
                      : L10n.t('dash.kumaShowAll', {'count': '$total'}),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KumaMonitorRow extends StatelessWidget {
  final KumaMonitor monitor;

  const _KumaMonitorRow({required this.monitor});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (monitor.status) {
      KumaStatus.up => (
          'UP',
          context.isDark ? Palette.neoGreen : Palette.pine,
        ),
      KumaStatus.down => ('DOWN', Palette.rose),
      KumaStatus.pending => ('WAIT', Palette.tangerine),
      KumaStatus.maintenance => ('MAINT', Palette.sky),
      KumaStatus.unknown => ('—', context.textSoft),
    };

    final meta = <String>[
      if (monitor.pingMs != null) '${monitor.pingMs} ms',
      if (monitor.uptime24h != null)
        '${monitor.uptime24h!.toStringAsFixed(monitor.uptime24h == 100 ? 0 : 1)}%',
    ].join('  •  ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  monitor.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodyLarge,
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: context.isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
