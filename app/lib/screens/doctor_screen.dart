import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/monitor_services.dart';
import '../state/app_state.dart';

class DoctorScreen extends StatefulWidget {
  const DoctorScreen({super.key});

  @override
  State<DoctorScreen> createState() => _DoctorScreenState();
}

class _DoctorScreenState extends State<DoctorScreen> {
  DoctorReport? _report;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    final report = await DoctorService(state.ssh).run();
    if (!mounted) return;
    setState(() {
      _report = report;
      _loading = false;
    });
  }

  static Color _color(DoctorSeverity severity) => switch (severity) {
        DoctorSeverity.ok => Palette.pine,
        DoctorSeverity.info => Palette.sky,
        DoctorSeverity.warning => Palette.tangerineDeep,
        DoctorSeverity.critical => Palette.rose,
      };

  static IconData _icon(DoctorSeverity severity) => switch (severity) {
        DoctorSeverity.ok => Icons.check_circle_rounded,
        DoctorSeverity.info => Icons.info_rounded,
        DoctorSeverity.warning => Icons.warning_amber_rounded,
        DoctorSeverity.critical => Icons.error_rounded,
      };

  void _runAction(String? label) {
    if (label == null) return;
    if (label.contains('log')) {
      Navigator.of(context).pushNamed('/ops/logs');
    } else if (label.contains('Docker')) {
      Navigator.of(context).pushNamed('/ops/docker');
    } else if (label.contains('file')) {
      Navigator.of(context).pushNamed('/files');
    } else if (label.contains('Setelan')) {
      Navigator.of(context).pushNamed('/settings');
    } else if (label.contains('Reboot')) {
      Navigator.of(context).pushNamed('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final findings = report == null
        ? const <DoctorFinding>[]
        : (List<DoctorFinding>.from(report.findings)
          ..sort((a, b) => b.severity.weight.compareTo(a.severity.weight)));
    return Scaffold(
      appBar: AppBar(
        title: const Text('VPS Doctor'),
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
              eyebrow: 'Pemeriksaan menyeluruh',
              title: 'VPS Doctor',
              subtitle: 'Disk, memori, service, update, Docker, dan waktu.',
              icon: Icons.health_and_safety_rounded,
              accent: Palette.pine,
            ),
            const SizedBox(height: 20),
            if (_loading)
              const SoftCard(
                padding: EdgeInsets.all(24),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 14),
                    Expanded(child: Text('Memeriksa server…')),
                  ],
                ),
              )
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
                    _ScoreRing(score: report.score, severity: report.overall),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report.overall == DoctorSeverity.ok
                                ? 'Server terlihat sehat'
                                : report.overall == DoctorSeverity.warning
                                    ? 'Ada beberapa hal untuk dicek'
                                    : 'Perlu perhatian segera',
                            style: context.theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${report.criticalCount} kritis • '
                            '${report.warningCount} perhatian • '
                            '${report.okCount} aman',
                            style: context.theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Selesai dalam '
                            '${report.duration.inSeconds < 1 ? '<1' : report.duration.inSeconds} detik',
                            style: context.theme.textTheme.bodySmall?.copyWith(
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              for (final finding in findings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SoftCard(
                    padding: const EdgeInsets.all(15),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconBadge(
                          icon: _icon(finding.severity),
                          color: _color(finding.severity),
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
                                      finding.title,
                                      style:
                                          context.theme.textTheme.titleSmall,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _color(finding.severity)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      finding.severity.label,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: _color(finding.severity),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                finding.detail,
                                style: context.theme.textTheme.bodySmall,
                              ),
                              if (finding.actionLabel != null) ...[
                                const SizedBox(height: 6),
                                InkWell(
                                  onTap: () => _runAction(finding.actionLabel),
                                  child: Text(
                                    '${finding.actionLabel} →',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: _color(finding.severity),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  final int score;
  final DoctorSeverity severity;

  const _ScoreRing({required this.score, required this.severity});

  @override
  Widget build(BuildContext context) {
    final color = switch (severity) {
      DoctorSeverity.ok => Palette.pine,
      DoctorSeverity.info => Palette.sky,
      DoctorSeverity.warning => Palette.tangerineDeep,
      DoctorSeverity.critical => Palette.rose,
    };
    return SizedBox(
      width: 78,
      height: 78,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 78,
            height: 78,
            child: CircularProgressIndicator(
              value: score / 100,
              strokeWidth: 8,
              backgroundColor: context.border,
              color: color,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$score',
                style: context.theme.textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'skor',
                style: context.theme.textTheme.bodySmall?.copyWith(
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
