import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/cron_service.dart';
import '../state/app_state.dart';

class CronScreen extends StatefulWidget {
  const CronScreen({super.key});

  @override
  State<CronScreen> createState() => _CronScreenState();
}

class _CronScreenState extends State<CronScreen> {
  List<CronJob> _jobs = const [];
  bool _loading = true;
  String? _error;

  CronService get _service => CronService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final jobs = await _service.list();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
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

  Future<void> _add() async {
    final result = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddCronSheet(),
    );
    if (result == null || !mounted) return;
    try {
      await _service.add(expression: result.$1, command: result.$2);
      if (!mounted) return;
      snack(context, L10n.t('cron.saved'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _toggle(CronJob job, bool value) async {
    try {
      await _service.setEnabled(job, value);
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
      await _load();
    }
  }

  Future<void> _delete(CronJob job) async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('cron.deleteTitle'),
      body: L10n.t('cron.deleteBody', {'command': job.command}),
      confirmLabel: L10n.t('common.delete'),
    );
    if (!ok || !mounted) return;
    try {
      await _service.remove(job);
      if (!mounted) return;
      snack(context, L10n.t('cron.deleted'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('cron.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_alarm_rounded),
        label: Text(L10n.t('cron.add')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
          children: [
            PageHeader(
              eyebrow: 'crontab',
              title: L10n.t('cron.title'),
              subtitle: L10n.t('cron.subtitle'),
              icon: Icons.schedule_rounded,
              accent: Palette.lavender,
            ),
            const SizedBox(height: 8),
            Text(
              L10n.t('cron.userNote'),
              style: context.theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            if (_loading)
              const SkeletonCard(lines: 3)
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
            else if (_jobs.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.alarm_off_rounded,
                        size: 38, color: Palette.lavender),
                    const SizedBox(height: 10),
                    Text(
                      L10n.t('cron.empty'),
                      textAlign: TextAlign.center,
                      style: context.theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: _add,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(L10n.t('cron.add')),
                    ),
                  ],
                ),
              )
            else
              for (final job in _jobs) ...[
                _CronCard(
                  job: job,
                  onToggle: (value) => _toggle(job, value),
                  onDelete: () => _delete(job),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _CronCard extends StatelessWidget {
  const _CronCard({
    required this.job,
    required this.onToggle,
    required this.onDelete,
  });

  final CronJob job;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: job.enabled
                ? Icons.alarm_on_rounded
                : Icons.alarm_off_rounded,
            color: job.enabled ? Palette.lavender : Palette.inkSoft,
            size: 44,
            radius: 14,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.command,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.surfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    job.expression,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: job.enabled
                          ? Palette.lavender
                          : context.textSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              Switch(
                value: job.enabled,
                onChanged: onToggle,
              ),
              IconButton(
                tooltip: L10n.t('common.delete'),
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded,
                    color: Palette.rose, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddCronSheet extends StatefulWidget {
  const _AddCronSheet();

  @override
  State<_AddCronSheet> createState() => _AddCronSheetState();
}

class _AddCronSheetState extends State<_AddCronSheet> {
  static const _presets = <String>[
    '*/5 * * * *',
    '0 * * * *',
    '0 3 * * *',
    '0 3 * * 1',
    '@reboot',
    'custom',
  ];

  final _command = TextEditingController();
  final _custom = TextEditingController();
  String _preset = _presets.first;
  String? _error;

  @override
  void dispose() {
    _command.dispose();
    _custom.dispose();
    super.dispose();
  }

  String get _expression =>
      _preset == 'custom' ? _custom.text.trim() : _preset;

  String _presetLabel(String value) => switch (value) {
        '*/5 * * * *' => L10n.t('cron.preset5m'),
        '0 * * * *' => L10n.t('cron.presetHourly'),
        '0 3 * * *' => L10n.t('cron.presetDaily'),
        '0 3 * * 1' => L10n.t('cron.presetWeekly'),
        '@reboot' => L10n.t('cron.presetReboot'),
        _ => L10n.t('cron.presetCustom'),
      };

  void _submit() {
    final command = _command.text.trim();
    if (command.isEmpty || !CronService.isValidExpression(_expression)) {
      setState(() => _error = L10n.t('cron.invalid'));
      return;
    }
    Navigator.of(context).pop((_expression, command));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.t('cron.addTitle'),
                style: context.theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _preset,
              decoration: InputDecoration(labelText: L10n.t('cron.schedule')),
              items: [
                for (final value in _presets)
                  DropdownMenuItem(
                    value: value,
                    child: Text(
                      _presetLabel(value),
                      style: context.theme.textTheme.bodyMedium,
                    ),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _preset = value ?? _presets.first),
            ),
            if (_preset == 'custom') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _custom,
                decoration: InputDecoration(
                  labelText: L10n.t('cron.expression'),
                  hintText: '*/10 2 * * *',
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _command,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: InputDecoration(
                labelText: L10n.t('cron.command'),
                hintText: '/usr/bin/backup.sh',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(L10n.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
