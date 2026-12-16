import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/live_log.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/audit_service.dart';
import '../services/ops_service.dart';
import '../state/app_state.dart';
import 'compose_editor_screen.dart';
import 'container_files_screen.dart';
import 'terminal_screen.dart';
import '../core/confirm.dart';

enum _Section { containers, images, compose }

class DockerScreen extends StatefulWidget {
  const DockerScreen({super.key});

  @override
  State<DockerScreen> createState() => _DockerScreenState();
}

class _DockerScreenState extends State<DockerScreen> {
  late final DockerService _service;
  DockerOverview? _overview;
  Map<String, DockerContainer> _stats = {};
  _Section _section = _Section.containers;
  bool _onlyRunning = false;
  bool _loading = true;
  bool _busy = false;
  bool _liveStats = true;
  String? _error;
  Timer? _statsTimer;

  @override
  void initState() {
    super.initState();
    _service = DockerService(context.read<AppState>().ssh);
    _load();
    _statsTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || !_liveStats || !(_overview?.available ?? false)) return;
      _loadStats(silent: true);
    });
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final overview = await _service.overview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _loading = false;
        _error = overview.available ? null : overview.error;
      });
      if (overview.available) await _loadStats(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _loadStats({bool silent = false}) async {
    if (!(_overview?.available ?? false)) return;
    try {
      final stats = await _service.stats();
      if (!mounted) return;
      setState(() => _stats = stats);
    } catch (e) {
      if (!silent && mounted) setState(() => _error = '$e');
    }
  }

  Future<bool> _confirm(String title, String body,
      {bool destructive = false}) async {
    return confirmRisk(
      context,
      title: title,
      body: body,
      confirmLabel: L10n.t('common.run'),
      destructive: destructive,
    );
  }

  Future<void> _act(String action, DockerContainer container) async {
    final destructive = action == 'stop' || action == 'restart';
    if (destructive &&
        !await _confirm(
          '$action ${container.name}?',
          L10n.t('docker.actions'),
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final output = await _service.action(action, container.name);
      AuditService.record(
        'Docker: $action',
        container.name,
        server: context.read<AppState>().serverKey,
        risk: destructive ? 'warn' : 'safe',
      );
      if (!mounted) return;
      _toast(output);
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(DockerContainer container) async {
    final controller = TextEditingController();
    final confirmed = await confirmRisk(context, title: L10n.t('docker.remove'), cancelLabel: L10n.t('common.cancel'), confirmLabel: L10n.t('docker.remove'), bodyWidget: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(L10n.t('docker.confirmRemove', {'name': container.name})), const SizedBox(height: 12), TextField(controller: controller, autofocus: true, decoration: InputDecoration(labelText: container.name, prefixIcon: const Icon(Icons.delete_forever_rounded))),]),);
    if (confirmed != true || controller.text.trim() != container.name || !mounted) return;
    setState(() => _busy = true);
    try {
      final output = await _service.remove(container.name);
      AuditService.record(
        'Hapus container',
        container.name,
        server: context.read<AppState>().serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      _toast(output);
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLogs(DockerContainer container) async {
    await showTailLogSheet(
      context,
      title: container.name,
      subtitle: container.image,
      load: () => _service.logs(container.name),
      follow: () => _service.followLogs(container.name),
    );
  }

  Future<void> _openShell(DockerContainer container) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TerminalScreen(
          initialCommand: 'docker exec -it ${container.name} sh || '
              'docker exec -it ${container.name} bash',
        ),
      ),
    );
  }

  Future<void> _openFiles(DockerContainer container) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ContainerFilesScreen(service: _service, container: container.name),
      ),
    );
  }

  Future<void> _openComposeEditor(DockerComposeProject project) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ComposeEditorScreen(service: _service, project: project),
      ),
    );
  }

  Future<void> _prune(String kind) async {
    final images = kind == 'images';
    if (!await _confirm(
      images ? L10n.t('docker.pruneImages') : L10n.t('docker.pruneVolumes'),
      images
          ? L10n.t('docker.pruneImagesBody')
          : L10n.t('docker.pruneVolumesBody'),
      destructive: true,
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final output =
          images ? await _service.pruneImages() : await _service.pruneVolumes();
      if (!mounted) return;
      _toast(output);
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _composeAction(
      String action, DockerComposeProject project) async {
    if (action == 'down' &&
        !await _confirm(
          '${L10n.t('docker.composeDown')} ${project.name}?',
          L10n.t('docker.compose'),
          destructive: true,
        )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final output = await _service.composeAction(action, project);
      AuditService.record(
        'Docker compose $action',
        project.name,
        server: context.read<AppState>().serverKey,
        risk: action == 'down' ? 'danger' : 'warn',
      );
      if (!mounted) return;
      _toast(output);
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('docker.title')),
        actions: [
          IconButton(
            tooltip: _liveStats ? 'Statistik real-time' : 'Statistik manual',
            onPressed: () => setState(() => _liveStats = !_liveStats),
            icon: Icon(
              _liveStats ? Icons.speed_rounded : Icons.speed_outlined,
              color: _liveStats ? Palette.pine : null,
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'prune-images') _prune('images');
              if (value == 'prune-volumes') _prune('volumes');
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'prune-images',
                child: Text(L10n.t('docker.pruneImages')),
              ),
              PopupMenuItem(
                value: 'prune-volumes',
                child: Text(L10n.t('docker.pruneVolumes')),
              ),
            ],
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
          RefreshIndicator(
            onRefresh: _load,
            child: _loading && overview == null
                ? const LoadingState(label: 'Memeriksa Docker…')
                : overview == null || !overview.available
                    ? ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          const SizedBox(height: 40),
                          EmptyState(
                            icon: Icons.inventory_2_outlined,
                            color: Palette.rose,
                            title: L10n.t('docker.missing'),
                            body: _error ?? L10n.t('docker.notInstalled'),
                            action: FilledButton.icon(
                              onPressed: () => _load(),
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(L10n.t('common.retry')),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 34),
                        children: [
                          _OverviewHeader(overview: overview),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: FilterPill(
                                  label: L10n.t('docker.containers'),
                                  icon: Icons.view_list_rounded,
                                  active: _section == _Section.containers,
                                  onTap: () => setState(
                                      () => _section = _Section.containers),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: FilterPill(
                                  label: L10n.t('docker.images'),
                                  icon: Icons.layers_rounded,
                                  active: _section == _Section.images,
                                  onTap: () => setState(
                                      () => _section = _Section.images),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: FilterPill(
                                  label: L10n.t('docker.compose'),
                                  icon: Icons.account_tree_rounded,
                                  active: _section == _Section.compose,
                                  onTap: () => setState(
                                      () => _section = _Section.compose),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_section == _Section.containers) ...[
                            _buildContainers(overview),
                          ] else if (_section == _Section.images) ...[
                            _buildImages(overview),
                          ] else ...[
                            _buildCompose(overview),
                          ],
                        ],
                      ),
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

  Widget _buildContainers(DockerOverview overview) {
    final containers = overview.containers
        .where((c) => !_onlyRunning || c.running)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FilterPill(
              label: L10n.t('docker.all'),
              active: !_onlyRunning,
              onTap: () => setState(() => _onlyRunning = false),
            ),
            const SizedBox(width: 8),
            FilterPill(
              label: L10n.t('docker.onlyRunning'),
              active: _onlyRunning,
              onTap: () => setState(() => _onlyRunning = true),
            ),
            const Spacer(),
            Text(
              L10n.t('docker.statsHint'),
              style: context.theme.textTheme.bodySmall?.copyWith(fontSize: 9.5),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (containers.isEmpty)
          EmptyState(
            icon: Icons.inbox_rounded,
            title: L10n.t('docker.empty'),
            body: _onlyRunning ? L10n.t('docker.onlyRunning') : null,
          )
        else
          for (final container in containers)
            Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: _ContainerCard(
                container: container,
                stats: _stats[container.name],
                busy: _busy,
                onAction: (action) => _act(action, container),
                onRemove: () => _remove(container),
                onLogs: () => _openLogs(container),
                onShell: () => _openShell(container),
                onFiles: () => _openFiles(container),
              ),
            ),
      ],
    );
  }

  Widget _buildImages(DockerOverview overview) {
    if (overview.images.isEmpty) {
      return EmptyState(
        icon: Icons.layers_clear_rounded,
        title: L10n.t('docker.noImages'),
        action: OutlinedButton.icon(
          onPressed: () => _prune('images'),
          icon: const Icon(Icons.cleaning_services_rounded),
          label: Text(L10n.t('docker.pruneImages')),
        ),
      );
    }
    return Column(
      children: [
        for (final image in overview.images)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: SoftCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  IconBadge(
                    icon: Icons.layers_rounded,
                    color: image.dangling ? Palette.rose : Palette.pine,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          image.reference,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.bodyLarge,
                        ),
                        Text(
                          '${image.id} • ${image.createdSince}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  MiniStat(
                    label: '',
                    value: image.size,
                    color: context.textSoft,
                    icon: Icons.sd_storage_rounded,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCompose(DockerOverview overview) {
    if (overview.compose.isEmpty) {
      return const EmptyState(
        icon: Icons.account_tree_outlined,
        title: 'Tidak ada compose project.',
        body: 'Project muncul di sini setelah dijalankan dengan Docker Compose.',
      );
    }
    return Column(
      children: [
        for (final project in overview.compose)
          Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: SoftCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconBadge(
                        icon: Icons.account_tree_rounded,
                        color: project.running ? Palette.pine : Palette.rose,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(project.name,
                                style: context.theme.textTheme.titleMedium),
                            Text(
                              project.status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (project.configFiles.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      project.configFiles,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      _MiniAction(
                        icon: Icons.play_arrow_rounded,
                        label: L10n.t('docker.composeUp'),
                        color: Palette.pine,
                        onTap: () => _composeAction('up', project),
                      ),
                      _MiniAction(
                        icon: Icons.restart_alt_rounded,
                        label: L10n.t('docker.composeRestart'),
                        color: Palette.tangerineDeep,
                        onTap: () => _composeAction('restart', project),
                      ),
                      _MiniAction(
                        icon: Icons.stop_rounded,
                        label: L10n.t('docker.composeDown'),
                        color: Palette.rose,
                        onTap: () => _composeAction('down', project),
                      ),
                      if (DockerService.composePath(project).isNotEmpty)
                        _MiniAction(
                          icon: Icons.edit_note_rounded,
                          label: 'Edit YAML',
                          color: Palette.sky,
                          onTap: () => _openComposeEditor(project),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _OverviewHeader extends StatelessWidget {
  final DockerOverview overview;

  const _OverviewHeader({required this.overview});

  @override
  Widget build(BuildContext context) {
    return GradientCard(
      gradient: Palette.pineGradient,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.inventory_2_rounded,
                color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Docker',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${overview.runningCount}/${overview.containers.length} container berjalan • '
                  '${overview.images.length} image',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Palette.mint,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              '● live',
              style: TextStyle(
                color: Palette.ink,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContainerCard extends StatelessWidget {
  final DockerContainer container;
  final DockerContainer? stats;
  final bool busy;
  final ValueChanged<String> onAction;
  final VoidCallback onRemove;
  final VoidCallback onLogs;
  final VoidCallback onShell;
  final VoidCallback onFiles;

  const _ContainerCard({
    required this.container,
    required this.stats,
    required this.busy,
    required this.onAction,
    required this.onRemove,
    required this.onLogs,
    required this.onShell,
    required this.onFiles,
  });

  Color get _stateColor {
    if (container.running) return Palette.pine;
    if (container.paused) return Palette.tangerineDeep;
    return Palette.rose;
  }

  @override
  Widget build(BuildContext context) {
    final stat = stats;
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                icon: container.running
                    ? Icons.play_circle_fill_rounded
                    : Icons.stop_circle_outlined,
                color: _stateColor,
                size: 42,
                radius: 14,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      container.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.titleMedium,
                    ),
                    Text(
                      container.image,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              _StateBadge(state: container.state, color: _stateColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            container.status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
            ),
          ),
          if (container.ports.isNotEmpty && container.ports != '—') ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.lan_rounded, size: 13, color: context.textSoft),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    container.ports,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (stat != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                MiniStat(
                  label: 'CPU',
                  value: '${(stat.cpuPercent ?? 0).toStringAsFixed(1)}%',
                  color: Palette.tangerine,
                  icon: Icons.memory_rounded,
                ),
                MiniStat(
                  label: 'RAM',
                  value: stat.memUsage.isEmpty
                      ? '${(stat.memPercent ?? 0).toStringAsFixed(1)}%'
                      : stat.memUsage,
                  color: Palette.pine,
                  icon: Icons.storage_rounded,
                ),
                if ((stat.pids ?? 0) > 0)
                  MiniStat(
                    label: 'PID',
                    value: '${stat.pids}',
                    color: Palette.lavender,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (container.running) ...[
                _MiniAction(
                  icon: Icons.stop_rounded,
                  label: L10n.t('docker.stop'),
                  color: Palette.rose,
                  onTap: busy ? null : () => onAction('stop'),
                ),
                const SizedBox(width: 6),
                _MiniAction(
                  icon: Icons.restart_alt_rounded,
                  label: L10n.t('docker.restart'),
                  color: Palette.tangerineDeep,
                  onTap: busy ? null : () => onAction('restart'),
                ),
              ] else ...[
                _MiniAction(
                  icon: Icons.play_arrow_rounded,
                  label: L10n.t('docker.start'),
                  color: Palette.pine,
                  onTap: busy ? null : () => onAction('start'),
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: L10n.t('docker.logs'),
                onPressed: onLogs,
                icon: const Icon(Icons.receipt_long_rounded, size: 20),
              ),
              PopupMenuButton<String>(
                tooltip: L10n.t('common.more'),
                onSelected: (value) {
                  switch (value) {
                    case 'logs':
                      onLogs();
                    case 'shell':
                      onShell();
                    case 'files':
                      onFiles();
                    case 'pause':
                      onAction(
                          container.paused ? 'unpause' : 'pause');
                    case 'remove':
                      onRemove();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'logs',
                    child: Text(L10n.t('docker.logs')),
                  ),
                  if (container.running)
                    PopupMenuItem(
                      value: 'shell',
                      child: Text(L10n.t('docker.shell')),
                    ),
                  if (container.running)
                    const PopupMenuItem(
                      value: 'files',
                      child: Text('Jelajahi file container'),
                    ),
                  if (container.running)
                    PopupMenuItem(
                      value: 'pause',
                      child: Text(container.paused
                          ? L10n.t('docker.unpause')
                          : L10n.t('docker.pause')),
                    ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(
                      L10n.t('docker.remove'),
                      style: const TextStyle(color: Palette.rose),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StateBadge extends StatelessWidget {
  final String state;
  final Color color;

  const _StateBadge({required this.state, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        state.isEmpty ? 'unknown' : state,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _MiniAction({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: onTap == null ? context.textSoft : color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: onTap == null ? context.textSoft : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
