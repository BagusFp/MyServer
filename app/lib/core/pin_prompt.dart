import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../services/pin_service.dart';

/// Meminta PIN hanya jika pengguna sudah mengaktifkannya. Dipakai sebelum
/// aksi berisiko seperti restart layanan atau menghapus cache.
Future<bool> confirmWithPin(
  BuildContext context, {
  String title = 'Konfirmasi PIN',
  String body = 'Masukkan PIN untuk melanjutkan aksi berisiko ini.',
}) async {
  final hasPin = await PinService.instance.hasPin();
  if (!hasPin) return true;
  if (!context.mounted) return false;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PinPromptDialog(title: title, body: body),
  );
  return result == true;
}

class _PinPromptDialog extends StatefulWidget {
  final String title;
  final String body;

  const _PinPromptDialog({required this.title, required this.body});

  @override
  State<_PinPromptDialog> createState() => _PinPromptDialogState();
}

class _PinPromptDialogState extends State<_PinPromptDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _controller.text.trim();
    if (pin.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final lockout = await PinService.instance.pinLockoutRemaining();
    if (lockout != null) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            'Terlalu banyak percobaan. Coba lagi dalam '
            '${lockout.inSeconds} detik.';
      });
      return;
    }
    final ok = await PinService.instance.verify(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    final attempts = await PinService.instance.failedAttempts();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error =
          'PIN salah. Percobaan $attempts dari '
          '${PinService.maxAttempts}.';
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.body),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(12),
            ],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'PIN',
              errorText: _error,
              prefixIcon: const Icon(Icons.lock_rounded),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: Palette.rose),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Lanjutkan'),
        ),
      ],
    );
  }
}
