import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/audit_service.dart';
import '../services/ops_service.dart';
import '../core/confirm.dart';

class ContainerFilesScreen extends StatefulWidget {
  final DockerService service;
  final String container;

  const ContainerFilesScreen({
    super.key,
    required this.service,
    required this.container,
  });

  @override
  State<ContainerFilesScreen> createState() => _ContainerFilesScreenState();
}

class _ContainerFilesScreenState extends State<ContainerFilesScreen> {
  String _path = '/';
  List<ContainerFile> _files = const [];
  bool _loading = true;
  String? _error;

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
      final files = await widget.service.containerFiles(
        widget.container,
        _path,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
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
    if (_path == '/') return;
    final parts = _path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return;
    parts.removeLast();
    setState(() => _path = parts.isEmpty ? '/' : '/${parts.join('/')}');
    _load();
  }

  void _open(ContainerFile file) {
    if (file.isDir) {
      setState(() => _path = file.path);
      _load();
      return;
    }
    _edit(file);
  }

  Future<void> _edit(ContainerFile file) async {
    final controller = TextEditingController();
    var loading = true;
    var started = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          if (!started) {
            started = true;
            widget.service
                .readContainerFile(widget.container, file.path)
                .then((value) {
              if (!ctx.mounted) return;
              controller.text = value;
              setDialogState(() => loading = false);
            }).catchError((Object e) {
              if (!ctx.mounted) return;
              setDialogState(() {
                error = '$e';
                loading = false;
              });
            });
          }
          return AlertDialog(
            backgroundColor: ctx.surface,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              file.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
            ),
            content: SizedBox(
              width: double.maxFinite,
              height: 380,
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                      ? Text(error!,
                          style: const TextStyle(color: Palette.rose))
                      : TextField(
                          controller: controller,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                        ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
              if (!loading && error == null)
                FilledButton(
                  onPressed: () async {
                    final navigator = Navigator.of(ctx);
                                        try {
                      await widget.service.writeContainerFile(
                        widget.container,
                        file.path,
                        controller.text,
                      );
                      AuditService.record(
                        'Edit file container',
                        '${widget.container}:${file.path}',
                        risk: 'warn',
                      );
                      if (!ctx.mounted) return;
                      navigator.pop();
                      snack(context, 'File disimpan.');
                    } catch (e) {
                      snack(context, 'Gagal: $e');
                    }
                  },
                  child: const Text('Simpan'),
                ),
            ],
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _newFolder() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        title: const Text('Folder baru di container'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nama folder'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final target = _path == '/' ? '/$name' : '$_path/$name';
    try {
      await widget.service.createContainerDir(widget.container, target);
      await _load();
    } catch (e) {
      _toast('Gagal: $e');
    }
  }

  Future<void> _delete(ContainerFile file) async {
    final ok = await confirmRisk(context, title: 'Hapus dari container?', body: file.path, confirmLabel: L10n.t('common.delete'), cancelLabel: 'Batal');
    if (ok != true) return;
    try {
      await widget.service.deleteContainerPath(widget.container, file.path);
      AuditService.record(
        'Hapus file container',
        '${widget.container}:${file.path}',
        risk: 'danger',
      );
      await _load();
    } catch (e) {
      _toast('Gagal: $e');
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    snack(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.container),
        actions: [
          IconButton(
            tooltip: 'Folder baru',
            onPressed: _newFolder,
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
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
                  onPressed: _path == '/' ? null : _up,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
                Expanded(
                  child: Text(
                    _path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 11)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _files.isEmpty
                    ? const EmptyState(
                        icon: Icons.folder_open_rounded,
                        title: 'Folder kosong',
                        body: 'Tidak ada file yang bisa diakses di path ini.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        itemCount: _files.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final file = _files[index];
                          return SoftCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 2),
                            radius: 14,
                            onTap: () => _open(file),
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                file.isDir
                                    ? Icons.folder_rounded
                                    : Icons.insert_drive_file_rounded,
                                color: file.isDir
                                    ? Palette.tangerineDeep
                                    : Palette.sky,
                              ),
                              title: Text(
                                file.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.theme.textTheme.bodyMedium,
                              ),
                              subtitle: file.isDir || file.size == null
                                  ? null
                                  : Text(_size(file.size!)),
                              trailing: IconButton(
                                tooltip: 'Hapus',
                                onPressed: () => _delete(file),
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 19),
                              ),
                            ),
                          );
                        },
                      ),
          ),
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
}
