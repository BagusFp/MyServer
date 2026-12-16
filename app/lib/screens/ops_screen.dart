import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/ops_models.dart';
import '../services/ops_service.dart';
import '../state/app_state.dart';
import 'docker_screen.dart';
import 'doctor_screen.dart';
import 'logs_screen.dart';
import 'processes_screen.dart';
import 'security_screen.dart';
import 'ssl_monitor_screen.dart';
import 'transfers_screen.dart';
import 'audit_log_screen.dart';
import 'app_store_screen.dart';
import 'backup_center_screen.dart';
import 'cron_screen.dart';
import 'database_screen.dart';
import 'disk_rescue_screen.dart';
import 'nginx_sites_screen.dart';
import 'playbooks_screen.dart';

class OpsScreen extends StatefulWidget {
  const OpsScreen({super.key});

  @override
  State<OpsScreen> createState() => _OpsScreenState();
}

class _OpsScreenState extends State<OpsScreen> {
  ServerMetrics? _metrics;
  bool _dockerAvailable = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    try {
      final results = await Future.wait<Object?>([
        state.probe.metrics(),
        DockerService(state.ssh).overview(),
      ]);
      if (!mounted) return;
      setState(() {
        _metrics = results[0] as ServerMetrics?;
        _dockerAvailable = (results[1] as DockerOverview).available;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('ops.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            PageHeader(
              eyebrow: state.profile?.address ?? 'ssh',
              title: L10n.t('ops.title'),
              subtitle: L10n.t('ops.subtitle'),
              icon: Icons.monitor_heart_rounded,
              accent: Palette.sky,
            ),
            const SizedBox(height: 20),
            if (_loading) ...[
              const SoftCard(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Expanded(child: Text('Memuat ringkasan server…')),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ] else if (_metrics != null && !_metrics!.isEmpty) ...[
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: _SummaryStat(
                        label: 'CPU',
                        value: '${_metrics!.cpuPercent.toStringAsFixed(0)}%',
                        color: Palette.tangerine,
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: L10n.t('dash.memory'),
                        value: '${_metrics!.memPercent.toStringAsFixed(0)}%',
                        color: Palette.pine,
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: L10n.t('dash.storage'),
                        value: '${_metrics!.diskPercent.toStringAsFixed(0)}%',
                        color: Palette.lavender,
                      ),
                    ),
                    Expanded(
                      child: _SummaryStat(
                        label: L10n.t('dash.uptime'),
                        value: _shortUptime(_metrics!.uptime),
                        color: Palette.sky,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],
            _ToolCard(
              icon: Icons.bolt_rounded,
              color: Palette.lavender,
              title: 'Playbooks',
              subtitle: 'Jalankan beberapa langkah sekaligus dengan pratinjau.',
              badge: 'runbook',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PlaybooksScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.cleaning_services_rounded,
              color: Palette.tangerineDeep,
              title: 'Disk Rescue',
              subtitle: 'Temukan dan amankan ruang disk yang bisa dibersihkan.',
              badge: 'disk',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DiskRescueScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.receipt_long_rounded,
              color: Palette.sky,
              title: L10n.t('ops.logs'),
              subtitle: L10n.t('ops.logsSub'),
              badge: L10n.t('logs.live'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LogsScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.inventory_2_rounded,
              color: Palette.pine,
              title: L10n.t('ops.docker'),
              subtitle: L10n.t('ops.dockerSub'),
              badge: _dockerAvailable ? null : L10n.t('ops.unavailable'),
              badgeColor: Palette.rose,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DockerScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.memory_rounded,
              color: Palette.tangerine,
              title: L10n.t('ops.processes'),
              subtitle: L10n.t('ops.processesSub'),
              badge: L10n.t('proc.autoRefresh'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProcessesScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.storefront_rounded,
              color: Palette.mint,
              title: L10n.t('store.title'),
              subtitle: L10n.t('store.subtitle'),
              badge: L10n.t('ops.open'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AppStoreScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.backup_rounded,
              color: Palette.pine,
              title: L10n.t('backup.title'),
              subtitle: L10n.t('backup.subtitle'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BackupCenterScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.schedule_rounded,
              color: Palette.lavender,
              title: L10n.t('cron.title'),
              subtitle: L10n.t('cron.subtitle'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CronScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.storage_rounded,
              color: Palette.sky,
              title: L10n.t('db.title'),
              subtitle: L10n.t('db.subtitle'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DatabaseScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.dns_rounded,
              color: Palette.pine,
              title: L10n.t('nginx.title'),
              subtitle: L10n.t('nginx.subtitle'),
              badge: 'vhost',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NginxSitesScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.health_and_safety_rounded,
              color: Palette.pine,
              title: 'VPS Doctor',
              subtitle:
                  'Periksa disk, memori, service, update, dan Docker sekaligus.',
              badge: '1 tombol',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DoctorScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.verified_user_rounded,
              color: Palette.sky,
              title: 'SSL & domain',
              subtitle:
                  'Pantau masa berlaku sertifikat, status HTTP, redirect, HSTS.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SslMonitorScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.shield_rounded,
              color: Palette.rose,
              title: 'Panel keamanan',
              subtitle:
                  'Firewall, fail2ban, login gagal, port terbuka, SSH hardening.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SecurityScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.swap_vert_rounded,
              color: Palette.lavender,
              title: 'Antrean transfer',
              subtitle:
                  'Unggah dan unduh SFTP dengan progres, jeda, dan lanjutkan.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TransfersScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _ToolCard(
              icon: Icons.history_rounded,
              color: Palette.tangerineDeep,
              title: 'Audit log',
              subtitle:
                  'Riwayat aksi berisiko yang dijalankan dari aplikasi ini.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AuditLogScreen()),
              ),
            ),
            const SizedBox(height: 22),
            SectionHeader(
              title: L10n.t('dash.quickActions'),
              subtitle: L10n.t('dash.quickSub'),
            ),
            const SizedBox(height: 10),
            SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    leading: const IconBadge(
                      icon: Icons.terminal_rounded,
                      color: Palette.tangerine,
                    ),
                    title: Text(L10n.t('dash.terminal')),
                    subtitle: Text('tmux + extra keys'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).pushNamed('/terminal'),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    leading: const IconBadge(
                      icon: Icons.folder_rounded,
                      color: Palette.pine,
                    ),
                    title: Text(L10n.t('nav.files')),
                    subtitle: Text('SFTP • edit • batch'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).pushNamed('/files'),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    leading: const IconBadge(
                      icon: Icons.auto_awesome_rounded,
                      color: Palette.lavender,
                    ),
                    title: Text(L10n.t('ai.title')),
                    subtitle: Text(L10n.t('ai.copilotTitle')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).pushNamed('/ai'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _shortUptime(String value) {
    final clean = value.replaceAll('up ', '').split(',').first.trim();
    return clean.length > 9 ? '${clean.substring(0, 9)}…' : clean;
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.theme.textTheme.titleMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}

class _ToolCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? badge;
  final Color badgeColor;
  final VoidCallback onTap;

  const _ToolCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.badgeColor = Palette.pine,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconBadge(icon: icon, color: color, size: 50, radius: 17),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: context.theme.textTheme.titleMedium,
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: context.theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}
