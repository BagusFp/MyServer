import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/audit_service.dart';
import '../core/confirm.dart';

class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuditService.instance,
      builder: (context, _) {
        final events = AuditService.instance.events
            .where((event) => _filter == 'all' || event.risk == _filter)
            .toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Audit log lokal'),
            actions: [
              IconButton(
                tooltip: 'Salin semua',
                onPressed: AuditService.instance.events.isEmpty
                    ? null
                    : () {
                        final text = AuditService.instance.events
                            .map((e) => '${_stamp(e.time)} • ${e.action}: ${e.detail}')
                            .join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        snack(context, 'Audit log disalin.');
                      },
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: 'Bersihkan',
                onPressed: AuditService.instance.events.isEmpty
                    ? null
                    : () => _clear(context),
                icon: const Icon(Icons.delete_sweep_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Row(
                  children: [
                    FilterPill(
                      label: 'Semua',
                      active: _filter == 'all',
                      onTap: () => setState(() => _filter = 'all'),
                    ),
                    const SizedBox(width: 8),
                    FilterPill(
                      label: 'Aman',
                      active: _filter == 'safe',
                      color: Palette.pine,
                      onTap: () => setState(() => _filter = 'safe'),
                    ),
                    const SizedBox(width: 8),
                    FilterPill(
                      label: 'Hati-hati',
                      active: _filter == 'warn',
                      color: Palette.tangerineDeep,
                      onTap: () => setState(() => _filter = 'warn'),
                    ),
                    const SizedBox(width: 8),
                    FilterPill(
                      label: 'Berisiko',
                      active: _filter == 'danger',
                      color: Palette.rose,
                      onTap: () => setState(() => _filter = 'danger'),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text(
                  'Aksi berisiko yang dijalankan dari aplikasi dicatat di '
                  'perangkat ini. Tidak ada data yang dikirim ke server.',
                  style: TextStyle(fontSize: 11, color: Palette.inkSoft),
                ),
              ),
              Expanded(
                child: events.isEmpty
                    ? const EmptyState(
                        icon: Icons.history_rounded,
                        title: 'Belum ada aktivitas',
                        body: 'Mulai layanan, hapus file, atau jalankan aksi '
                            'berisiko untuk melihat catatannya di sini.',
                        color: Palette.lavender,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                        itemCount: events.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _AuditCard(event: events[index]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _clear(BuildContext context) async {
    final ok = await confirmRisk(context, title: 'Bersihkan audit log?', body: 'Semua catatan lokal akan dihapus permanen.', confirmLabel: 'Bersihkan', cancelLabel: 'Batal');
    if (ok == true) await AuditService.instance.clear();
  }
}

String _stamp(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.day)}/${two(time.month)}/${time.year} '
      '${two(time.hour)}:${two(time.minute)}';
}

class _AuditCard extends StatelessWidget {
  final AuditEvent event;

  const _AuditCard({required this.event});

  Color get _color => switch (event.risk) {
        'danger' => Palette.rose,
        'warn' => Palette.tangerineDeep,
        _ => Palette.pine,
      };

  IconData get _icon => switch (event.risk) {
        'danger' => Icons.gpp_bad_rounded,
        'warn' => Icons.warning_amber_rounded,
        _ => Icons.verified_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: _icon, color: _color, size: 40, radius: 13),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        event.action,
                        style: context.theme.textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      _stamp(event.time),
                      style: context.theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  event.detail,
                  style: context.theme.textTheme.bodySmall,
                ),
                if (event.server != null && event.server!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    event.server!,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
