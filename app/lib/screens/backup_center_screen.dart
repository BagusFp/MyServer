import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/backup_service.dart';
import '../state/app_state.dart';

/// Backup Center: restic terenkripsi + salinan rclone + jadwal cron.
class BackupCenterScreen extends StatefulWidget {
  const BackupCenterScreen({super.key});

  @override
  State<BackupCenterScreen> createState() => _BackupCenterScreenState();
}

class _BackupCenterScreenState extends State<BackupCenterScreen> {
  late final BackupService _service;
  final _repo = TextEditingController();
  final _paths = TextEditingController();
  final _password = TextEditingController();
  final _remote = TextEditingController();
  final _hour = TextEditingController();
  final _minute = TextEditingController();

  BackupConfig _config = const BackupConfig();
  BackupStatus _status = const BackupStatus();
  List<BackupSnapshot> _snapshots = const [];
  bool _loading = true;
  bool _busy = false;
  String? _log;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = BackupService(context.read<AppState>().ssh);
    _load();
  }

  @override
  void dispose() {
    _repo.dispose();
    _paths.dispose();
    _password.dispose();
    _remote.dispose();
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final state = context.read<AppState>();
    final config = await BackupService.loadConfig();
    final password =
        await state.store.readSecret(BackupService.passwordKey) ?? '';
    if (!mounted) return;
    _config = config;
    _repo.text = config.repo;
    _paths.text = config.paths;
    _remote.text = config.remote;
    _hour.text = config.hour.toString();
    _minute.text = config.minute.toString();
    _password.text = password;
    final status = await _service.status();
    final snapshots = status.repoReady
        ? await _service.snapshots()
        : const <BackupSnapshot>[];
    if (!mounted) return;
    setState(() {
      _status = status;
      _snapshots = snapshots;
      _loading = false;
    });
  }

  BackupConfig _fromForm() {
    final hour = int.tryParse(_hour.text.trim()) ?? _config.hour;
    final minute = int.tryParse(_minute.text.trim()) ?? _config.minute;
    return _config.copyWith(
      repo: _repo.text.trim().isEmpty ? _config.repo : _repo.text.trim(),
      paths: _paths.text.trim(),
      remote: _remote.text.trim(),
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
    );
  }

  Future<void> _save({bool applySchedule = true}) async {
    final config = _fromForm();
    final password = _password.text;
    if (password.trim().isEmpty) {
      snack(context, 'Password repositori masih kosong.');
      return;
    }
    final state = context.read<AppState>();
    setState(() => _busy = true);
    try {
      await BackupService.saveConfig(config);
      await state.store.saveSecret(
        BackupService.passwordKey,
        password.trim(),
      );
      await _service.writeEnv(config, password.trim());
      if (applySchedule) await _service.applySchedule(config);
      if (!mounted) return;
      setState(() => _config = config);
      snack(context, L10n.t('backup.saved'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(String title, Future<String> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final output = await task();
      if (!mounted) return;
      setState(() => _log = output);
      snack(context, title);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _log = L10n.t('common.failed', {'error': '$e'}));
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _initRepo() async {
    final config = _fromForm();
    final password = _password.text.trim();
    if (password.isEmpty) {
      snack(context, 'Password repositori masih kosong.');
      return;
    }
    final state = context.read<AppState>();
    await state.store.saveSecret(BackupService.passwordKey, password);
    await _run(
      L10n.t('backup.initDone'),
      () => _service.initRepo(config, password),
    );
  }

  Future<void> _backupNow() async {
    final config = _fromForm();
    await _run(
      L10n.t('backup.done'),
      () => _service.backup(config),
    );
  }

  Future<void> _copyRemote() async {
    final config = _fromForm();
    await _run('rclone', () => _service.copyToRemote(config));
  }

  Future<void> _forget() async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('backup.forget'),
      body: L10n.t('backup.retention'),
      confirmLabel: L10n.t('common.run'),
      destructive: true,
    );
    if (!ok) return;
    await _run(L10n.t('backup.forget'), _service.forget);
  }

  Future<void> _restore(BackupSnapshot snapshot) async {
    final target = TextEditingController(text: '/tmp/restore-saku');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(L10n.t('backup.restoreTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.t('backup.restoreBody', {'id': snapshot.shortId})),
            const SizedBox(height: 12),
            TextField(
              controller: target,
              decoration: InputDecoration(
                labelText: L10n.t('backup.target'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(L10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(L10n.t('common.run')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final folder = target.text.trim();
    target.dispose();
    if (folder.isEmpty) return;
    await _run(
      L10n.t('backup.restore'),
      () => _service.restore(snapshot, folder),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('backup.title')),
        actions: [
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
              eyebrow: L10n.t('nav.services'),
              title: L10n.t('backup.title'),
              subtitle: L10n.t('backup.subtitle'),
              icon: Icons.backup_rounded,
              accent: Palette.pine,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 6)
            else ...[
              _statusCard(),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _field(_repo, L10n.t('backup.repo'),
                        hint: L10n.t('backup.repoHint')),
                    const SizedBox(height: 10),
                    _field(_paths, L10n.t('backup.paths'),
                        hint: L10n.t('backup.pathsHint')),
                    const SizedBox(height: 10),
                    _field(
                      _password,
                      L10n.t('backup.password'),
                      hint: '••••••••',
                      obscure: true,
                      helper: L10n.t('backup.passwordHelp'),
                    ),
                    const SizedBox(height: 10),
                    _field(_remote, L10n.t('backup.rclone'),
                        hint: L10n.t('backup.rcloneHint')),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            _hour,
                            'Jam',
                            keyboard: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _field(
                            _minute,
                            'Menit',
                            keyboard: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _config.enabled,
                      onChanged: (value) {
                        setState(() => _config = _config.copyWith(
                              enabled: value,
                            ));
                      },
                      title: Text(
                        L10n.t('backup.schedule'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        L10n.t(
                          'backup.scheduleSub',
                          {'time': '${_hour.text.padLeft(2, '0')}:'
                              '${_minute.text.padLeft(2, '0')}'},
                        ),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _save(),
                      icon: const Icon(Icons.save_rounded),
                      label: Text(L10n.t('backup.save')),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.surfaceAlt,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: context.border),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _initRepo,
                      icon: const Icon(Icons.create_new_folder_rounded,
                          size: 18),
                      label: Text(L10n.t('backup.init')),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _backupNow,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(L10n.t('backup.run')),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _busy || !_status.rcloneInstalled ? null : _copyRemote,
                      icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                      label: Text(L10n.t('backup.copyRemote')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _forget,
                      icon: const Icon(Icons.cleaning_services_rounded,
                          size: 18),
                      label: Text(L10n.t('backup.forget')),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionHeader(
                title: L10n.t('backup.snapshots'),
                subtitle: '${_snapshots.length}',
              ),
              const SizedBox(height: 8),
              if (_snapshots.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    L10n.t('backup.noSnapshots'),
                    style: context.theme.textTheme.bodySmall,
                  ),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < _snapshots.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          dense: true,
                          leading: const IconBadge(
                            icon: Icons.history_rounded,
                            color: Palette.pine,
                            size: 36,
                            radius: 11,
                          ),
                          title: Text(_snapshots[i].dateLabel),
                          subtitle: Text(
                            _snapshots[i].paths.join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed:
                                _busy ? null : () => _restore(_snapshots[i]),
                            child: Text(L10n.t('backup.restore')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (_log != null) ...[
                const SizedBox(height: 16),
                SectionHeader(title: L10n.t('backup.log')),
                const SizedBox(height: 8),
                _CodeCard(text: _log!),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 12),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusCard() {
    final rows = <(String, String)>[
      (
        L10n.t('backup.installed', {
          'version': _status.resticVersion.isEmpty ? '' : _status.resticVersion,
        }),
        _status.resticInstalled ? 'OK' : '—',
      ),
      (
        L10n.t('backup.rclone'),
        _status.rcloneInstalled ? 'OK' : L10n.t('backup.rcloneMissing'),
      ),
      (
        L10n.t('backup.snapshots'),
        '${_status.snapshotCount}',
      ),
      (
        L10n.t('backup.schedule'),
        _status.scheduleActive ? _config.scheduleLabel : '—',
      ),
    ];
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.$1,
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    row.$2,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          if (!_status.resticInstalled)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                L10n.t('backup.missing'),
                style: const TextStyle(color: Palette.rose, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    String? helper,
    bool obscure = false,
    TextInputType? keyboard,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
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
