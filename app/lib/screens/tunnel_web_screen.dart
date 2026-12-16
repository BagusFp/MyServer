import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/ssh_service.dart';
import '../state/app_state.dart';

/// Membuka Web UI aplikasi yang hanya listen di localhost VPS melalui
/// tunnel SSH. Dipakai phpMyAdmin, Cockpit, dan panel web lain.
class TunnelWebScreen extends StatefulWidget {
  const TunnelWebScreen({
    super.key,
    required this.title,
    required this.remotePort,
    this.remoteHost = '127.0.0.1',
    this.path = '/',
    this.https = false,
    this.note,
  });

  final String title;
  final int remotePort;
  final String remoteHost;
  final String path;
  final bool https;
  final String? note;

  @override
  State<TunnelWebScreen> createState() => _TunnelWebScreenState();
}

class _TunnelWebScreenState extends State<TunnelWebScreen> {
  WebViewController? _controller;
  TunnelHandle? _tunnel;
  String? _error;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prepare();
    });
  }

  Future<void> _prepare() async {
    _tunnel?.close();
    _tunnel = null;
    try {
      final background = context.background;
      final tunnel = await context.read<AppState>().ssh.openTunnel(
            widget.remoteHost,
            widget.remotePort,
          );
      _tunnel = tunnel;
      final scheme = widget.https ? 'https' : 'http';
      final path = widget.path.startsWith('/') ? widget.path : '/${widget.path}';
      final url = '$scheme://127.0.0.1:${tunnel.port}$path';
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(background)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted && _error != null) setState(() => _error = null);
            },
            onProgress: (value) {
              if (mounted) setState(() => _progress = value);
            },
            onWebResourceError: (error) {
              if (!mounted) return;
              if (error.isForMainFrame == false) return;
              setState(() => _error = error.description);
            },
          ),
        )
        ..loadRequest(Uri.parse(url));
      if (!mounted) return;
      setState(() => _controller = controller);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _tunnel?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: controller == null ? null : () => controller.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress > 0 && _progress < 100)
            LinearProgressIndicator(value: _progress / 100, minHeight: 3),
          if (widget.note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: SoftCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: Palette.sky,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.note!,
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 48,
                            color: Palette.rose,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: context.theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 14),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              setState(() => _error = null);
                              _prepare();
                            },
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(L10n.t('common.retry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : controller == null
                    ? const Center(child: CircularProgressIndicator())
                    : WebViewWidget(controller: controller),
          ),
        ],
      ),
    );
  }
}
