import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../data/ops_models.dart';
import '../services/ssh_service.dart';

/// Penampil log ringkas dengan snapshot + live follow, dipakai untuk log
/// container dan layar lain yang butuh tail cepat.
class LiveLogView extends StatefulWidget {
  final Future<String> Function() load;
  final Future<RemoteCommand> Function()? follow;
  final String? emptyText;
  final double minHeight;

  const LiveLogView({
    super.key,
    required this.load,
    this.follow,
    this.emptyText,
    this.minHeight = 260,
  });

  @override
  State<LiveLogView> createState() => _LiveLogViewState();
}

class _LiveLogViewState extends State<LiveLogView> {
  final _controller = ScrollController();
  final List<LogLine> _lines = [];
  RemoteCommand? _stream;
  StreamSubscription<String>? _sub;
  StringBuffer _pending = StringBuffer();
  bool _loading = true;
  bool _live = false;
  bool _paused = false;
  bool _followScroll = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _snapshot();
    _startLive();
  }

  @override
  void dispose() {
    _stopLive();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _snapshot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await widget.load();
      if (!mounted) return;
      final lines = raw
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .map(LogLine.parse)
          .toList();
      setState(() {
        _lines
          ..clear()
          ..addAll(lines.take(1500));
        _loading = false;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _startLive() async {
    final factory = widget.follow;
    if (factory == null) return;
    await _stopLive();
    try {
      final stream = await factory();
      if (!mounted) {
        await stream.close();
        return;
      }
      _stream = stream;
      _sub = stream.stream.listen(
        _consume,
        onError: (Object e) {
          if (mounted) setState(() => _error = '$e');
        },
        onDone: () {
          if (mounted) setState(() => _live = false);
        },
      );
      setState(() => _live = true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _stopLive() async {
    await _sub?.cancel();
    _sub = null;
    final stream = _stream;
    _stream = null;
    await stream?.close();
    if (mounted && _live) setState(() => _live = false);
  }

  void _consume(String chunk) {
    if (_paused) return;
    _pending.write(chunk);
    final text = _pending.toString();
    final parts = text.split('\n');
    _pending = StringBuffer(parts.removeLast());
    if (parts.isEmpty) return;
    final fresh = parts
        .where((line) => line.trim().isNotEmpty)
        .map(LogLine.parse)
        .toList();
    if (fresh.isEmpty || !mounted) return;
    setState(() {
      _lines.addAll(fresh);
      if (_lines.length > 2000) {
        _lines.removeRange(0, _lines.length - 2000);
      }
    });
    if (_followScroll) _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      _controller.animateTo(
        _controller.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _LiveDot(active: _live && !_paused),
            const SizedBox(width: 7),
            Text(
              _paused
                  ? L10n.t('logs.pause')
                  : _live
                      ? L10n.t('logs.live')
                      : L10n.t('logs.snapshot'),
              style: context.theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: _live && !_paused ? Palette.pine : context.textSoft,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: _paused ? L10n.t('logs.resume') : L10n.t('logs.pause'),
              onPressed: () => setState(() => _paused = !_paused),
              icon: Icon(
                _paused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_circle_outline_rounded,
                size: 21,
              ),
            ),
            IconButton(
              tooltip: L10n.t('common.copy'),
              onPressed: _lines.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(
                        ClipboardData(
                          text: _lines.map((e) => e.raw).join('\n'),
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(L10n.t('logs.copied'))),
                      );
                    },
              icon: const Icon(Icons.copy_rounded, size: 19),
            ),
            IconButton(
              tooltip: L10n.t('common.refresh'),
              onPressed: _snapshot,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              _error!,
              style: const TextStyle(color: Palette.rose, fontSize: 11.5),
            ),
          ),
        Expanded(
          child: Container(
            constraints: BoxConstraints(minHeight: widget.minHeight),
            decoration: BoxDecoration(
              color: context.isDark
                  ? const Color(0xFF151312)
                  : const Color(0xFF211E1B),
              borderRadius: BorderRadius.circular(16),
            ),
            child: _loading && _lines.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Palette.tangerine,
                    ),
                  )
                : _lines.isEmpty
                    ? Center(
                        child: Text(
                          _error ??
                              widget.emptyText ??
                              L10n.t('logs.empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF9C9188),
                            fontSize: 12,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _controller,
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
                        itemCount: _lines.length,
                        itemBuilder: (context, index) {
                          final line = _lines[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 3,
                                  height: 14,
                                  margin: const EdgeInsets.only(top: 2, right: 7),
                                  decoration: BoxDecoration(
                                    color: _levelColor(line.level),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        if (line.timestamp != null)
                                          TextSpan(
                                            text: '${line.timestamp}  ',
                                            style: const TextStyle(
                                              color: Color(0xFF6E655E),
                                              fontSize: 9.5,
                                            ),
                                          ),
                                        TextSpan(
                                          text: line.message,
                                          style: TextStyle(
                                            color: _levelColor(line.level)
                                                .withValues(alpha: 0.92),
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }

  static Color _levelColor(LogLevel level) => switch (level) {
        LogLevel.error => const Color(0xFFFF8F8F),
        LogLevel.warning => const Color(0xFFFFCF70),
        LogLevel.debug => const Color(0xFF9D8DF0),
        LogLevel.info => const Color(0xFFC9E8D4),
      };
}

class _LiveDot extends StatelessWidget {
  final bool active;

  const _LiveDot({required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: active ? Palette.mint : context.textSoft,
        shape: BoxShape.circle,
      ),
    );
  }
}

Future<void> showTailLogSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Future<String> Function() load,
  Future<RemoteCommand> Function()? follow,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (_, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: ctx.theme.textTheme.titleLarge),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle, style: ctx.theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: LiveLogView(
                load: load,
                follow: follow,
                emptyText: L10n.t('logs.empty'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
