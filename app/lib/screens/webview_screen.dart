import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../services/ssh_service.dart';
import '../state/app_state.dart';

class WebViewScreen extends StatefulWidget {
  final WebAppDef app;

  const WebViewScreen({super.key, required this.app});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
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
      final backgroundColor = context.background;
      var url = widget.app.url;
      if (widget.app.isTunneled) {
        _tunnel = await context.read<AppState>().ssh.openTunnel(
              widget.app.remoteHost,
              widget.app.remotePort!,
            );
        url = _tunnel!.url;
      }
      if (url.isEmpty) throw StateError('URL web app belum diisi.');
      final uri = Uri.parse(url);
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(backgroundColor)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted && _error != null) setState(() => _error = null);
            },
            onProgress: (value) {
              if (mounted) setState(() => _progress = value);
            },
            onPageFinished: (_) {
              if (mounted) setState(() => _progress = 100);
            },
            onWebResourceError: (error) {
              if (!mounted) return;
              if (error.isForMainFrame == false) return;
              setState(() => _error = 'Gagal memuat: ${error.description}');
            },
          ),
        )
        ..loadRequest(uri);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.app.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: () => _controller?.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: _progress > 0 && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: Stack(
        children: [
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 48, color: Palette.rose),
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: context.theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _progress = 0;
                        });
                        _prepare();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          else if (_controller != null)
            WebViewWidget(controller: _controller!)
          else
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
