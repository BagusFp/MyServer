import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/pin_prompt.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/disk_rescue_service.dart';
import '../state/app_state.dart';

class DiskRescueScreen extends StatefulWidget {
  const DiskRescueScreen({super.key});

  @override
  State<DiskRescueScreen> createState() => _DiskRescueScreenState();
}

class _DiskRescueScreenState extends State<DiskRescueScreen> {
  late final DiskRescueService _service;
  DiskScanResult? _scan;
  final Set<String> _selected = {};
  final List<String> _logs = [];
  DiskCleanResult? _result;
  List<LargeFile> _largeFiles = const [];
  bool _loading = true;
  bool _cleaning = false;
  bool _scanningLarge = false;
  final _logScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _service = DiskRescueService(context.read<AppState>().ssh);
    _scanNow();
  }

  @override
  void dispose() {
    _logScroll.dispose();
    super.dispose();
  }

  Future<void> _scanNow() async {
    setState(() {
      _loading = true;
      _result = null;
      _logs.clear();
    });
    final result = await _service.scan();
    if (!mounted) return;
    setState(() {
      _scan = result;
      _selected
        ..clear()
        ..addAll(
          result.candidates
              .where((candidate) => candidate.selectedByDefault)
              .map((candidate) => candidate.id),
        );
      _loading = false;
    });
  }

  List<DiskRescueCandidate> get _selectedCandidates =>
      (_scan?.candidates ?? const [])
          .where((candidate) => _selected.contains(candidate.id))
          .toList();

  int get _selectedBytes => _selectedCandidates.fold<int>(
    0,
    (sum, item) => sum + item.estimatedBytes,
  );

  Future<void> _preview() async {
    final selected = _selectedCandidates;
    if (selected.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pratinjau perintah', style: ctx.theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Tidak ada yang dijalankan di tahap ini.',
                style: ctx.theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: selected.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final candidate = selected[index];
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Palette.inkDeep,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            candidate.title,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            candidate.command,
                            style: const TextStyle(
                              color: Palette.neoGreen,
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _clean() async {
    final selected = _selectedCandidates;
    if (selected.isEmpty) return;
    final confirmed = await confirmRisk(
      context,
      title: 'Bersihkan ${selected.length} kandidat?',
      body:
          'Perkiraan ruang kembali: '
          '${DiskRescueService.formatBytes(_selectedBytes)}.\n\n'
          'Tindakan ini langsung menghapus file di server dan dicatat di '
          'audit log. Tidak ada undo.',
      confirmLabel: 'Bersihkan sekarang',
    );
    if (!confirmed || !mounted) return;
    if (!await confirmWithPin(
      context,
      title: 'PIN untuk Disk Rescue',
      body: 'Konfirmasi PIN sebelum menghapus file di server.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _cleaning = true;
      _result = null;
      _logs.clear();
    });
    final result = await _service.clean(
      selected,
      onOutput: (line) {
        if (!mounted) return;
        setState(() => _logs.add(line));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_logScroll.hasClients) {
            _logScroll.jumpTo(_logScroll.position.maxScrollExtent);
          }
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _cleaning = false;
      _result = result;
      if (result.after != null && _scan != null) {
        _scan = DiskScanResult(
          space: result.after,
          candidates: _scan!.candidates,
        );
      }
    });
    snack(
      context,
      result.success
          ? 'Disk Rescue selesai. ${DiskRescueService.formatBytes(result.freedKb * 1024)} kembali.'
          : 'Selesai dengan beberapa error. Lihat output di bawah.',
    );
  }

  Future<void> _findLargeFiles() async {
    setState(() => _scanningLarge = true);
    final files = await _service.largeFiles();
    if (!mounted) return;
    setState(() {
      _largeFiles = files;
      _scanningLarge = false;
    });
    if (files.isEmpty) {
      snack(context, 'Tidak ada file di atas 200 MB.');
    }
  }

  Future<void> _deleteLarge(LargeFile file) async {
    final confirmed = await confirmRisk(
      context,
      title: 'Hapus file besar?',
      body:
          '${file.path}\n\n${file.sizeLabel} akan dihapus permanen dari '
          'server. Pastikan file ini bukan database, image, atau backup aktif.',
      confirmLabel: 'Hapus file',
    );
    if (!confirmed || !mounted) return;
    if (!await confirmWithPin(
      context,
      title: 'PIN untuk hapus file',
      body: 'Masukkan PIN sebelum menghapus ${file.sizeLabel}.',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await _service.deleteLargeFile(file.path);
      if (!mounted) return;
      setState(
        () => _largeFiles = _largeFiles
            .where((item) => item.path != file.path)
            .toList(),
      );
      snack(context, 'File dihapus. ${file.sizeLabel} kembali.');
    } catch (e) {
      if (!mounted) return;
      snack(context, 'Gagal menghapus file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scan = _scan;
    final space = scan?.space;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Disk Rescue'),
        actions: [
          IconButton(
            tooltip: 'Pindai ulang',
            onPressed: _loading || _cleaning ? null : _scanNow,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          const PageHeader(
            eyebrow: 'rawat • disk',
            title: 'Disk Rescue',
            subtitle:
                'Temukan ruang yang bisa diamankan tanpa menebak-nebak. '
                'Pratinjau dulu, hapus kemudian.',
            icon: Icons.cleaning_services_rounded,
            accent: Palette.lavender,
          ),
          const SizedBox(height: 18),
          if (_loading)
            const SkeletonCard(lines: 6)
          else if (scan?.error != null)
            SoftCard(
              padding: const EdgeInsets.all(16),
              color: Palette.rose.withValues(alpha: 0.10),
              child: Text('Gagal memindai disk: ${scan!.error}'),
            )
          else ...[
            if (space != null) _DiskHero(space: space),
            const SizedBox(height: 18),
            SectionHeader(
              title: 'Kandidat pembersihan',
              subtitle:
                  'Pilih yang aman. Kandidat hati-hati tidak aktif '
                  'secara default.',
            ),
            const SizedBox(height: 8),
            if (scan == null || scan.candidates.isEmpty)
              const EmptyState(
                icon: Icons.check_circle_outline_rounded,
                color: Palette.pine,
                title: 'Tidak ada kandidat',
                body:
                    'Disk relatif bersih, atau perintah pembersihan tidak '
                    'tersedia di server ini.',
              )
            else
              for (final candidate in scan.candidates) ...[
                _CandidateCard(
                  candidate: candidate,
                  selected: _selected.contains(candidate.id),
                  enabled: !_cleaning,
                  onChanged: (value) => setState(() {
                    if (value) {
                      _selected.add(candidate.id);
                    } else {
                      _selected.remove(candidate.id);
                    }
                  }),
                ),
                const SizedBox(height: 10),
              ],
            if (scan != null && scan.candidates.isNotEmpty) ...[
              const SizedBox(height: 4),
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const IconBadge(
                      icon: Icons.savings_rounded,
                      color: Palette.pine,
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_selected.length} kandidat dipilih',
                            style: context.theme.textTheme.titleSmall,
                          ),
                          Text(
                            'Estimasi kembali '
                            '${DiskRescueService.formatBytes(_selectedBytes)}',
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _selected.isEmpty || _cleaning
                          ? null
                          : _preview,
                      icon: const Icon(Icons.preview_rounded),
                      label: const Text('Pratinjau'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Palette.rose,
                      ),
                      onPressed: _selected.isEmpty || _cleaning ? null : _clean,
                      icon: _cleaning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cleaning_services_rounded),
                      label: Text(_cleaning ? 'Membersihkan…' : 'Bersihkan'),
                    ),
                  ),
                ],
              ),
            ],
            if (_logs.isNotEmpty) ...[
              const SizedBox(height: 16),
              _ConsoleBox(lines: _logs, controller: _logScroll),
            ],
            if (_result != null) ...[
              const SizedBox(height: 12),
              _ResultCard(result: _result!),
            ],
            const SizedBox(height: 22),
            SectionHeader(
              title: 'File besar',
              subtitle: 'Cari file di atas 200 MB. Hapus hanya setelah dicek.',
              action: _scanningLarge
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton.icon(
                      onPressed: _findLargeFiles,
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Pindai'),
                    ),
            ),
            const SizedBox(height: 8),
            if (_largeFiles.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _scanningLarge
                      ? 'Mencari file besar…'
                      : 'Belum dipindai. Ini bisa memakan waktu di disk besar.',
                  style: context.theme.textTheme.bodySmall,
                ),
              )
            else
              for (final file in _largeFiles) ...[
                SoftCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const IconBadge(
                        icon: Icons.insert_drive_file_rounded,
                        color: Palette.tangerineDeep,
                        size: 38,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.path,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              file.sizeLabel,
                              style: context.theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus file',
                        onPressed: () => _deleteLarge(file),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Palette.rose,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ],
      ),
    );
  }
}

