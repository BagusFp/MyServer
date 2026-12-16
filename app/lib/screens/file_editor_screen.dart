import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/remote_file_service.dart';
import '../core/confirm.dart';

/// Editor teks remote dengan deteksi konflik: kalau file di server berubah
/// setelah dibuka, simpan akan meminta konfirmasi timpa atau muat ulang.
class FileEditorScreen extends StatefulWidget {
  const FileEditorScreen({
    super.key,
    required this.files,
    required this.path,
    required this.name,
    this.readOnly = false,
  });

  final RemoteFileService files;
  final String path;
  final String name;
  final bool readOnly;

  @override
  State<FileEditorScreen> createState() => _FileEditorScreenState();
}

class _FileEditorScreenState extends State<FileEditorScreen> {
  final _controller = TextEditingController();
  RemoteTextFile? _baseline;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  double _fontSize = 12.5;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final dirty = _baseline != null && _controller.text != _baseline!.text;
      if (dirty != _dirty) setState(() => _dirty = dirty);
    });
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = await widget.files.readTextFile(widget.path);
      if (!mounted) return;
      setState(() {
        _baseline = file;
        _controller.text = file.text;
        _dirty = false;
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

  Future<void> _save({bool force = false}) async {
    final baseline = _baseline;
    if (baseline == null) return;
    setState(() => _saving = true);
    try {
      await widget.files.writeText(
        widget.path,
        _controller.text,
        expectedModified: baseline.modifiedEpoch,
        expectedSize: baseline.size,
        force: force,
      );
      final refreshed = await widget.files.readTextFile(widget.path);
      if (!mounted) return;
      setState(() {
        _baseline = refreshed;
        _dirty = false;
        _saving = false;
      });
      _toast(L10n.t('file.saved'));
    } on RemoteConflictException {
      if (!mounted) return;
      setState(() => _saving = false);
      final action = await _conflictDialog();
      if (!mounted || action == null) return;
      if (action == 'reload') {
        await _load();
      } else if (action == 'overwrite') {
        await _save(force: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<String?> _conflictDialog() {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('file.conflictTitle')),
        content: Text(L10n.t('file.conflictBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.t('common.cancel')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'reload'),
            child: Text(L10n.t('file.reload')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Palette.rose),
            onPressed: () => Navigator.pop(ctx, 'overwrite'),
            child: Text(L10n.t('file.overwrite')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLeave() async {
    if (!_dirty || widget.readOnly) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final leave = await confirmRisk(context, title: L10n.t('file.unsaved'), body: L10n.t('file.unsavedBody'), confirmLabel: L10n.t('common.discard'));
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _pickFont() async {
    final size = await showModalBottomSheet<double>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: StatefulBuilder(
            builder: (ctx, setSheet) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L10n.t('term.font'),
                    style: ctx.theme.textTheme.titleLarge),
                Slider(
                  value: _fontSize,
                  min: 9,
                  max: 20,
                  divisions: 11,
                  label: _fontSize.toStringAsFixed(0),
                  onChanged: (v) {
                    setSheet(() => _fontSize = v);
                    setState(() {});
                  },
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, _fontSize),
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (size != null) setState(() => _fontSize = size);
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                _dirty
                    ? L10n.t('file.unsaved')
                    : widget.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.theme.textTheme.bodySmall?.copyWith(
                  color: _dirty ? Palette.tangerineDeep : null,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: L10n.t('term.font'),
              onPressed: _pickFont,
              icon: const Icon(Icons.text_fields_rounded),
            ),
            IconButton(
              tooltip: L10n.t('file.reload'),
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (!widget.readOnly)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilledButton.icon(
                  onPressed: _saving || _loading || !_dirty
                      ? null
                      : () => _save(),
                  icon: _saving
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(L10n.t('file.save')),
                ),
              ),
          ],
        ),
        body: _loading
            ? const LoadingState(label: 'Membuka file…')
            : _error != null
                ? EmptyState(
                    icon: Icons.error_outline_rounded,
                    color: Palette.rose,
                    title: 'Gagal membuka file',
                    body: _error,
                    action: FilledButton(
                      onPressed: _load,
                      child: Text(L10n.t('common.retry')),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? const Color(0xFF1B1816)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.border),
                      ),
                      child: TextField(
                        controller: _controller,
                        readOnly: widget.readOnly,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: _fontSize,
                          height: 1.45,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.all(14),
                          hintText: '(kosong)',
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }
}
