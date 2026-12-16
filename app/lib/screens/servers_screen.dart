import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';

class ServersScreen extends StatefulWidget {
  const ServersScreen({super.key});

  @override
  State<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends State<ServersScreen> {
  List<ServerSnapshot> _snapshots = [];
  List<ServerProfile> _profiles = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      final saved = await state.store.loadProfiles();
      final current = state.profile;
      final profiles = [...saved];
      if (current != null &&
          !profiles.any(
              (p) => p.host == current.host && p.port == current.port)) {
        profiles.add(current);
      }
      if (mounted) setState(() => _profiles = profiles);
      if (profiles.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final snapshots = await state.multi.scan(
        profiles,
        onEach: (snapshot) {
          if (!mounted) return;
          setState(() {
            _snapshots = [..._snapshots, snapshot];
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _snapshots = snapshots;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  double get _avgCpu {
    final online = _snapshots.where((s) => s.online).toList();
    if (online.isEmpty) return 0;
    return online
            .map((s) => s.metrics!.cpuPercent)
            .reduce((a, b) => a + b) /
        online.length;
  }

  double get _avgDisk {
    final online = _snapshots.where((s) => s.online).toList();
    if (online.isEmpty) return 0;
    return online
            .map((s) => s.metrics!.diskPercent)
            .reduce((a, b) => a + b) /
        online.length;
  }

  int get _memUsed => _snapshots
      .where((s) => s.online)
      .fold(0, (sum, s) => sum + s.metrics!.memUsedMb);

  int get _memTotal => _snapshots
      .where((s) => s.online)
      .fold(0, (sum, s) => sum + s.metrics!.memTotalMb);

  String _gb(int mb) => mb >= 1024
      ? '${(mb / 1024).toStringAsFixed(1)} GB'
      : '$mb MB';

  Future<void> _showHistory(ServerProfile profile) async {
    final state = context.read<AppState>();
    final key = '${profile.host}:${profile.port}';
    final points = await state.store.loadHealth(key);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: context.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(profile.name, style: ctx.theme.textTheme.titleLarge),
            Text(
              '${L10n.t('multi.history')} • ${profile.address}',
              style: ctx.theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (points.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  L10n.current == AppLanguage.id
                      ? 'Belum cukup data. Buka dashboard beberapa kali untuk membentuk grafik.'
                      : 'Not enough data yet. Open the dashboard a few times to build the chart.',
                  style: ctx.theme.textTheme.bodyMedium,
                ),
              )
            else
              SizedBox(
                height: 190,
                width: double.infinity,
                child: CustomPaint(painter: HealthChartPainter(points)),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _legend(Palette.tangerine, 'CPU'),
                _legend(Palette.pine, L10n.t('dash.memory')),
                _legend(const Color(0xFF6C63A8), L10n.t('dash.storage')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<ServerSnapshot>>{};
    for (final snapshot in _snapshots) {
      groups.putIfAbsent(snapshot.profile.group, () => []).add(snapshot);
    }
    final online = _snapshots.where((s) => s.online).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('multi.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading ? null : _scan,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _scan,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            Text(
              L10n.t('multi.subtitle'),
              style: context.theme.textTheme.bodyMedium
                  ?.copyWith(color: context.textSoft),
            ),
            const SizedBox(height: 16),
            SoftCard(
              color: Palette.tangerine,
              child: Row(
                children: [
                  const Icon(Icons.dns_rounded, color: Colors.white, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          L10n.current == AppLanguage.id
                              ? '$online dari ${_snapshots.length} server online'
                              : '$online of ${_snapshots.length} servers online',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _loading
                              ? L10n.t('multi.scanning')
                              : (_profiles.isEmpty
                                  ? L10n.t('multi.noProfiles')
                                  : '${_profiles.length} profil'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Palette.rose)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _AggregateCard(
                    label: L10n.t('multi.totalCpu'),
                    value: '${_avgCpu.toStringAsFixed(0)}%',
                    icon: Icons.memory_rounded,
                    color: Palette.tangerine,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _AggregateCard(
                    label: L10n.t('multi.totalMem'),
                    value: _memTotal > 0
                        ? '${_gb(_memUsed)} / ${_gb(_memTotal)}'
                        : '—',
                    icon: Icons.data_usage_rounded,
                    color: Palette.pine,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _AggregateCard(
                    label: L10n.t('multi.totalDisk'),
                    value: '${_avgDisk.toStringAsFixed(0)}%',
                    icon: Icons.sd_storage_rounded,
                    color: const Color(0xFF6C63A8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (_snapshots.isEmpty && !_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text(
                    L10n.t('multi.noProfiles'),
                    style: context.theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            for (final entry in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 6),
                child: Text(
                  L10n.t('multi.group', {'name': entry.key}),
                  style: context.theme.textTheme.titleMedium,
                ),
              ),
              for (final snapshot in entry.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ServerCard(
                    snapshot: snapshot,
                    onTap: () => _showHistory(snapshot.profile),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AggregateCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _AggregateCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 8),
          Text(label, style: context.theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  final ServerSnapshot snapshot;
  final VoidCallback onTap;

  const _ServerCard({required this.snapshot, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final metrics = snapshot.metrics;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: (snapshot.online ? Palette.pine : Palette.rose)
                    .withValues(alpha: 0.16),
                child: Icon(
                  Icons.dns_rounded,
                  size: 20,
                  color: snapshot.online ? Palette.pine : Palette.rose,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(snapshot.profile.name,
                        style: context.theme.textTheme.titleMedium),
                    Text(
                      '${snapshot.profile.username}@${snapshot.profile.address}',
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              StatusPill(snapshot.online ? 'active' : 'down'),
            ],
          ),
          const SizedBox(height: 12),
          if (metrics != null) ...[
            _bar(context, L10n.t('dash.cpu'), metrics.cpuPercent,
                Palette.tangerine),
            const SizedBox(height: 8),
            _bar(context, L10n.t('dash.memory'), metrics.memPercent,
                Palette.pine),
            const SizedBox(height: 8),
            _bar(context, L10n.t('dash.storage'), metrics.diskPercent,
                const Color(0xFF6C63A8)),
            const SizedBox(height: 10),
            Text(
              '${metrics.hostname} • ${metrics.uptime}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.theme.textTheme.bodySmall,
            ),
          ] else
            Text(
              snapshot.error ?? L10n.t('multi.never'),
              style: context.theme.textTheme.bodySmall
                  ?.copyWith(color: Palette.rose),
            ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, String label, double value, Color color) {
    return Row(
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.textTheme.bodySmall,
          ),
        ),
        Expanded(child: MeterBar(value, color)),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            '${value.toStringAsFixed(0)}%',
            textAlign: TextAlign.right,
            style: context.theme.textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class HealthChartPainter extends CustomPainter {
  final List<HealthPoint> points;

  HealthChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0x11000000);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = const Color(0x22000000)
          ..strokeWidth = 1,
      );
    }
    if (points.length < 2) return;
    final maxPoints = points.length;
    void drawLine(double Function(HealthPoint) value, Color color) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final path = Path();
      for (var i = 0; i < maxPoints; i++) {
        final x = size.width * i / (maxPoints - 1);
        final y = size.height * (1 - value(points[i]).clamp(0, 100) / 100);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }

    drawLine((p) => p.cpu, Palette.tangerine);
    drawLine((p) => p.mem, Palette.pine);
    drawLine((p) => p.disk, const Color(0xFF6C63A8));
    final last = points.last;
    final x = size.width;
    final y = size.height * (1 - last.cpu.clamp(0, 100) / 100);
    canvas.drawCircle(
      Offset(x, y),
      3.5,
      Paint()..color = Palette.tangerine,
    );
  }

  @override
  bool shouldRepaint(covariant HealthChartPainter old) =>
      old.points.length != points.length ||
      (points.isNotEmpty && old.points.isNotEmpty && old.points.last != points.last);
}
