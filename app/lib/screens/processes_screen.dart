import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/audit_service.dart';
import '../services/ops_service.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

enum _Sort { cpu, memory, pid }

class ProcessesScreen extends StatefulWidget {
  const ProcessesScreen({super.key});

  @override
  State<ProcessesScreen> createState() => _ProcessesScreenState();
}

class _ProcessesScreenState extends State<ProcessesScreen> {
  late final ProcessService _service;
  final _searchController = TextEditingController();
  ProcessSnapshot? _snapshot;
  _Sort _sort = _Sort.cpu;
  bool _autoRefresh = true;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _service = ProcessService(context.read<AppState>().ssh);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_autoRefresh) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final snapshot = await _service.snapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loading = false;
        _error = snapshot.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  List<ProcessInfo> get _visible {
    final snapshot = _snapshot;
    if (snapshot == null) return const [];
    final query = _searchController.text.trim().toLowerCase();
    final list = snapshot.processes.where((process) {
      if (query.isEmpty) return true;
      return process.name.toLowerCase().contains(query) ||
          process.command.toLowerCase().contains(query) ||
          process.user.toLowerCase().contains(query) ||
          process.pid.toString() == query;
    }).toList();
    list.sort((a, b) => switch (_sort) {
          _Sort.cpu => b.cpu.compareTo(a.cpu),
          _Sort.memory => b.rssKb.compareTo(a.rssKb),
          _Sort.pid => a.pid.compareTo(b.pid),
        });
    return list;
  }

  Future<void> _kill(ProcessInfo process, {bool force = false}) async {
    final protected =
        _snapshot?.protectedPids.contains(process.pid) ?? false;
    if (protected || ProcessService.isCritical(process)) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(L10n.t('proc.critical')),
          content: Text(L10n.t('proc.protectedBody')),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(L10n.t('common.close')),
            ),
          ],
        ),
      );
      return;
    }
    final confirmed = await confirmRisk(context, title: L10n.t('proc.killTitle', {'pid': '${process.pid}'}), body: '${L10n.t('proc.killBody', {'name': process.name})}\n\n${process.command}', confirmLabel: force ? L10n.t('proc.forceKill') : L10n.t('proc.kill'));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final output =
          await _service.kill(process.pid, force: force, confirm: true);
      AuditService.record(
        force ? 'Paksa hentikan proses' : 'Hentikan proses',
        '${process.name} (PID ${process.pid})',
        server: context.read<AppState>().serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      _toast(output.isEmpty
          ? L10n.t('proc.killed', {'pid': '${process.pid}'})
          : output);
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showDetails(ProcessInfo process) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(
                    icon: Icons.memory_rounded,
                    color: ProcessService.isCritical(process)
                        ? Palette.rose
                        : Palette.tangerine,
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(process.name,
                            style: ctx.theme.textTheme.titleLarge),
                        Text('PID ${process.pid} • PPID ${process.ppid}',
                            style: ctx.theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MiniStat(
                    label: 'CPU',
                    value: '${process.cpu.toStringAsFixed(1)}%',
                    color: Palette.tangerine,
                    icon: Icons.memory_rounded,
                  ),
                  MiniStat(
                    label: 'RAM',
                    value: process.memoryText,
                    color: Palette.pine,
                    icon: Icons.storage_rounded,
                  ),
                  MiniStat(
                    label: L10n.t('proc.user'),
                    value: process.user,
                    color: Palette.sky,
                    icon: Icons.person_rounded,
                  ),
                  MiniStat(
                    label: L10n.t('proc.elapsed'),
                    value: process.elapsed,
                    color: Palette.lavender,
                    icon: Icons.schedule_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(L10n.t('proc.command'),
                  style: ctx.theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ctx.isDark
                      ? const Color(0xFF151312)
                      : const Color(0xFF211E1B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  process.command,
                  style: const TextStyle(
                    color: Color(0xFFC9E8D4),
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                            ClipboardData(text: process.command));
                        Navigator.pop(ctx);
                        _toast(L10n.t('common.copied'));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(L10n.t('common.copy')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Palette.rose,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _kill(process);
                      },
                      icon: const Icon(Icons.power_settings_new_rounded,
                          size: 18),
                      label: Text(L10n.t('proc.kill')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('proc.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('proc.autoRefresh'),
            onPressed: () => setState(() => _autoRefresh = !_autoRefresh),
            icon: Icon(
              _autoRefresh ? Icons.pause_circle_rounded : Icons.play_circle_rounded,
              color: _autoRefresh ? Palette.pine : null,
            ),
          ),
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _busy ? null : () => _load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: L10n.t('proc.search'),
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        FilterPill(
                          label: L10n.t('proc.sortCpu'),
                          icon: Icons.memory_rounded,
                          active: _sort == _Sort.cpu,
                          onTap: () => setState(() => _sort = _Sort.cpu),
                        ),
                        const SizedBox(width: 7),
                        FilterPill(
                          label: L10n.t('proc.sortMem'),
                          icon: Icons.storage_rounded,
                          active: _sort == _Sort.memory,
                          onTap: () => setState(() => _sort = _Sort.memory),
                        ),
                        const SizedBox(width: 7),
                        FilterPill(
                          label: L10n.t('proc.sortPid'),
                          icon: Icons.tag_rounded,
                          active: _sort == _Sort.pid,
                          onTap: () => setState(() => _sort = _Sort.pid),
                        ),
                        const Spacer(),
                        if (snapshot?.total != null)
                          Text(
                            L10n.t('proc.total', {
                              'count': '${snapshot!.total}',
                            }),
                            style: context.theme.textTheme.bodySmall
                                ?.copyWith(fontSize: 10),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Text(
                    _error!,
                    style:
                        const TextStyle(color: Palette.rose, fontSize: 11.5),
                  ),
                ),
              Expanded(
                child: _loading && visible.isEmpty
                    ? const LoadingState(label: 'Membaca daftar proses…')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 2, 14, 28),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final process = visible[index];
                            return _ProcessRow(
                              process: process,
                              protected: (snapshot?.protectedPids
                                      .contains(process.pid) ??
                                  false) ||
                                  ProcessService.isCritical(process),
                              onTap: () => _showDetails(process),
                              onKill: () => _kill(process),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
          if (_busy)
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: LinearProgressIndicator(minHeight: 3),
            ),
        ],
      ),
    );
  }
}

class _ProcessRow extends StatelessWidget {
  final ProcessInfo process;
  final bool protected;
  final VoidCallback onTap;
  final VoidCallback onKill;

  const _ProcessRow({
    required this.process,
    required this.protected,
    required this.onTap,
    required this.onKill,
  });

  Color get _cpuColor {
    if (process.cpu >= 50) return Palette.rose;
    if (process.cpu >= 15) return Palette.tangerineDeep;
    return Palette.pine;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 4,
              height: 38,
              decoration: BoxDecoration(
                color: protected ? Palette.rose : _cpuColor,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          process.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (protected) ...const [
                        SizedBox(width: 6),
                      ],
                      const SizedBox(width: 6),
                      Text(
                        '${process.pid}',
                        style: context.theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    process.command,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${process.cpu.toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: _cpuColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  process.memoryText,
                  style: context.theme.textTheme.bodySmall
                      ?.copyWith(fontSize: 9.5),
                ),
              ],
            ),
            IconButton(
              tooltip: protected
                  ? L10n.t('proc.protected')
                  : L10n.t('proc.kill'),
              onPressed: onKill,
              icon: Icon(
                protected
                    ? Icons.lock_rounded
                    : Icons.power_settings_new_rounded,
                size: 18,
                color: protected ? context.textSoft : Palette.rose,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
