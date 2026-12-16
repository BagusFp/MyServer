import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/app_control_service.dart';
import '../services/app_store_service.dart';
import '../state/app_state.dart';
import 'database_screen.dart';
import 'terminal_screen.dart';
import 'tunnel_web_screen.dart';

/// Pusat kendali satu aplikasi App Store: status, service, aksi cepat, log,
/// Web UI, dan preset terminal.
class AppControlScreen extends StatefulWidget {
  const AppControlScreen({super.key, required this.app});

  final StoreApp app;

  @override
  State<AppControlScreen> createState() => _AppControlScreenState();
}

class _AppControlScreenState extends State<AppControlScreen> {
  late final AppControlService _service;
  late final AppControl _control;
  AppRuntime? _runtime;
  String? _error;
  String? _logs;
  bool _loading = true;
  bool _busy = false;
  bool _logsLoading = false;

  @override
  void initState() {
    super.initState();
    _service = AppControlService(context.read<AppState>().ssh);
    _control = AppControlService.controlFor(widget.app);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final runtime = await _service.inspect(widget.app);
      if (!mounted) return;
      setState(() {
        _runtime = runtime;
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

  String? get _unit => _runtime?.unit;

  Future<void> _run(
    String title,
    Future<String> Function() task, {
    bool destructive = false,
  }) async {
    if (_busy) return;
    if (destructive) {
      final ok = await confirmRisk(
        context,
        title: title,
        body: L10n.t('appctl.confirmBody'),
        confirmLabel: L10n.t('common.run'),
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final output = await task();
      if (!mounted) return;
      await _showOutput(title, output);
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showOutput(String title, String output) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: context.theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: L10n.t('common.copy'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: output));
                      if (mounted) snack(context, L10n.t('common.copied'));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.isDark
                        ? Palette.inkDeep
                        : Palette.creamDeep,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      output.trim().isEmpty ? '(kosong)' : output,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _serviceAction(String action) async {
    final unit = _unit;
    if (unit == null) return;
    final labels = {
      'start': L10n.t('appctl.start'),
      'stop': L10n.t('appctl.stop'),
      'restart': L10n.t('appctl.restart'),
      'reload': L10n.t('appctl.reload'),
      'enable': L10n.t('appctl.enableBoot'),
      'disable': L10n.t('appctl.disableBoot'),
    };
    await _run(
      '${labels[action] ?? action} • $unit',
      () => _service.serviceAction(unit, action),
      destructive: action == 'stop' || action == 'disable',
    );
  }

  Future<void> _loadLogs() async {
    final unit = _unit;
    if (unit == null) return;
    setState(() => _logsLoading = true);
    try {
      final logs = await _service.logs(unit);
      if (!mounted) return;
      setState(() => _logs = logs);
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _logsLoading = false);
    }
  }

  Future<void> _runAction(AppQuickAction action) async {
    if (action.id == 'analytics') {
      await _run(
        action.label,
        _service.nginxAnalytics,
      );
      return;
    }
    await _run(
      L10n.current == AppLanguage.en ? action.labelEn : action.label,
      () => _service.runQuickAction(action),
      destructive: action.dangerous,
    );
  }

  void _openWeb() {
    final port = _control.webPort;
    if (port == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TunnelWebScreen(
          title: _control.webLabel ?? widget.app.name,
          remotePort: port,
          path: _control.webPath ?? '/',
          https: _control.webHttps,
          note: _control.webHttps
              ? L10n.t('appctl.selfSignedNote')
              : L10n.t('appctl.tunnelNote'),
        ),
      ),
    );
  }

  void _openTerminal(String command) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TerminalScreen(initialCommand: command),
      ),
    );
  }

