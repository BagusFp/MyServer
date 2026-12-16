import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/audit_service.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  Map<String, String> _statuses = {};
  String? _busyUnit;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    try {
      final result = await state.probe.serviceStatuses(state.services);
      if (!mounted) return;
      setState(() {
        _statuses = result;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _act(ServiceDef service, String action) async {
    setState(() => _busyUnit = service.unit);
    final ssh = context.read<AppState>().ssh;
    try {
      String custom = '';
      if (service.isCustom) {
        switch (action) {
          case 'start':
            custom = service.startCommand;
          case 'stop':
            custom = service.stopCommand;
          case 'restart':
            custom = service.restartCommand;
        }
      }
      final output = custom.isNotEmpty
          ? await ssh.run(custom)
          : await ssh.systemctl(action, service.unit);
      AuditService.record(
        'Layanan $action',
        '${service.name} (${service.unit})',
        server: context.read<AppState>().serverKey,
        risk: action == 'start' ? 'safe' : 'warn',
      );
      if (!mounted) return;
      snack(context, output.isEmpty
                ? '${service.name}: $action berhasil'
                : output.length > 160
                    ? '${output.substring(0, 160)}…'
                    : output,);
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Gagal: $e');
    } finally {
      if (mounted) setState(() => _busyUnit = null);
      await _load();
    }
  }

  Future<void> _showLogs(ServiceDef service) async {
    final ssh = context.read<AppState>().ssh;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetContext.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Log ${service.name}',
                  style: sheetContext.theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('journalctl -u ${service.unit}',
                  style: sheetContext.theme.textTheme.bodySmall),
              const SizedBox(height: 14),
              Expanded(
                child: FutureBuilder<String>(
                  future: service.logCommand.isNotEmpty
                      ? ssh.run(service.logCommand, includeStderr: true)
                      : ssh.readLog(service.unit),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('Gagal: ${snapshot.error}'));
                    }
                    final log = snapshot.data?.isEmpty ?? true
                        ? 'Tidak ada log untuk layanan ini.'
                        : snapshot.data!;
                    return SingleChildScrollView(
                      controller: controller,
                      child: SelectableText(
                        log,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          height: 1.45,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = context.watch<AppState>().services;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('nav.services')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Text(
                'Kontrol service systemd di server kamu. Tambahkan layanan '
                'sendiri lewat menu Pengaturan.',
                style: context.theme.textTheme.bodyMedium
                    ?.copyWith(color: context.textSoft),
              ),
              const SizedBox(height: 18),
            if (_loading && services.isNotEmpty)
              const Center(child: CircularProgressIndicator())
            else
              for (final service in services)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  colorFor(service.iconKey).withValues(alpha: 0.16),
                              child: Icon(iconFor(service.iconKey),
                                  color: colorFor(service.iconKey), size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(service.name,
                                      style: context.theme.textTheme.titleMedium),
                                  Text(
                                    '${service.unit} • ${service.description}',
                                    style: context.theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(_statuses[service.unit] ?? 'unknown'),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _ActionButton(
                              icon: Icons.play_arrow_rounded,
                              label: 'Start',
                              busy: _busyUnit == service.unit,
                              onTap: () => _act(service, 'start'),
                            ),
                            _ActionButton(
                              icon: Icons.stop_rounded,
                              label: 'Stop',
                              busy: _busyUnit == service.unit,
                              onTap: () => _act(service, 'stop'),
                            ),
                            _ActionButton(
                              icon: Icons.restart_alt_rounded,
                              label: 'Restart',
                              busy: _busyUnit == service.unit,
                              onTap: () => _act(service, 'restart'),
                            ),
                            _ActionButton(
                              icon: Icons.article_rounded,
                              label: 'Log',
                              onTap: () => _showLogs(service),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            if (services.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: Text('Belum ada layanan. Tambahkan di Pengaturan.'),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: busy ? null : onTap,
      icon: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}
