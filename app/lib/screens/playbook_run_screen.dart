import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/pin_prompt.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/playbook_models.dart';
import '../services/audit_service.dart';
import '../services/playbook_service.dart';
import '../state/app_state.dart';
import 'playbooks_screen.dart';

class PlaybookRunScreen extends StatefulWidget {
  final Playbook playbook;

  const PlaybookRunScreen({super.key, required this.playbook});

  @override
  State<PlaybookRunScreen> createState() => _PlaybookRunScreenState();
}

class _PlaybookRunScreenState extends State<PlaybookRunScreen> {
  late final PlaybookRunner _runner;
  final Map<String, TextEditingController> _variables = {};
  final List<PlaybookStepResult> _results = [];
  final List<String> _logs = [];
  final _logScroll = ScrollController();
  bool _running = false;
  bool _cancelRequested = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _runner = PlaybookRunner(state.ssh);
    for (final name in widget.playbook.variables) {
      _variables[name] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in _variables.values) {
      controller.dispose();
    }
    _logScroll.dispose();
    super.dispose();
  }

  Map<String, String> get _values => {
    for (final entry in _variables.entries) entry.key: entry.value.text.trim(),
  };

  bool _validateVariables() {
    final missing = missingPlaybookVariables(widget.playbook, _values);
    if (missing.isEmpty) return true;
    snack(
      context,
      'Lengkapi variabel: ${missing.map((e) => '{{$e}}').join(', ')}.',
    );
    return false;
  }

  Future<void> _preview() async {
    if (!_validateVariables()) return;
    setState(() {
      _results.clear();
      _logs.clear();
    });
    final result = await _runner.run(
      widget.playbook,
      _values,
      dryRun: true,
      onOutput: (_, line) => _appendLog(line),
    );
    if (!mounted) return;
    setState(() => _results.addAll(result.steps));
  }

  Future<void> _run() async {
    if (!_validateVariables()) return;
    final risk = widget.playbook.risk;
    if (risk != PlaybookRisk.safe) {
      final confirmed = await confirmRisk(
        context,
        title: 'Jalankan "${widget.playbook.name}"?',
        body: risk == PlaybookRisk.danger
            ? 'Playbook ini punya langkah berisiko tinggi. Pastikan backup '
                  'dan yakin dengan variabel yang diisi.'
            : 'Playbook ini mengubah layanan di server. Pratinjau dulu jika '
                  'belum yakin.',
        confirmLabel: 'Jalankan',
        destructive: risk == PlaybookRisk.danger,
      );
      if (!confirmed || !mounted) return;
      if (risk == PlaybookRisk.danger &&
          !await confirmWithPin(
            context,
            title: 'PIN untuk playbook berisiko',
            body: 'Masukkan PIN sebelum menjalankan langkah berisiko.',
          )) {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _running = true;
      _cancelRequested = false;
      _results.clear();
      _logs.clear();
    });
    final result = await _runner.run(
      widget.playbook,
      _values,
      cancelled: () => _cancelRequested,
      onApproval: _askApproval,
      onStepStart: (_, step) => _appendLog('▶ ${step.label}'),
      onStepDone: (_, stepResult) {
        if (!mounted) return;
        setState(() => _results.add(stepResult));
      },
      onOutput: (_, line) => _appendLog(line),
    );
    if (!mounted) return;
    setState(() => _running = false);
    await AuditService.instance.log(
      'Playbook',
      '${widget.playbook.name}: ${result.success ? 'sukses' : 'berhenti'} '
          '(${result.steps.length}/${widget.playbook.steps.length} langkah).',
      server: context.read<AppState>().serverKey,
      risk: switch (widget.playbook.risk) {
        PlaybookRisk.safe => 'safe',
        PlaybookRisk.warn => 'warn',
        PlaybookRisk.danger => 'danger',
      },
    );
    if (!mounted) return;
    snack(
      context,
      result.cancelled
          ? 'Playbook dihentikan.'
          : result.success
          ? 'Playbook selesai tanpa error.'
          : 'Playbook berhenti di langkah yang gagal.',
    );
  }

  Future<bool> _askApproval(PlaybookStep step) async {
    if (!mounted) return false;
    final message = step.command.trim();
    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(step.label),
        content: Text(
          message.isEmpty
              ? 'Lanjutkan ke langkah berikutnya?'
              : substitutePlaybookVariables(message, _values),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hentikan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    return approved == true;
  }

  void _appendLog(String line) {
    if (!mounted) return;
    setState(() => _logs.add(line));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScroll.hasClients) {
        _logScroll.jumpTo(_logScroll.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final playbook = widget.playbook;
    final riskColor = playbookRiskColor(playbook.risk);
    return Scaffold(
      appBar: AppBar(title: Text(playbook.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: iconFor(playbook.iconKey),
                  color: riskColor,
                  size: 46,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        playbook.description,
                        style: context.theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _Tag(
                            label: playbookRiskLabel(playbook.risk),
                            color: riskColor,
                          ),
                          _Tag(
                            label: '${playbook.steps.length} langkah',
                            color: Palette.sky,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (playbook.variables.isNotEmpty) ...[
            const SizedBox(height: 18),
            const SectionHeader(
              title: 'Variabel',
              subtitle: 'Nilai akan di-quote otomatis sebelum masuk perintah.',
            ),
            const SizedBox(height: 8),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (final entry in _variables.entries) ...[
                    TextField(
                      controller: entry.value,
                      enabled: !_running,
                      decoration: InputDecoration(
                        labelText: '{{${entry.key}}}',
                        hintText: switch (entry.key) {
                          'path' => '/var/www/app',
                          'branch' => 'main',
                          _ => entry.key,
                        },
                      ),
                    ),
                    if (entry.key != _variables.keys.last)
                      const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          const SectionHeader(
            title: 'Langkah',
            subtitle: 'Status berubah saat playbook berjalan.',
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < playbook.steps.length; index++)
            _StepStatusCard(
              index: index,
              step: playbook.steps[index],
              result: index < _results.length ? _results[index] : null,
              running: _running && index == _results.length,
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _running ? null : _preview,
                  icon: const Icon(Icons.preview_rounded),
                  label: const Text('Pratinjau'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: playbook.risk == PlaybookRisk.safe
                        ? Palette.pine
                        : playbook.risk == PlaybookRisk.warn
                        ? Palette.tangerineDeep
                        : Palette.rose,
                  ),
                  onPressed: _running ? null : _run,
                  icon: _running
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(_running ? 'Berjalan…' : 'Jalankan'),
                ),
              ),
            ],
          ),
          if (_running) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _cancelRequested = true),
                icon: const Icon(Icons.stop_rounded, color: Palette.rose),
                label: Text(
                  _cancelRequested
                      ? 'Menghentikan setelah langkah ini…'
                      : 'Hentikan setelah langkah ini',
                  style: const TextStyle(color: Palette.rose),
                ),
              ),
            ),
          ],
          if (_logs.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(
              title: 'Output',
              subtitle: 'Riwayat langkah ini. Disimpan juga di audit log.',
            ),
            const SizedBox(height: 8),
            Container(
              height: 210,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Palette.inkDeep,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Scrollbar(
                controller: _logScroll,
                child: ListView.builder(
                  controller: _logScroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: _logs.length,
                  itemBuilder: (_, index) => Text(
                    _logs[index],
                    style: const TextStyle(
                      color: Palette.neoGreen,
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepStatusCard extends StatelessWidget {
  final int index;
  final PlaybookStep step;
  final PlaybookStepResult? result;
  final bool running;

  const _StepStatusCard({
    required this.index,
    required this.step,
    this.result,
    required this.running,
  });

  @override
  Widget build(BuildContext context) {
    final done = result;
    final color = done == null
        ? (running ? Palette.tangerineDeep : context.textSoft)
        : done.ok
        ? Palette.pine
        : Palette.rose;
    final icon = done == null
        ? (running
              ? Icons.pending_rounded
              : Icons.radio_button_unchecked_rounded)
        : done.ok
        ? Icons.check_circle_rounded
        : Icons.error_rounded;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: color.withValues(alpha: 0.14),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${index + 1}. ${step.label}',
                    style: context.theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    done == null
                        ? (running ? 'Menjalankan…' : 'Menunggu')
                        : done.ok
                        ? 'Selesai dalam ${done.duration.inMilliseconds} ms'
                        : 'Gagal. Lihat output.',
                    style: context.theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;

  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