  void _openManager() {
    if (widget.app.id == 'mariadb' || widget.app.id == 'postgres') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const DatabaseScreen()),
      );
    } else if (widget.app.id == 'restic' || widget.app.id == 'rclone') {
      Navigator.of(context).pushNamed('/ops/backup');
    }
  }

  String _description() => L10n.current == AppLanguage.en
      ? widget.app.descriptionEn
      : widget.app.description;

  String _actionLabel(AppQuickAction action) =>
      L10n.current == AppLanguage.en ? action.labelEn : action.label;

  String? _actionDescription(AppQuickAction action) {
    final text = L10n.current == AppLanguage.en
        ? action.descriptionEn
        : action.description;
    return text.trim().isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    final runtime = _runtime;
    final accent = colorFor(widget.app.iconKey);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.app.name),
        actions: [
          if (widget.app.docsUrl != null)
            IconButton(
              tooltip: L10n.t('store.docs'),
              onPressed: () => _openDocs(),
              icon: const Icon(Icons.menu_book_rounded),
            ),
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading || _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            PageHeader(
              eyebrow: L10n.t(widget.app.category.labelKey),
              title: widget.app.name,
              subtitle: _description(),
              icon: iconFor(widget.app.iconKey),
              accent: accent,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 5)
            else if (_error != null)
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(L10n.t('common.retry')),
                    ),
                  ],
                ),
              )
            else if (runtime != null) ...[
              _StatusCard(
                app: widget.app,
                runtime: runtime,
                accent: accent,
                onCopyConfig: runtime.configPath == null
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: runtime.configPath!),
                        );
                        if (mounted) snack(context, L10n.t('common.copied'));
                      },
              ),
              const SizedBox(height: 14),
              if (!runtime.installed)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  color: Palette.tangerine.withValues(alpha: 0.12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        L10n.t('appctl.notInstalled'),
                        style: context.theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        L10n.t('appctl.notInstalledBody'),
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                )
              else ...[
                if (_control.webPort != null) ...[
                  FilledButton.icon(
                    onPressed: _openWeb,
                    icon: const Icon(Icons.open_in_browser_rounded),
                    label: Text(
                      L10n.current == AppLanguage.en
                          ? (_control.webLabelEn ??
                              L10n.t('appctl.openWeb'))
                          : (_control.webLabel ?? L10n.t('appctl.openWeb')),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.app.id == 'mariadb' ||
                    widget.app.id == 'postgres' ||
                    widget.app.id == 'restic' ||
                    widget.app.id == 'rclone') ...[
                  OutlinedButton.icon(
                    onPressed: _openManager,
                    icon: const Icon(Icons.tune_rounded),
                    label: Text(
                      widget.app.id == 'restic' || widget.app.id == 'rclone'
                          ? L10n.t('appctl.openBackup')
                          : L10n.t('appctl.openDatabase'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (runtime.hasService)
                  _ServicePanel(
                    runtime: runtime,
                    busy: _busy,
                    onAction: _serviceAction,
                    onLogs: _loadLogs,
                  ),
                if (_control.actions.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SectionHeader(
                    title: L10n.t('appctl.quickActions'),
                    subtitle: L10n.t('appctl.quickActionsSub'),
                  ),
                  const SizedBox(height: 8),
                  SoftCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _control.actions.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            leading: IconBadge(
                              icon: iconFor(_control.actions[i].iconKey),
                              color: _control.actions[i].dangerous
                                  ? Palette.rose
                                  : accent,
                              size: 38,
                              radius: 12,
                            ),
                            title: Text(_actionLabel(_control.actions[i])),
                            subtitle: _actionDescription(_control.actions[i])
                                    == null
                                ? null
                                : Text(
                                    _actionDescription(_control.actions[i])!,
                                  ),
                            trailing: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.play_arrow_rounded),
                            onTap:
                                _busy ? null : () => _runAction(_control.actions[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (runtime.info != null && runtime.info!.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: L10n.t('appctl.info'),
                    subtitle: L10n.t('appctl.infoSub'),
                  ),
                  const SizedBox(height: 8),
                  _CodeCard(text: runtime.info!),
                ],
                if (runtime.ports.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: L10n.t('appctl.ports'),
                    subtitle: L10n.t('appctl.portsSub'),
                  ),
                  const SizedBox(height: 8),
                  SoftCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final port in runtime.ports)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              port,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                height: 1.3,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SectionHeader(
                  title: L10n.t('appctl.logs'),
                  subtitle: _unit == null
                      ? L10n.t('appctl.logsNoUnit')
                      : 'journalctl -u $_unit',
                  action: TextButton.icon(
                    onPressed: _unit == null || _logsLoading ? null : _loadLogs,
                    icon: _logsLoading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(L10n.t('common.refresh')),
                  ),
                ),
                const SizedBox(height: 8),
                if (_logs != null)
                  _CodeCard(text: _logs!)
                else
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      L10n.t('appctl.logsHint'),
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                if (_control.presets.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: L10n.t('appctl.terminalPresets'),
                    subtitle: L10n.t('appctl.terminalPresetsSub'),
                  ),
                  const SizedBox(height: 8),
                  SoftCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0;
                            i < _control.presets.length;
                            i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            leading: IconBadge(
                              icon: Icons.terminal_rounded,
                              color: accent,
                              size: 38,
                              radius: 12,
                            ),
                            title: Text(
                              L10n.current == AppLanguage.en
                                  ? _control.presets[i].labelEn
                                  : _control.presets[i].label,
                            ),
                            subtitle: Text(
                              _control.presets[i].command,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                              ),
                            ),
                            trailing:
                                const Icon(Icons.chevron_right_rounded),
                            onTap: () => _openTerminal(
                              _control.presets[i].command,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => _openTerminal(''),
                  icon: const Icon(Icons.terminal_rounded),
                  label: Text(L10n.t('appctl.openTerminal')),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openDocs() async {
    final url = widget.app.docsUrl;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) snack(context, L10n.t('common.copied'));
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.app,
    required this.runtime,
    required this.accent,
    required this.onCopyConfig,
  });

  final StoreApp app;
  final AppRuntime runtime;
  final Color accent;
  final VoidCallback? onCopyConfig;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: runtime.installed
                    ? Icons.verified_rounded
                    : Icons.cloud_download_rounded,
                color: runtime.installed ? Palette.mint : Palette.sky,
                size: 46,
                radius: 15,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      runtime.installed
                          ? L10n.t('appctl.installed')
                          : L10n.t('appctl.notInstalledShort'),
                      style: context.theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      runtime.version ?? app.packageLabel('apt'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (runtime.serviceActive) const StatusPill('active'),
            ],
          ),
          if (runtime.services.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final service in runtime.services)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: service.active ? Palette.mint : Palette.rose,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        service.unit,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    Text(
                      '${service.activeState}/${service.subState}',
                      style: context.theme.textTheme.bodySmall,
                    ),
                    if (service.memoryBytes > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        service.memoryLabel,
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
          ],
          if (runtime.configPath != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onCopyConfig,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(
                      Icons.folder_open_rounded,
                      size: 15,
                      color: Palette.inkSoft,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        runtime.configPath!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    if (onCopyConfig != null)
                      const Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: Palette.inkSoft,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServicePanel extends StatelessWidget {
  const _ServicePanel({
    required this.runtime,
    required this.busy,
    required this.onAction,
    required this.onLogs,
  });

  final AppRuntime runtime;
  final bool busy;
  final ValueChanged<String> onAction;
  final VoidCallback onLogs;

  @override
  Widget build(BuildContext context) {
    final unit = runtime.unit;
    if (unit == null) return const SizedBox.shrink();
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.settings_suggest_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  L10n.t('appctl.serviceControl'),
                  style: context.theme.textTheme.titleSmall,
                ),
              ),
              Text(
                unit,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Button(
                label: L10n.t('appctl.start'),
                icon: Icons.play_arrow_rounded,
                onTap: busy ? null : () => onAction('start'),
              ),
              _Button(
                label: L10n.t('appctl.restart'),
                icon: Icons.restart_alt_rounded,
                onTap: busy ? null : () => onAction('restart'),
              ),
              _Button(
                label: L10n.t('appctl.reload'),
                icon: Icons.sync_rounded,
                onTap: busy ? null : () => onAction('reload'),
              ),
              _Button(
                label: L10n.t('appctl.stop'),
                icon: Icons.stop_rounded,
                danger: true,
                onTap: busy ? null : () => onAction('stop'),
              ),
              _Button(
                label: L10n.t('appctl.enableBoot'),
                icon: Icons.power_settings_new_rounded,
                onTap: busy ? null : () => onAction('enable'),
              ),
              _Button(
                label: L10n.t('appctl.disableBoot'),
                icon: Icons.power_off_rounded,
                danger: true,
                onTap: busy ? null : () => onAction('disable'),
              ),
              _Button(
                label: L10n.t('appctl.logs'),
                icon: Icons.receipt_long_rounded,
                onTap: onLogs,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Palette.rose : context.theme.colorScheme.primary;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.4)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.isDark ? Palette.inkDeep : Palette.creamDeep,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.border),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          height: 1.35,
        ),
      ),
    );
  }
}
