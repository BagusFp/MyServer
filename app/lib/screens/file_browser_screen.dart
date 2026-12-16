import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/audit_service.dart';
import '../services/remote_file_service.dart';
import '../services/transfer_service.dart';
import '../state/app_state.dart';
import 'file_editor_screen.dart';
import 'transfers_screen.dart';
import '../core/confirm.dart';

class FileBrowserScreen extends StatefulWidget {
  const FileBrowserScreen({super.key});

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  late final RemoteFileService _files;
  final _pathController = TextEditingController();
  final _searchController = TextEditingController();
  List<RemoteEntry> _entries = [];
  List<RemoteEntry> _searchResults = [];
  bool _loading = true;
  bool _isGrid = true;
  bool _searching = false;
  bool _remoteSearch = false;
  bool _selecting = false;
  final Set<String> _selected = <String>{};
  String? _error;
  int _wasActive = 0;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _files = state.files;
    _wasActive = TransferQueue.instance.activeCount;
    TransferQueue.instance.addListener(_onTransfers);
    _openHome();
  }

  /// Mulai dari home directory user SSH, bukan hardcoded `/root`, supaya
  /// login non-root tidak langsung gagal dengan `No such file`.
  Future<void> _openHome() async {
    final home = await _files.homeDir();
    if (!mounted) return;
    _pathController.text = home;
    await _load();
    if (!mounted) return;
    if (_error != null && _error!.isNotEmpty && home != '/') {
      _pathController.text = '/';
      await _load();
    }
  }

  void _onTransfers() {
    if (!mounted) return;
    final active = TransferQueue.instance.activeCount;
    if (_wasActive > 0 && active == 0) {
      _load();
    }
    _wasActive = active;
    setState(() {});
  }

  @override
  void dispose() {
    TransferQueue.instance.removeListener(_onTransfers);
    _pathController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String get _path => _pathController.text.trim().isEmpty
      ? '/'
      : _pathController.text.trim();

  bool get _inTrash => RemoteFileService.isTrashPath(_path);

  List<RemoteEntry> get _visibleEntries {
    final query = _searchController.text.trim().toLowerCase();
    if (_remoteSearch) return _searchResults;
    if (query.isEmpty) return _entries;
    return _entries
        .where((e) => e.name.toLowerCase().contains(query))
        .toList();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _remoteSearch = false;
      _searchResults = [];
    });
    try {
      final entries = await _files.list(_path);
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _describeError(e);
        _loading = false;
      });
    }
  }

  String _describeError(Object error) {
    final text = '$error'.toLowerCase();
    if (text.contains('no such file')) {
      return L10n.t('file.errNoSuch', {'path': _path});
    }
    if (text.contains('permission denied')) {
      return L10n.t('file.errPermission', {'path': _path});
    }
    if (text.contains('open failed') || text.contains('channelopen')) {
      return L10n.t('file.errChannel');
    }
    return '$error';
  }

  void _go(String path) {
    _pathController.text = path;
    _searchController.clear();
    _searching = false;
    _remoteSearch = false;
    _load();
  }

  void _goUp() {
    final parts = _path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return;
    parts.removeLast();
    _go('/${parts.join('/')}');
  }

  Future<void> _searchRemote() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await _files.search(_path, query);
      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _remoteSearch = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _describeError(e);
        _loading = false;
      });
    }
  }

  Future<void> _upload() async {
    final result = await FilePicker.pickFiles(allowMultiple: true);
    final files = result?.files.where((f) => f.path != null).toList() ?? [];
    if (files.isEmpty || !mounted) return;
    final queue = TransferQueue.instance;
    for (final file in files) {
      await queue.enqueueUpload(file.path!, _path);
    }
    if (!mounted) return;
    _openTransfersToast('${files.length} file masuk antrean unggah.');
  }

  void _openTransfersToast(String message) {
    snack(context, message, action: SnackBarAction(
          label: 'Lihat antrean',
          onPressed: _openTransfers,
        ));
  }

  void _openTransfers() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TransfersScreen()),
    );
  }

  Future<void> _openEditor(RemoteEntry entry, {bool readOnly = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileEditorScreen(
          files: _files,
          path: entry.path,
          name: entry.name,
          readOnly: readOnly,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<String?> _textInput({
    required String title,
    required String label,
    String initial = '',
    String? helper,
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (helper != null) ...[
              Text(helper, style: ctx.theme.textTheme.bodySmall),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              autocorrect: false,
              decoration: InputDecoration(labelText: label),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(L10n.t('common.save')),
          ),
        ],
      ),
    );
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> _newFolder() async {
    final name = await _textInput(
      title: L10n.t('file.newFolder'),
      label: L10n.t('file.folderName'),
    );
    if (name == null) return;
    try {
      await _files.mkdir(_path, name);
      await _load();
      if (!mounted) return;
      _toast(L10n.t('file.created'));
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _newFile() async {
    final name = await _textInput(
      title: L10n.t('file.newFile'),
      label: L10n.t('file.fileName'),
    );
    if (name == null) return;
    try {
      await _files.createFile(_path, name);
      await _load();
      if (!mounted) return;
      _toast(L10n.t('file.created'));
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _chown(RemoteEntry entry) async {
    final owner = await _textInput(
      title: L10n.t('file.chownTitle'),
      label: L10n.t('file.owner'),
      helper: '${L10n.t('file.chownHint')}\n${entry.path}',
      initial: 'www-data:www-data',
    );
    if (owner == null) return;
    try {
      await _files.chown(entry.path, owner);
      await _load();
      if (!mounted) return;
      _toast('${entry.name}: $owner');
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<String?> _pickDirectory(String title) {
    return showDialog<String>(
      context: context,
      builder: (_) => _DirectoryPicker(
        files: _files,
        title: title,
        initialPath: _path,
      ),
    );
  }

  Future<void> _copySingle(RemoteEntry entry) async {
    final target = await _pickDirectory(L10n.t('file.copyTo'));
    if (target == null) return;
    try {
      await _files.copy(entry.path, target);
      await _load();
      if (!mounted) return;
      _toast(L10n.t('file.copied', {'path': target}));
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _moveSingle(RemoteEntry entry) async {
    final target = await _pickDirectory(L10n.t('file.moveTo'));
    if (target == null) return;
    try {
      await _files.move(entry.path, target);
      await _load();
      if (!mounted) return;
      _toast(L10n.t('file.moved', {'path': target}));
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _batchTransfer({required bool move}) async {
    if (_selected.isEmpty) return;
    final target = await _pickDirectory(
      move ? L10n.t('file.moveTo') : L10n.t('file.copyTo'),
    );
    if (target == null || !mounted) return;
    if (target == _path) {
      _toast(L10n.t('file.destination'));
      return;
    }
    final paths = _selected.toList();
    var done = 0;
    final failed = <String>[];
    for (final path in paths) {
      try {
        if (move) {
          await _files.move(path, target);
        } else {
          await _files.copy(path, target);
        }
        done++;
      } catch (e) {
        failed.add('${path.split('/').last}: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    await _load();
    if (!mounted) return;
    _toast(failed.isEmpty
        ? L10n.t(move ? 'file.moved' : 'file.copied', {'path': target})
        : '$done/${paths.length} — ${failed.first}');
  }

  Future<void> _downloadSelected() async {
    if (_selected.isEmpty) return;
    final entries = _entries
        .where((e) => _selected.contains(e.path) && !e.isDir)
        .toList();
    if (entries.isEmpty) {
      _toast('Pilih file (bukan folder) untuk diunduh.');
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final target = Directory('${dir.path}/serversaku/downloads')
      ..createSync(recursive: true);
    for (final entry in entries) {
      await TransferQueue.instance.enqueueDownload(
        entry.path,
        '${target.path}/${entry.name}',
      );
    }
    if (!mounted) return;
    _openTransfersToast('${entries.length} file masuk antrean unduh.');
  }

  void _selectAll() {
    setState(() {
      final visible = _visibleEntries.map((e) => e.path).toSet();
      if (_selected.containsAll(visible) && visible.isNotEmpty) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(visible);
      }
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  Future<void> _delete(RemoteEntry entry) async {
    final permanent = RemoteFileService.isTrashPath(entry.path);
    final type = entry.isDir
        ? (L10n.current == AppLanguage.id ? 'folder' : 'folder')
        : (L10n.current == AppLanguage.id ? 'file' : 'file');
    final confirmed = await confirmRisk(context, title: permanent ? L10n.t('file.deletePermanentTitle') : L10n.t('file.deleteTitle', {'type': type}), body: permanent ? L10n.t('file.deletePermanentBody', {'path': entry.path}) : L10n.t('file.deleteBody', {'path': entry.path}), confirmLabel: permanent ? L10n.t('file.deletePermanent') : L10n.t('common.delete'));
    if (confirmed != true || !mounted) return;
        try {
      String? trashPath;
      if (permanent) {
        await _files.delete(entry.path);
      } else {
        trashPath = await _files.trash(entry.path);
      }
      AuditService.record(
        permanent ? 'Hapus file permanen' : 'Pindahkan file ke trash',
        entry.path,
        server: context.read<AppState>().serverKey,
        risk: permanent ? 'danger' : 'warn',
      );
      await _load();
      if (!mounted) return;
      snack(context, permanent
              ? '${entry.name} — ${L10n.t('file.deletedPermanent')}'
              : '${entry.name} — ${L10n.t('file.trashed')}', action: trashPath == null
              ? null
              : SnackBarAction(
                  label: L10n.t('file.undo'),
                  onPressed: () async {
                    try {
                      await _files.restore(trashPath!, entry.path);
                      await _load();
                    } catch (_) {}
                  },
                ));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  void _tapEntry(RemoteEntry entry) {
    if (!_selecting) {
      _view(entry);
      return;
    }
    setState(() {
      if (_selected.contains(entry.path)) {
        _selected.remove(entry.path);
      } else {
        _selected.add(entry.path);
      }
    });
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    final permanentPaths = _selected
        .where(RemoteFileService.isTrashPath)
        .toList();
    final trashedPaths = _selected
        .where((path) => !RemoteFileService.isTrashPath(path))
        .toList();
    final confirmed = await confirmRisk(context, title: L10n.t('file.deleteSelected'), body: L10n.t('file.deleteSelectedBody', {'permanent': '${permanentPaths.length}', 'trashed': '${trashedPaths.length}'}), confirmLabel: L10n.t('common.delete'));
    if (confirmed != true || !mounted) return;
        final total = permanentPaths.length + trashedPaths.length;
    final moved = <MapEntry<String, String>>[];
    var deleted = 0;
    final failed = <String>[];
    for (final path in permanentPaths) {
      try {
        await _files.delete(path);
        deleted++;
      } catch (_) {
        failed.add(path);
      }
    }
    for (final path in trashedPaths) {
      try {
        moved.add(MapEntry(await _files.trash(path), path));
      } catch (_) {
        failed.add(path);
      }
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    await _load();
    if (!mounted) return;
    snack(context, '${deleted + moved.length}/$total berhasil'
          '${deleted > 0 ? ' • $deleted permanen' : ''}'
          '${moved.isNotEmpty ? ' • ${moved.length} ${L10n.t('file.trashed')}' : ''}'
          '${failed.isEmpty ? '' : ' • ${failed.length} gagal'}', action: moved.isEmpty
            ? null
            : SnackBarAction(
                label: L10n.t('file.undo'),
                onPressed: () async {
                  for (final item in moved) {
                    try {
                      await _files.restore(item.key, item.value);
                    } catch (_) {}
                  }
                  await _load();
                },
              ));
  }

  Future<void> _emptyTrash() async {
    final confirmed = await confirmRisk(context, title: L10n.t('file.emptyTrashTitle'), body: L10n.t('file.emptyTrashBody'), confirmLabel: L10n.t('common.run'));
    if (confirmed != true || !mounted) return;
        try {
      await _files.emptyTrash();
      await _load();
      if (!mounted) return;
      snack(context, L10n.t('file.emptyTrashDone'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _showProperties(RemoteEntry entry) async {
    try {
      final info = await _files.stat(entry.path);
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (ctx) {
          String formatDate(DateTime? value) {
            if (value == null) return '—';
            final local = value.toLocal();
            final two = (int n) => n.toString().padLeft(2, '0');
            return '${two(local.day)}/${two(local.month)}/${local.year} '
                '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
          }

          Widget row(String label, String value) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 104,
                      child: Text(
                        label,
                        style: ctx.theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: ctx.theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        value,
                        style: ctx.theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              );

          final perm = info.mode.isEmpty
              ? '—'
              : '${info.mode}  ${info.permissions}';
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      entry.isDir
                          ? Icons.folder_rounded
                          : Icons.insert_drive_file_rounded,
                      color: Palette.tangerineDeep,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ctx.theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: L10n.t('file.copyPath'),
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: entry.path));
                        snack(ctx, L10n.t('common.copied'));
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                row(L10n.t('file.type'),
                    L10n.t('file.kind.${info.kind}')),
                row(L10n.t('file.path'), entry.path),
                row(
                  L10n.t('file.size'),
                  entry.isDir
                      ? '—'
                      : _size(info.size ?? entry.size ?? 0),
                ),
                row(
                    L10n.t('file.permissions'),
                    perm),
                row(L10n.t('file.owner'), '${info.uid ?? '—'}'),
                row(L10n.t('file.group'), '${info.gid ?? '—'}'),
                row(L10n.t('file.modified'), formatDate(info.modified)),
                row(L10n.t('file.accessed'), formatDate(info.accessed)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!entry.isDir)
                      TextButton.icon(
                        onPressed: () => _download(entry),
                        icon: const Icon(Icons.download_rounded),
                        label: Text(L10n.t('common.download')),
                      ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(L10n.t('common.close')),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _download(RemoteEntry entry) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final target = Directory('${dir.path}/serversaku/downloads')
        ..createSync(recursive: true);
      final local = '${target.path}/${entry.name}';
      await TransferQueue.instance.enqueueDownload(entry.path, local);
      if (!mounted) return;
      _openTransfersToast('${entry.name} masuk antrean unduh.');
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _extractArchive(RemoteEntry entry) async {
    if (!RemoteFileService.isArchive(entry.name)) {
      _toast('File ini bukan arsip yang didukung.');
      return;
    }
    final target = await _pickDirectory('Ekstrak ke folder');
    if (target == null) return;
    _toast('Mengekstrak ${entry.name}…');
    try {
      final message = await _files.extractArchive(entry.path, target);
      AuditService.record(
        'Ekstrak arsip',
        '${entry.path} → $target',
        server: context.read<AppState>().serverKey,
        risk: 'warn',
      );
      await _load();
      if (!mounted) return;
      _toast(message);
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _compressPaths(
    List<String> paths, {
    String? suggestedName,
  }) async {
    if (paths.isEmpty) return;
    final controller = TextEditingController(
      text: suggestedName ?? 'arsip-${DateTime.now().millisecondsSinceEpoch}.tar.gz',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Buat arsip'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Akhiran .zip memakai ZIP, selain itu TAR.GZ.',
              style: ctx.theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nama arsip'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    var finalName = name;
    if (!RemoteFileService.isZip(finalName) &&
        RemoteFileService.archiveExtension(finalName) == null) {
      finalName = '$finalName.tar.gz';
    }
    final target =
        _path == '/' ? '/$finalName' : '$_path/$finalName';
    setState(() => _loading = true);
    try {
      final output = await _files.compressArchive(
        paths,
        target,
        zip: RemoteFileService.isZip(finalName),
      );
      AuditService.record(
        'Buat arsip',
        '$output dari ${paths.length} item',
        server: context.read<AppState>().serverKey,
        risk: 'warn',
      );
      await _load();
      if (!mounted) return;
      _toast('Arsip dibuat: $output');
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _compressSelected() async {
    final paths = _selected.toList();
    if (paths.isEmpty) {
      _toast('Pilih item yang ingin dikompres.');
      return;
    }
    await _compressPaths(paths);
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
  }

  Future<void> _compressSingle(RemoteEntry entry) =>
      _compressPaths([entry.path], suggestedName: '${entry.name}.tar.gz');

  Future<void> _showArchiveContents(RemoteEntry entry) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: SizedBox(
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.name, style: ctx.theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder<List<String>>(
                  future: _files.archiveEntries(entry.path),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Text(
                        '${snapshot.error}',
                        style: const TextStyle(color: Palette.rose),
                      );
                    }
                    final items = snapshot.data ?? const [];
                    if (items.isEmpty) {
                      return Text(L10n.t('common.empty'));
                    }
                    return ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, index) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.insert_drive_file_rounded),
                        title: Text(
                          items[index],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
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

  Future<void> _rename(RemoteEntry entry) async {    final controller = TextEditingController(text: entry.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(L10n.t('file.renameTitle')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: L10n.t('file.newName')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(L10n.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(L10n.t('common.save'))),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == entry.name) return;
    try {
      await _files.rename(entry.path, name);
      await _load();
      if (!mounted) return;
      snack(context, L10n.t('file.renamed'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _chmod(RemoteEntry entry) async {
    final controller = TextEditingController(
      text: entry.isDir ? '755' : '644',
    );
    final mode = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(L10n.t('file.chmodTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.path,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ctx.theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(labelText: L10n.t('file.mode')),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final preset in ['644', '755', '600', '700'])
                  ActionChip(
                    label: Text(preset),
                    onPressed: () => controller.text = preset,
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(L10n.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(L10n.t('common.save'))),
        ],
      ),
    );
    if (mode == null || mode.isEmpty) return;
    try {
      await _files.chmod(entry.path, mode);
      await _load();
      if (!mounted) return;
      snack(context, L10n.t('file.chmodDone', {'mode': mode}));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  static bool _isImage(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp');
  }

  static bool _isText(String name) {
    final lower = name.toLowerCase();
    const extensions = [
      '.txt', '.md', '.log', '.json', '.yaml', '.yml', '.conf', '.ini',
      '.env', '.sh', '.py', '.js', '.ts', '.dart', '.php', '.html', '.css',
      '.sql', '.xml', '.toml', '.service', '.rs', '.go', '.java', '.kt',
    ];
    return extensions.any(lower.endsWith);
  }

  Future<void> _view(RemoteEntry entry) async {
    if (entry.isDir) {
      _go(entry.path);
      return;
    }
    final size = entry.size ?? 0;
    try {
      if (_isImage(entry.name) && size < 6 * 1024 * 1024) {
        final bytes = await _files.readBytes(entry.path);
        if (!mounted) return;
        _showSheet(
          entry,
          child: InteractiveViewer(
            maxScale: 4,
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
          height: 420,
        );
        return;
      }
      if (_isText(entry.name)) {
        await _openEditor(entry);
        return;
      }
      if (size < 200 * 1024) {
        final text = await _files.readText(entry.path);
        if (!mounted) return;
        _showSheet(
          entry,
          child: SelectableText(
            text.isEmpty ? '(kosong)' : text,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
          ),
          height: 420,
        );
        return;
      }
      if (!mounted) return;
      snack(context, L10n.t('file.previewUnsupported'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  void _showSheet(RemoteEntry entry, {required Widget child, double height = 400}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ctx.theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: L10n.t('common.download'),
                  onPressed: () => _download(entry),
                  icon: const Icon(Icons.download_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: height,
              width: double.infinity,
              child: SingleChildScrollView(child: child),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entryCard(RemoteEntry entry, {required bool grid}) {
    final icon = Icon(
      entry.isDir
          ? Icons.folder_rounded
          : _isImage(entry.name)
              ? Icons.image_rounded
              : Icons.insert_drive_file_rounded,
      color: colorFor(entry.isDir
          ? 'globe'
          : _isImage(entry.name)
              ? 'sparkles'
              : 'code'),
      size: grid ? 28 : 24,
    );
    final menu = PopupMenuButton<String>(
      tooltip: 'Aksi',
      padding: EdgeInsets.zero,
      iconSize: 20,
      child: grid
          ? const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.more_vert_rounded, size: 18),
            )
          : null,
      onSelected: (value) {
        switch (value) {
          case 'view':
            _view(entry);
          case 'edit':
            _openEditor(entry);
          case 'download':
            _download(entry);
          case 'rename':
            _rename(entry);
          case 'chmod':
            _chmod(entry);
          case 'chown':
            _chown(entry);
          case 'copy':
            _copySingle(entry);
          case 'move':
            _moveSingle(entry);
          case 'properties':
            _showProperties(entry);
          case 'extract':
            _extractArchive(entry);
          case 'archiveList':
            _showArchiveContents(entry);
          case 'compress':
            _compressSingle(entry);
          case 'delete':
            _delete(entry);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
            value: 'view',
            child: Text(entry.isDir
                ? L10n.t('common.open')
                : L10n.t('common.view'))),
        if (!entry.isDir && _isText(entry.name))
          PopupMenuItem(
              value: 'edit', child: Text(L10n.t('file.edit'))),
        if (!entry.isDir && RemoteFileService.isArchive(entry.name)) ...[
          const PopupMenuItem(
              value: 'extract', child: Text('Ekstrak di sini')),
          const PopupMenuItem(
              value: 'archiveList', child: Text('Lihat isi arsip')),
        ],
        if (!entry.isDir)
          PopupMenuItem(
              value: 'download', child: Text(L10n.t('common.download'))),
        PopupMenuItem(
            value: 'compress', child: const Text('Buat arsip')),
        PopupMenuItem(
            value: 'rename', child: Text(L10n.t('common.rename'))),
        PopupMenuItem(
            value: 'copy', child: Text(L10n.t('file.copyTo'))),
        PopupMenuItem(
            value: 'move', child: Text(L10n.t('file.moveTo'))),
        PopupMenuItem(
            value: 'chmod', child: Text(L10n.t('common.chmod'))),
        PopupMenuItem(
            value: 'chown', child: Text(L10n.t('file.chownTitle'))),
        PopupMenuItem(
            value: 'properties', child: Text(L10n.t('file.properties'))),
        PopupMenuItem(
            value: 'delete',
            child: Text(RemoteFileService.isTrashPath(entry.path)
                ? L10n.t('file.deletePermanent')
                : L10n.t('common.delete'),
                style: const TextStyle(color: Palette.rose))),
      ],
    );

    if (grid) {
      return SoftCard(
        padding: const EdgeInsets.all(10),
        color: _selected.contains(entry.path)
            ? Palette.tangerine.withValues(alpha: context.isDark ? 0.22 : 0.12)
            : null,
        borderColor:
            _selected.contains(entry.path) ? Palette.tangerine : null,
        onTap: () => _tapEntry(entry),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                icon,
                menu,
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (entry.size != null && !entry.isDir)
              Text(
                _size(entry.size!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.theme.textTheme.bodySmall,
              ),
          ],
        ),
      );
    }

    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: _selected.contains(entry.path)
          ? Palette.tangerine.withValues(alpha: context.isDark ? 0.22 : 0.12)
          : null,
      borderColor: _selected.contains(entry.path) ? Palette.tangerine : null,
      onTap: () => _tapEntry(entry),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodyLarge),
                Text(
                  entry.isDir
                      ? entry.path
                      : '${_size(entry.size ?? 0)}  •  ${entry.path}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          menu,
        ],
      ),
    );
  }

  static String _size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('file.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.search'),
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _searching = !_searching);
              if (!_searching) {
                _searchController.clear();
                _remoteSearch = false;
              }
            },
            icon: Icon(
              _searching ? Icons.search_off_rounded : Icons.search_rounded,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: L10n.t('common.add'),
            icon: const Icon(Icons.add_circle_outline_rounded),
            onSelected: (value) {
              switch (value) {
                case 'upload':
                  _upload();
                case 'folder':
                  _newFolder();
                case 'file':
                  _newFile();
                case 'archive':
                  _compressSelected();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'upload',
                child: Text(L10n.t('file.multiUpload')),
              ),
              PopupMenuItem(
                value: 'folder',
                child: Text(L10n.t('file.newFolder')),
              ),
              PopupMenuItem(
                value: 'file',
                child: Text(L10n.t('file.newFile')),
              ),
              const PopupMenuItem(
                value: 'archive',
                child: Text('Kompres pilihan'),
              ),
            ],
          ),
          IconButton(
            tooltip: _selecting
                ? L10n.t('file.exitSelection')
                : L10n.t('file.select'),
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _selecting = !_selecting;
              _selected.clear();
            }),
            icon: Icon(_selecting
                ? Icons.checklist_rounded
                : Icons.check_box_outlined),
          ),
          ListenableBuilder(
            listenable: TransferQueue.instance,
            builder: (context, _) {
              final active = TransferQueue.instance.activeCount;
              return PopupMenuButton<String>(
                tooltip: 'Lainnya',
                icon: Badge(
                  isLabelVisible: active > 0,
                  label: Text('$active'),
                  child: const Icon(Icons.more_vert_rounded),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'view':
                      setState(() => _isGrid = !_isGrid);
                    case 'transfers':
                      _openTransfers();
                    case 'refresh':
                      _load();
                    case 'emptyTrash':
                      _emptyTrash();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'view',
                    child: Text(
                      _isGrid ? L10n.t('file.list') : L10n.t('file.grid'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'transfers',
                    child: Text(
                      active > 0
                          ? 'Antrean transfer ($active)'
                          : 'Antrean transfer',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'refresh',
                    child: Text(L10n.t('common.refresh')),
                  ),
                  if (_inTrash)
                    PopupMenuItem(
                      value: 'emptyTrash',
                      child: Text(
                        L10n.t('file.emptyTrash'),
                        style: const TextStyle(color: Palette.rose),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Kembali ke folder sebelumnya',
                  onPressed: _goUp,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: TextField(
                    controller: _pathController,
                    onSubmitted: (_) => _load(),
                    decoration: const InputDecoration(
                      hintText: '/root',
                      isDense: true,
                      prefixIcon: Icon(Icons.folder_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_inTrash)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SoftCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                radius: 14,
                color: Palette.rose.withValues(alpha: 0.10),
                child: Row(
                  children: [
                    const Icon(Icons.delete_forever_rounded,
                        size: 17, color: Palette.rose),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        L10n.t('file.trashHint'),
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() => _remoteSearch = false),
                onSubmitted: (_) => _searchRemote(),
                decoration: InputDecoration(
                  hintText: L10n.t('file.searchHint'),
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    tooltip: L10n.t('file.searchRemote'),
                    onPressed: _searchRemote,
                    icon: const Icon(Icons.travel_explore_rounded),
                  ),
                ),
              ),
            ),
          if (_remoteSearch)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  const Icon(Icons.travel_explore_rounded,
                      size: 15, color: Palette.tangerineDeep),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${entries.length} — ${_searchController.text}',
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, style: const TextStyle(color: Palette.rose)),
            ),
          if (_selecting)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SoftCard(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                radius: 16,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.checklist_rounded,
                            size: 18, color: Palette.tangerineDeep),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_selected.length} ${L10n.t('file.selected')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _selectAll,
                          child: Text(L10n.t('file.selectAll')),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _selecting = false;
                            _selected.clear();
                          }),
                          child: Text(L10n.t('common.cancel')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: _BatchAction(
                            icon: Icons.copy_rounded,
                            label: L10n.t('file.copyTo'),
                            color: Palette.sky,
                            onTap: _selected.isEmpty
                                ? null
                                : () => _batchTransfer(move: false),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BatchAction(
                            icon: Icons.drive_file_move_rounded,
                            label: L10n.t('file.moveTo'),
                            color: Palette.tangerineDeep,
                            onTap: _selected.isEmpty
                                ? null
                                : () => _batchTransfer(move: true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BatchAction(
                            icon: Icons.download_rounded,
                            label: L10n.t('file.downloadSelected'),
                            color: Palette.pine,
                            onTap:
                                _selected.isEmpty ? null : _downloadSelected,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BatchAction(
                            icon: Icons.delete_outline_rounded,
                            label: L10n.t('common.delete'),
                            color: Palette.rose,
                            onTap: _selected.isEmpty ? null : _deleteSelected,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                    ? Center(child: Text(L10n.t('common.empty')))
                    : _isGrid && !_remoteSearch
                        ? GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              mainAxisExtent: 122,
                            ),
                            itemCount: entries.length,
                            itemBuilder: (context, index) =>
                                _entryCard(entries[index], grid: true),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: entries.length,
                            itemBuilder: (context, index) =>
                                _entryCard(entries[index], grid: false),
                          ),
          ),
        ],
      ),
    );
  }
}

class _BatchAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _BatchAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: color.withValues(alpha: enabled ? 0.12 : 0.05),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 18,
                  color: enabled
                      ? color
                      : context.textSoft.withValues(alpha: 0.5)),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: enabled
                      ? color
                      : context.textSoft.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectoryPicker extends StatefulWidget {
  final RemoteFileService files;
  final String title;
  final String initialPath;

  const _DirectoryPicker({
    required this.files,
    required this.title,
    required this.initialPath,
  });

  @override
  State<_DirectoryPicker> createState() => _DirectoryPickerState();
}

class _DirectoryPickerState extends State<_DirectoryPicker> {
  late String _current = widget.initialPath;
  List<RemoteEntry> _entries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open(_current);
  }

  Future<void> _open(String path) async {
    setState(() {
      _loading = true;
      _error = null;
      _current = path;
    });
    try {
      final entries = await widget.files.list(path);
      if (!mounted) return;
      setState(() {
        _entries = entries.where((e) => e.isDir).toList()
          ..sort((a, b) =>
              a.name.toLowerCase().compareTo(b.name.toLowerCase()));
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

  void _up() {
    final parts = _current.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return;
    parts.removeLast();
    _open('/${parts.join('/')}');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: double.maxFinite,
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: _current == '/' ? null : _up,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
                Expanded(
                  child: Text(
                    _current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
            const Divider(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 11.5),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : ListView(
                      children: [
                        for (final dir in _entries)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.folder_rounded,
                                color: Palette.tangerineDeep),
                            title: Text(dir.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            onTap: () => _open(dir.path),
                          ),
                        if (_entries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              L10n.t('common.empty'),
                              style: context.theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.t('common.cancel')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, _current),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(L10n.t('file.destination')),
        ),
      ],
    );
  }
}
