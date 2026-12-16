import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/playbook_models.dart';
import '../data/store.dart';
import '../services/playbook_service.dart';
import '../state/app_state.dart';
import 'playbook_editor_screen.dart';
import 'playbook_run_screen.dart';

String playbookRiskLabel(PlaybookRisk risk) => switch (risk) {
  PlaybookRisk.safe => 'Aman',
  PlaybookRisk.warn => 'Perlu perhatian',
  PlaybookRisk.danger => 'Berisiko',
};

Color playbookRiskColor(PlaybookRisk risk) => switch (risk) {
  PlaybookRisk.safe => Palette.pine,
  PlaybookRisk.warn => Palette.tangerineDeep,
  PlaybookRisk.danger => Palette.rose,
};

class PlaybooksScreen extends StatefulWidget {
  const PlaybooksScreen({super.key});

  @override
  State<PlaybooksScreen> createState() => _PlaybooksScreenState();
}

class _PlaybooksScreenState extends State<PlaybooksScreen> {
  final _store = AppStore();
  List<Playbook> _custom = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final custom = await _store.loadPlaybooks();
    if (!mounted) return;
    setState(() {
      _custom = custom;
      _loading = false;
    });
  }

  Future<void> _save(List<Playbook> custom) async {
    await _store.savePlaybooks(custom);
    if (!mounted) return;
    setState(() => _custom = custom);
  }

  Future<void> _openEditor([Playbook? source]) async {
    final result = await Navigator.of(context).push<Playbook>(
      MaterialPageRoute(builder: (_) => PlaybookEditorScreen(initial: source)),
    );
    if (result == null) return;
    final updated = [..._custom];
    final index = updated.indexWhere((item) => item.id == result.id);
    if (index >= 0) {
      updated[index] = result;
    } else {
      updated.insert(0, result);
    }
    await _save(updated);
  }

  Future<void> _duplicate(Playbook source) async {
    final copy = source.copyWith(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
      name: 'Salinan ${source.name}',
      builtIn: false,
    );
    await _save([copy, ..._custom]);
    if (!mounted) return;
    snack(context, 'Playbook diduplikasi. Buka untuk mengubah langkah.');
    await _openEditor(copy);
  }

  Future<void> _delete(Playbook playbook) async {
    final confirmed = await confirmRisk(
      context,
      title: 'Hapus "${playbook.name}"?',
      body: 'Playbook ini hanya ada di perangkat. Server tidak berubah.',
      confirmLabel: 'Hapus',
    );
    if (!confirmed) return;
    await _save(_custom.where((item) => item.id != playbook.id).toList());
  }

  void _run(Playbook playbook) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaybookRunScreen(playbook: playbook)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playbooks'),
        actions: [
          IconButton(
            tooltip: 'Playbook baru',
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const PageHeader(
              eyebrow: 'otomatiskan • runbook',
              title: 'Playbooks',
              subtitle:
                  'Jalankan beberapa langkah sekaligus: perintah, restart '
                  'layanan, tunggu, dan cek hasil.',
              icon: Icons.bolt_rounded,
              accent: Palette.tangerine,
            ),
            const SizedBox(height: 16),
            SoftCard(
              padding: const EdgeInsets.all(14),
              color: Palette.sky.withValues(alpha: 0.10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Palette.sky,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Selalu pratinjau dulu. Playbook berhenti di langkah '
                      'pertama yang gagal, dan semua eksekusi dicatat di '
                      'audit log.',
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SectionHeader(
              title: 'Bawaan',
              subtitle: 'Template siap pakai. Duplikasi untuk menyesuaikan.',
            ),
            const SizedBox(height: 8),
            for (final playbook in PlaybookTemplates.all) ...[
              _PlaybookCard(
                playbook: playbook,
                connected: state.isConnected,
                onTap: () => _run(playbook),
                onDuplicate: () => _duplicate(playbook),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 10),
            SectionHeader(
              title: 'Milik saya',
              subtitle: 'Playbook yang disimpan di perangkat ini.',
              action: TextButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Baru'),
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const SkeletonCard(lines: 4)
            else if (_custom.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    const IconBadge(
                      icon: Icons.auto_awesome_rounded,
                      color: Palette.lavender,
                      size: 48,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Belum ada playbook sendiri',
                      style: context.theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Mulai dari template atau buat urutan langkah sendiri.',
                      textAlign: TextAlign.center,
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else
              for (final playbook in _custom) ...[
                _PlaybookCard(
                  playbook: playbook,
                  connected: state.isConnected,
                  onTap: () => _run(playbook),
                  onEdit: () => _openEditor(playbook),
                  onDelete: () => _delete(playbook),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _PlaybookCard extends StatelessWidget {
  final Playbook playbook;
  final bool connected;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onDuplicate;

  const _PlaybookCard({
    required this.playbook,
    required this.connected,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.onDuplicate,
  });

  @override
  Widget build(BuildContext context) {
    final risk = playbook.risk;
    final color = playbookRiskColor(risk);
    return SoftCard(
      padding: const EdgeInsets.all(14),
      onTap: connected ? onTap : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: iconFor(playbook.iconKey), color: color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        playbook.name,
                        style: context.theme.textTheme.titleMedium,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        playbookRiskLabel(risk),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  playbook.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniTag(
                      icon: Icons.format_list_numbered_rounded,
                      label: '${playbook.steps.length} langkah',
                    ),
                    if (playbook.variables.isNotEmpty)
                      _MiniTag(
                        icon: Icons.data_object_rounded,
                        label: playbook.variables.join(', '),
                      ),
                    if (!connected)
                      const _MiniTag(
                        icon: Icons.wifi_off_rounded,
                        label: 'Belum terhubung',
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (onEdit != null || onDelete != null || onDuplicate != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'edit':
                    onEdit?.call();
                    break;
                  case 'duplicate':
                    onDuplicate?.call();
                    break;
                  case 'delete':
                    onDelete?.call();
                    break;
                }
              },
              itemBuilder: (_) => [
                if (onEdit != null)
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (onDuplicate != null)
                  const PopupMenuItem(
                    value: 'duplicate',
                    child: Text('Duplikasi'),
                  ),
                if (onDelete != null)
                  const PopupMenuItem(value: 'delete', child: Text('Hapus')),
              ],
            )
          else
            const Icon(
              Icons.play_circle_outline_rounded,
              color: Palette.inkSoft,
            ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MiniTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: context.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Palette.creamDeep.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: context.textSoft),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: context.textSoft,
            ),
          ),
        ],
      ),
    );
  }
}
