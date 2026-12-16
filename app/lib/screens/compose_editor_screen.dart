import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/audit_service.dart';
import '../services/ops_service.dart';
import '../core/confirm.dart';

class ComposeEditorScreen extends StatefulWidget {
  final DockerService service;
  final DockerComposeProject project;

  const ComposeEditorScreen({
    super.key,
    required this.service,
    required this.project,
  });

  @override
  State<ComposeEditorScreen> createState() => _ComposeEditorScreenState();
}

class _ComposeEditorScreenState extends State<ComposeEditorScreen> {
  final _controller = TextEditingController();
  String _path = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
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
      final file = await widget.service.readCompose(widget.project);
      if (!mounted) return;
      _controller.text = file.content;
      setState(() {
        _path = file.path;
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

  Future<void> _save({bool validate = true}) async {
    if (_path.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.writeCompose(_path, _controller.text);
      String message = 'Compose disimpan.';
      if (validate) {
        final result = await widget.service.validateCompose(_path);
        message = result.trim().isEmpty
            ? 'Compose valid dan tersimpan.'
            : 'Tersimpan, validasi: ${result.trim()}';
      }
      AuditService.record(
        'Edit compose',
        '$_path (${widget.project.name})',
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, message);
      setState(() => _saving = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.project.name),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Simpan',
            onPressed: _loading || _saving ? null : () => _save(),
            icon: const Icon(Icons.save_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SoftCard(
                      padding: const EdgeInsets.all(12),
                      color: Palette.rose.withValues(alpha: 0.10),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Palette.rose),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.description_rounded,
                          size: 15, color: Palette.pine),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: TextField(
                      controller: _controller,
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
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                _saving ? null : () => _save(validate: false),
                            icon: const Icon(Icons.save_outlined),
                            label: const Text('Simpan'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _saving ? null : () => _save(),
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.check_circle_rounded),
                            label: const Text('Simpan & validasi'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