class _DiskHero extends StatelessWidget {
  final DiskSpace space;

  const _DiskHero({required this.space});

  @override
  Widget build(BuildContext context) {
    final color = space.percent >= 90
        ? Palette.rose
        : space.percent >= 80
        ? Palette.tangerineDeep
        : Palette.pine;
    return GradientCard(
      gradient: LinearGradient(
        colors: [color, Color.lerp(color, Palette.ink, 0.35)!],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storage_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                'Penyimpanan root',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              Text(
                '${space.percent.toStringAsFixed(0)}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 30,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: space.percent / 100,
              minHeight: 9,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeroStat(label: 'Terpakai', value: space.usedLabel),
              _HeroStat(label: 'Tersedia', value: space.availableLabel),
              _HeroStat(label: 'Total', value: space.totalLabel),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;

  const _HeroStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  final DiskRescueCandidate candidate;
  final bool selected;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _CandidateCard({
    required this.candidate,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final color = candidate.destructive ? Palette.tangerineDeep : Palette.pine;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      onTap: enabled ? () => onChanged(!selected) : null,
      borderColor: selected ? color.withValues(alpha: 0.5) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: selected,
            activeColor: color,
            onChanged: enabled ? (value) => onChanged(value ?? false) : null,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        candidate.title,
                        style: context.theme.textTheme.titleSmall,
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
                        candidate.riskLabel,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  candidate.detail,
                  style: context.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(
                  '± ${candidate.estimateLabel}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: color,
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

class _ConsoleBox extends StatelessWidget {
  final List<String> lines;
  final ScrollController? controller;

  const _ConsoleBox({required this.lines, this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Palette.inkDeep,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Scrollbar(
        controller: controller,
        child: ListView.builder(
          controller: controller,
          padding: const EdgeInsets.all(12),
          itemCount: lines.length,
          itemBuilder: (_, index) => Text(
            lines[index],
            style: const TextStyle(
              color: Palette.neoGreen,
              fontFamily: 'monospace',
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final DiskCleanResult result;

  const _ResultCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final freed = result.freedKb * 1024;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      color: (result.success ? Palette.pine : Palette.rose).withValues(
        alpha: 0.10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.success
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
                color: result.success ? Palette.pine : Palette.rose,
              ),
              const SizedBox(width: 8),
              Text(
                result.success ? 'Pembersihan selesai' : 'Selesai dengan error',
                style: context.theme.textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${DiskRescueService.formatBytes(freed)} benar-benar kembali '
            '(estimasi ${DiskRescueService.formatBytes(result.estimatedBytes)}).',
            style: context.theme.textTheme.bodyMedium,
          ),
          if (result.before != null && result.after != null) ...[
            const SizedBox(height: 10),
            MeterBar(result.after!.percent, Palette.pine),
            const SizedBox(height: 4),
            Text(
              '${result.before!.percent.toStringAsFixed(0)}% → '
              '${result.after!.percent.toStringAsFixed(0)}% terpakai',
              style: context.theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
