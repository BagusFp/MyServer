import 'package:flutter/material.dart';

import '../core/confirm.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/playbook_models.dart';

class PlaybookEditorScreen extends StatefulWidget {
  final Playbook? initial;

  const PlaybookEditorScreen({super.key, this.initial});

  @override
  State<PlaybookEditorScreen> createState() => _PlaybookEditorScreenState();
}

class _PlaybookEditorScreenState extends State<PlaybookEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _variables;
  late List<PlaybookStep> _steps;
  late bool _stopOnFailure;

  @override
  void initState() {
    super.initState();
    final source = widget.initial;
    _name = TextEditingController(text: source?.name ?? '');
    _description = TextEditingController(text: source?.description ?? '');
    _variables = TextEditingController(
      text: source?.variables.join(', ') ?? '',
    );
    _steps = [...?source?.steps];
    _stopOnFailure = source?.stopOnFailure ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _variables.dispose();
    super.dispose();
  }

  List<String> get _variableNames {
    final raw = _variables.text
        .split(RegExp(r'[,;\n]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    return raw.toSet().toList();
  }

  Future<void> _addStep([int? index]) async {
    final existing = index == null ? null : _steps[index];
    final step = await showModalBottomSheet<PlaybookStep>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StepEditorSheet(initial: existing),
    );
    if (step == null) return;
    setState(() {
      if (index == null) {
        _steps.add(step);
      } else {
        _steps[index] = step;
      }
    });
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      snack(context, 'Beri nama playbook dulu.');
      return;
    }
    if (_steps.isEmpty) {
      snack(context, 'Tambahkan minimal satu langkah.');
      return;
    }
    final source = widget.initial;
    final playbook = Playbook(
      id: source?.id ?? 'custom-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      description: _description.text.trim(),
      iconKey: source?.iconKey ?? 'bolt',
      variables: _variableNames,
      steps: _steps,
      builtIn: false,
      stopOnFailure: _stopOnFailure,
    );
    Navigator.pop(context, playbook);
  }

  String _stepSummary(PlaybookStep step) {
    return switch (step.kind) {
      PlaybookStepKind.command => step.command,
      PlaybookStepKind.check => 'Cek: ${step.command}',
      PlaybookStepKind.service => 'systemctl ${step.action} ${step.unit}',
      PlaybookStepKind.wait => 'Tunggu ${step.seconds} detik',
      PlaybookStepKind.approval =>
        'Persetujuan: ${step.command.isEmpty ? step.label : step.command}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit playbook' : 'Playbook baru'),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('Simpan'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nama playbook',
                    hintText: 'Deploy staging',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi',
                    hintText: 'Apa yang dilakukan dan kapan dipakai?',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _variables,
                  decoration: const InputDecoration(
                    labelText: 'Variabel (pisahkan koma)',
                    hintText: 'path, branch',
                    helperText:
                        'Dipakai di perintah sebagai {{path}}. Nilai otomatis '
                        'di-quote.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(
            title: 'Langkah',
            subtitle: 'Dijalankan berurutan dari atas ke bawah.',
            action: TextButton.icon(
              onPressed: () => _addStep(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Tambah'),
            ),
          ),
          const SizedBox(height: 8),
          if (_steps.isEmpty)
            SoftCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const IconBadge(
                    icon: Icons.playlist_add_rounded,
                    color: Palette.lavender,
                    size: 46,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada langkah',
                    style: context.theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Mulai dengan perintah cek, lalu aksi, lalu verifikasi.',
                    textAlign: TextAlign.center,
                    style: context.theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _addStep(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Tambah langkah'),
                  ),
                ],
              ),
            )
          else
            for (var index = 0; index < _steps.length; index++) ...[
              _StepCard(
                index: index,
                step: _steps[index],
                summary: _stepSummary(_steps[index]),
                onEdit: () => _addStep(index),
                onDelete: () => setState(() => _steps.removeAt(index)),
                onUp: index == 0
                    ? null
                    : () => setState(() {
                        final item = _steps.removeAt(index);
                        _steps.insert(index - 1, item);
                      }),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Berhenti saat langkah gagal'),
              subtitle: const Text(
                'Disarankan. Mencegah langkah berikutnya berjalan di server '
                'yang belum siap.',
              ),
              value: _stopOnFailure,
              onChanged: (value) => setState(() => _stopOnFailure = value),
            ),
          ),
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.all(14),
            color: Palette.tangerine.withValues(alpha: 0.10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: Palette.tangerineDeep,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Langkah "Berisiko" meminta konfirmasi dan PIN sebelum '
                    'playbook dijalankan. Selalu uji dengan tombol Pratinjau.',
                    style: context.theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int index;
  final PlaybookStep step;
  final String summary;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onUp;

  const _StepCard({
    required this.index,
    required this.step,
    required this.summary,
    required this.onEdit,
    required this.onDelete,
    this.onUp,
  });

  @override
  Widget build(BuildContext context) {
    final color = switch (step.risk) {
      PlaybookRisk.safe => Palette.pine,
      PlaybookRisk.warn => Palette.tangerineDeep,
      PlaybookRisk.danger => Palette.rose,
    };
    final icon = switch (step.kind) {
      PlaybookStepKind.command => Icons.terminal_rounded,
      PlaybookStepKind.check => Icons.fact_check_rounded,
      PlaybookStepKind.service => Icons.settings_power_rounded,
      PlaybookStepKind.wait => Icons.timer_rounded,
      PlaybookStepKind.approval => Icons.pan_tool_alt_rounded,
    };
    return SoftCard(
      padding: const EdgeInsets.all(12),
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: color.withValues(alpha: 0.14),
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        step.label,
                        style: context.theme.textTheme.titleSmall,
                      ),
                    ),
                    if (step.sudo)
                      Container(
                        margin: const EdgeInsets.only(right: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Palette.lavender.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'sudo',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Palette.lavender,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              if (onUp != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Naikkan',
                  onPressed: onUp,
                  icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 18),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Hapus langkah',
                onPressed: onDelete,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepEditorSheet extends StatefulWidget {
  final PlaybookStep? initial;

  const _StepEditorSheet({this.initial});

  @override
  State<_StepEditorSheet> createState() => _StepEditorSheetState();
}

class _StepEditorSheetState extends State<_StepEditorSheet> {
  late PlaybookStepKind _kind;
  late PlaybookRisk _risk;
  late final TextEditingController _label;
  late final TextEditingController _command;
  late final TextEditingController _unit;
  late final TextEditingController _seconds;
  late String _action;
  late bool _sudo;

  @override
  void initState() {
    super.initState();
    final source = widget.initial;
    _kind = source?.kind ?? PlaybookStepKind.command;
    _risk = source?.risk ?? PlaybookRisk.safe;
    _label = TextEditingController(text: source?.label ?? '');
    _command = TextEditingController(text: source?.command ?? '');
    _unit = TextEditingController(text: source?.unit ?? '');
    _seconds = TextEditingController(text: '${source?.seconds ?? 2}');
    _action = source?.action ?? 'restart';
    _sudo = source?.sudo ?? false;
  }

  @override
  void dispose() {
    _label.dispose();
    _command.dispose();
    _unit.dispose();
    _seconds.dispose();
    super.dispose();
  }

  void _save() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      snack(context, 'Beri label langkah.');
      return;
    }
    if ((_kind == PlaybookStepKind.command ||
            _kind == PlaybookStepKind.check) &&
        _command.text.trim().isEmpty) {
      snack(context, 'Isi perintah shell.');
      return;
    }
    if (_kind == PlaybookStepKind.service && _unit.text.trim().isEmpty) {
      snack(context, 'Isi unit systemd, mis. nginx.');
      return;
    }
    final step = PlaybookStep(
      id: widget.initial?.id ?? 'step-${DateTime.now().millisecondsSinceEpoch}',
      kind: _kind,
      label: label,
      command: _command.text.trim(),
      unit: _unit.text.trim(),
      action: _action,
      seconds: (int.tryParse(_seconds.text.trim()) ?? 2).clamp(1, 3600),
      sudo: _sudo,
      risk: _risk,
    );
    Navigator.pop(context, step);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.initial == null ? 'Tambah langkah' : 'Edit langkah',
              style: context.theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<PlaybookStepKind>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Jenis langkah'),
              items: const [
                DropdownMenuItem(
                  value: PlaybookStepKind.command,
                  child: Text('Perintah shell'),
                ),
                DropdownMenuItem(
                  value: PlaybookStepKind.check,
                  child: Text('Cek (gagal jika exit code ≠ 0)'),
                ),
                DropdownMenuItem(
                  value: PlaybookStepKind.service,
                  child: Text('Layanan systemd'),
                ),
                DropdownMenuItem(
                  value: PlaybookStepKind.wait,
                  child: Text('Tunggu'),
                ),
                DropdownMenuItem(
                  value: PlaybookStepKind.approval,
                  child: Text('Minta persetujuan'),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _kind = value ?? PlaybookStepKind.command),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _label,
              decoration: const InputDecoration(
                labelText: 'Label langkah',
                hintText: 'Tes konfigurasi Nginx',
              ),
            ),
            if (_kind == PlaybookStepKind.command ||
                _kind == PlaybookStepKind.check ||
                _kind == PlaybookStepKind.approval) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _command,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(
                  labelText: _kind == PlaybookStepKind.approval
                      ? 'Pesan persetujuan (opsional)'
                      : 'Perintah',
                  hintText: _kind == PlaybookStepKind.approval
                      ? 'Lanjutkan deploy ke produksi?'
                      : 'nginx -t',
                  helperText: 'Boleh memakai {{nama_variabel}}.',
                ),
              ),
            ],
            if (_kind == PlaybookStepKind.service) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unit systemd',
                  hintText: 'nginx',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _action,
                decoration: const InputDecoration(labelText: 'Aksi'),
                items: const [
                  DropdownMenuItem(value: 'restart', child: Text('restart')),
                  DropdownMenuItem(value: 'reload', child: Text('reload')),
                  DropdownMenuItem(value: 'start', child: Text('start')),
                  DropdownMenuItem(value: 'stop', child: Text('stop')),
                ],
                onChanged: (value) =>
                    setState(() => _action = value ?? 'restart'),
              ),
            ],
            if (_kind == PlaybookStepKind.wait) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _seconds,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Durasi (detik)',
                  hintText: '5',
                ),
              ),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<PlaybookRisk>(
              initialValue: _risk,
              decoration: const InputDecoration(labelText: 'Tingkat risiko'),
              items: const [
                DropdownMenuItem(
                  value: PlaybookRisk.safe,
                  child: Text('Aman — hanya membaca / reload'),
                ),
                DropdownMenuItem(
                  value: PlaybookRisk.warn,
                  child: Text('Perlu perhatian — mengubah layanan'),
                ),
                DropdownMenuItem(
                  value: PlaybookRisk.danger,
                  child: Text('Berisiko — hapus / migrasi / restart'),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _risk = value ?? PlaybookRisk.safe),
            ),
            if (_kind == PlaybookStepKind.command ||
                _kind == PlaybookStepKind.check) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Jalankan dengan sudo'),
                subtitle: const Text(
                  'Password dikirim lewat stdin, bukan argv.',
                ),
                value: _sudo,
                onChanged: (value) => setState(() => _sudo = value),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Simpan langkah'),
            ),
          ],
        ),
      ),
    );
  }
}
