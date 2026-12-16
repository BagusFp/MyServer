import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';
import '../../core/confirm.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  bool _running = true;
  int? _latencyMs;
  String? _opencode;
  String? _storage;
  String? _kernel;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final state = context.read<AppState>();
    if (!state.isConnected) {
      setState(() {
        _running = false;
        _error = L10n.t('common.disconnected');
      });
      return;
    }
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final watch = Stopwatch()..start();
      await state.ssh.run('echo ping');
      watch.stop();
      final opencode = await state.ssh.run(
        "pgrep -f 'opencode serve' >/dev/null && echo running || echo stopped",
      );
      final storage = await state.ssh.run("df -h / | tail -1");
      final kernel = await state.ssh.run('uname -r');
      if (!mounted) return;
      setState(() {
        _latencyMs = watch.elapsedMilliseconds;
        _opencode = opencode.trim();
        _storage = storage.trim();
        _kernel = kernel.trim();
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = '$e';
      });
    }
  }

  String _time(DateTime? time) {
    if (time == null) return L10n.t('diag.never');
    return '${time.day}/${time.month}/${time.year} '
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }

  String _log(AppState state) {
    final profile = state.profile;
    return [
      '# MyServer diagnostics',
      'generated: ${DateTime.now().toIso8601String()}',
      'app: 1.4.0',
      'os: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'device: ${defaultTargetPlatform.name}',
      'server: ${profile?.name ?? '-'} (${profile?.username ?? '-'}@${profile?.address ?? '-'})',
      'connected: ${state.isConnected}',
      'ssh_latency_ms: ${_latencyMs ?? '-'}',
      'connected_since: ${_time(state.connectedAt)}',
      'opencode: ${_opencode ?? '-'}',
      'storage: ${_storage ?? '-'}',
      'kernel: ${_kernel ?? '-'}',
      'error: ${_error ?? '-'}',
    ].join('\n');
  }

  Future<void> _export() async {
    final state = context.read<AppState>();
    try {
      await FilePicker.saveFile(
        dialogTitle: L10n.t('diag.export'),
        fileName: 'serversaku-diagnostics.txt',
        bytes: Uint8List.fromList(utf8.encode(_log(state))),
      );
      if (!mounted) return;
      snack(context, L10n.t('diag.exportDone'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('diag.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('diag.run'),
            onPressed: _running ? null : _run,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: L10n.t('diag.export'),
            onPressed: _export,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          if (_running)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(L10n.t('diag.running')),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 12)),
            ),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Column(
              children: [
                _row(Icons.speed_rounded, L10n.t('diag.latency'),
                    _latencyMs == null ? '—' : '${_latencyMs} ms'),
                const Divider(height: 1),
                _row(Icons.schedule_rounded, L10n.t('diag.connectedSince'),
                    _time(state.connectedAt)),
                const Divider(height: 1),
                _row(
                  Icons.smart_toy_rounded,
                  L10n.t('diag.opencode'),
                  _opencode == 'running'
                      ? L10n.t('diag.running_')
                      : (_opencode == 'stopped'
                          ? L10n.t('diag.stopped')
                          : '—'),
                ),
                const Divider(height: 1),
                _row(Icons.storage_rounded, L10n.t('diag.storage'),
                    _storage ?? '—'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Column(
              children: [
                _row(Icons.dns_rounded, L10n.t('settings.group.server'),
                    state.profile?.address ?? '-'),
                const Divider(height: 1),
                _row(Icons.memory_rounded, 'Kernel', _kernel ?? '—'),
                const Divider(height: 1),
                _row(
                  Icons.phone_android_rounded,
                  L10n.t('diag.device'),
                  '${defaultTargetPlatform.name} • Android',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _export,
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(L10n.t('diag.export')),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, size: 20, color: Palette.pine),
      title: Text(label, style: const TextStyle(fontSize: 12.5)),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          value,
          textAlign: TextAlign.right,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}
