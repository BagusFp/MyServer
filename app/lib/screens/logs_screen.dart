import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/ops_service.dart';
import '../services/platform_service.dart';
import '../services/ssh_service.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

class LogsScreen extends StatefulWidget {
  /// Unit systemd yang langsung dipilih, mis. dari tombol "Lihat log" pada
  /// alert layanan.
  final String? initialUnit;

  const LogsScreen({super.key, this.initialUnit});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  late final LogService _service;
  late List<LogSource> _sources;
  late LogSource _source;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final List<LogLine> _lines = [];
  final Set<LogLevel> _levels = LogLevel.values.toSet();
  RemoteCommand? _stream;
  StreamSubscription<String>? _sub;
  StringBuffer _pending = StringBuffer();
  bool _loading = true;
  bool _live = false;
  bool _paused = false;
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _service = LogService(state.ssh);
    _sources = LogSource.fromServices(state.services);
    final wanted = widget.initialUnit;
    _source = wanted == null
        ? _sources.first
        : _sources.firstWhere(
            (source) =>
                source.target == wanted ||
                source.id == 'unit:$wanted' ||
                source.id == 'cmd:$wanted',
            orElse: () => _sources.first,
          );
    _loadSnapshot();
  }

  @override
  void dispose() {
    _stopLive();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadSnapshot() async {
    final wasLive = _live;
    await _stopLive();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final lines = await _service.snapshot(_source);
      if (!mounted) return;
      setState(() {
        _lines
          ..clear()
          ..addAll(lines);
        _loading = false;
      });
      _scrollToEnd(force: true);
      if (wasLive) await _startLive();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _startLive() async {
    if (!_source.supportsFollow) {
      _toast('Sumber ini hanya mendukung snapshot.');
      return;
    }
    await _stopLive();
    try {
      final stream = await _service.follow(_source);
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
      _toast(L10n.t('logs.followStarted'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  Future<void> _stopLive() async {
    _sub?.cancel();
    _sub = null;
    final stream = _stream;
    _stream = null;
    await stream?.close();
    if (mounted && _live) setState(() => _live = false);
  }

  void _consume(String chunk) {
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
    if (!_paused) _scrollToEnd();
  }

  void _scrollToEnd({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (!force && _paused) || !_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  List<LogLine> get _visibleLines {
    final query = _searchController.text.trim().toLowerCase();
    return _lines.where((line) {
      if (!_levels.contains(line.level)) return false;
      if (query.isEmpty) return true;
      return line.message.toLowerCase().contains(query) ||
          (line.timestamp ?? '').toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _pickSource() async {
    final picked = await showModalBottomSheet<LogSource>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(L10n.t('logs.source'),
                  style: ctx.theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final source in _sources)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                        leading: Icon(
                          source.isSystem
                              ? Icons.dns_rounded
                              : Icons.article_rounded,
                          color: source.id == _source.id
                              ? Palette.tangerineDeep
                              : ctx.textSoft,
                        ),
                        title: Text(source.label),
                        subtitle: Text(source.subtitle,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: source.id == _source.id
                            ? const Icon(Icons.check_circle_rounded,
                                color: Palette.pine)
                            : null,
                        onTap: () => Navigator.pop(ctx, source),
                      ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: const Icon(Icons.add_rounded,
                          color: Palette.tangerineDeep),
                      title: Text(L10n.t('logs.custom')),
                      subtitle: Text(L10n.t('logs.customHint')),
                      onTap: () {
                        Navigator.pop(ctx);
                        _addCustomSource();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked.id == _source.id) return;
    setState(() => _source = picked);
    await _loadSnapshot();
  }

  Future<void> _addCustomSource() async {
    final controller = TextEditingController(text: '/var/log/syslog');
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('logs.custom')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: L10n.t('logs.customHint'),
            prefixIcon: const Icon(Icons.description_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(L10n.t('common.open')),
          ),
        ],
      ),
    );
    if (path == null || path.isEmpty || !mounted) return;
    final source = LogSource.file(path);
    setState(() {
      if (!_sources.any((e) => e.id == source.id)) _sources.add(source);
      _source = source;
    });
    await _loadSnapshot();
  }

  Future<void> _copy() async {
    final visible = _visibleLines;
    if (visible.isEmpty) return;
    await Clipboard.setData(
      ClipboardData(text: visible.map((e) => e.raw).join('\n')),
    );
    _toast(L10n.t('logs.copied'));
  }

  Future<void> _export() async {
    final visible = _visibleLines;
    if (visible.isEmpty) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final name = 'serversaku-log-$stamp.log';
      final file = File('${dir.path}/$name');
      await file.writeAsString(visible.map((e) => e.raw).join('\n'));
      final saved =
          await PlatformService.copyToDownloads(file.path, name) ?? file.path;
      if (!mounted) return;
      _toast(L10n.t('logs.exported', {'path': saved}));
    } catch (e) {
      if (!mounted) return;
      _toast(L10n.t('common.failed', {'error': '$e'}));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleLines;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('logs.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('logs.source'),
            onPressed: _pickSource,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: L10n.t('logs.export'),
            onPressed: _export,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SoftCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  IconBadge(
                    icon: _source.isSystem
                        ? Icons.dns_rounded
                        : Icons.article_rounded,
                    color: Palette.sky,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _source.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.titleMedium,
                        ),
                        Text(
                          _source.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: (_live ? Palette.pine : context.textSoft)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _live ? L10n.t('logs.live') : L10n.t('logs.snapshot'),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: _live ? Palette.pine : context.textSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterPill(
                  label: L10n.t('logs.all'),
                  active: _levels.length == LogLevel.values.length,
                  icon: Icons.filter_alt_rounded,
                  onTap: () => setState(() {
                    if (_levels.length == LogLevel.values.length) {
                      _levels.clear();
                    } else {
                      _levels.addAll(LogLevel.values);
                    }
                  }),
                ),
                const SizedBox(width: 8),
                FilterPill(
                  label: L10n.t('logs.errorLevel'),
                  color: Palette.rose,
                  active: _levels.contains(LogLevel.error) &&
                      _levels.length < LogLevel.values.length,
                  onTap: () => _toggleLevel(LogLevel.error),
                ),
                const SizedBox(width: 8),
                FilterPill(
                  label: L10n.t('logs.warningLevel'),
                  color: Palette.tangerineDeep,
                  active: _levels.contains(LogLevel.warning) &&
                      _levels.length < LogLevel.values.length,
                  onTap: () => _toggleLevel(LogLevel.warning),
                ),
                const SizedBox(width: 8),
                FilterPill(
                  label: L10n.t('logs.infoLevel'),
                  color: Palette.pine,
                  active: _levels.contains(LogLevel.info) &&
                      _levels.length < LogLevel.values.length,
                  onTap: () => _toggleLevel(LogLevel.info),
                ),
                const SizedBox(width: 8),
                FilterPill(
                  label: 'Debug',
                  color: Palette.lavender,
                  active: _levels.contains(LogLevel.debug) &&
                      _levels.length < LogLevel.values.length,
                  onTap: () => _toggleLevel(LogLevel.debug),
                ),
              ],
            ),
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: L10n.t('logs.search'),
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searching = false);
                    },
                  ),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _error!,
                style: const TextStyle(color: Palette.rose, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF211E1B),
                borderRadius: BorderRadius.circular(18),
              ),
              child: _loading && _lines.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Palette.tangerine,
                      ),
                    )
                  : visible.isEmpty
                      ? Center(
                          child: Text(
                            L10n.t('logs.empty'),
                            style: const TextStyle(
                              color: Color(0xFF9C9188),
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
                          itemCount: visible.length,
                          itemBuilder: (context, index) =>
                              _LogRow(line: visible[index]),
                        ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _live ? _stopLive : _startLive,
                      icon: Icon(
                        _live
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline_rounded,
                        size: 19,
                      ),
                      label: Text(
                        _live ? L10n.t('logs.followStopped') : L10n.t('logs.live'),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            _live ? Palette.rose : Palette.pine,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip:
                        _paused ? L10n.t('logs.resume') : L10n.t('logs.pause'),
                    onPressed: () => setState(() => _paused = !_paused),
                    icon: Icon(
                      _paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: L10n.t('common.search'),
                    onPressed: () => setState(() => _searching = !_searching),
                    icon: const Icon(Icons.search_rounded),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: L10n.t('logs.snapshot'),
                    onPressed: _loadSnapshot,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: L10n.t('common.copy'),
                    onPressed: _copy,
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleLevel(LogLevel level) {
    setState(() {
      if (_levels.contains(level)) {
        _levels.remove(level);
      } else {
        _levels.add(level);
      }
    });
  }
}

class _LogRow extends StatelessWidget {
  final LogLine line;

  const _LogRow({required this.line});

  static Color _color(LogLevel level) => switch (level) {
        LogLevel.error => const Color(0xFFFF8F8F),
        LogLevel.warning => const Color(0xFFFFCF70),
        LogLevel.debug => const Color(0xFF9D8DF0),
        LogLevel.info => const Color(0xFFC9E8D4),
      };

  @override
  Widget build(BuildContext context) {
    final color = _color(line.level);
    final stamp = line.timestamp;
    final short = stamp == null
        ? ''
        : stamp.contains('T')
            ? stamp.split('T').last
            : stamp;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 14,
            margin: const EdgeInsets.only(top: 2, right: 7),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (short.isNotEmpty)
            SizedBox(
              width: 72,
              child: Text(
                short,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6E655E),
                  fontFamily: 'monospace',
                  fontSize: 8.5,
                ),
              ),
            ),
          Expanded(
            child: Text(
              line.message,
              style: TextStyle(
                color: color,
                fontFamily: 'monospace',
                fontSize: 10.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
