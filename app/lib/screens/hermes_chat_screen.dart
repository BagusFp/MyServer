import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/hermes_api.dart';
import '../services/hermes_store.dart';
import '../state/app_state.dart';
import 'hermes_settings_screen.dart';

/// Halaman AI utama yang berfokus ke Hermes Agent dengan cache deteksi
/// per-server dan riwayat percakapan tersimpan di SharedPreferences.
class HermesChatScreen extends StatefulWidget {
  const HermesChatScreen({super.key});

  @override
  State<HermesChatScreen> createState() => _HermesChatScreenState();
}

class _HermesChatScreenState extends State<HermesChatScreen> {
  final _store = HermesStore();
  final _messages = <HermesChatMessage>[];
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  late final HermesApi _api;
  List<HermesConversation> _conversations = const [];
  HermesStatus _status = HermesStatus.missing;
  String? _activeServerId;
  String? _conversationId;
  String? _sessionId;
  bool _loading = true;
  bool _busy = false;
  bool _installing = false;
  bool _yolo = false;
  String? _error;

  String _currentServerId(AppState state) =>
      state.serverKey ?? state.profile?.host ?? 'default';

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _api = HermesApi(state.ssh, reconnect: state.reconnect);
    _activeServerId = _currentServerId(state);
    _bootstrap();
    _loadYolo();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final serverId = _currentServerId(context.read<AppState>());
    if (_activeServerId != null && _activeServerId != serverId) {
      _activeServerId = serverId;
      _bootstrap();
    }
  }

  Future<void> _loadYolo() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _yolo = prefs.getBool('hermes_yolo') ?? false);
  }

  Future<void> _bootstrap() async {
    final serverId = _activeServerId ?? _currentServerId(context.read<AppState>());
    final cachedStatus = await _store.loadStatus(serverId);
    final conversations = await _store.loadConversations(serverId);
    final activeId = await _store.loadActiveConversationId(serverId);
    if (!mounted) return;

    HermesConversation? active;
    if (conversations.isNotEmpty) {
      active = conversations.firstWhere(
        (c) => c.id == activeId,
        orElse: () => conversations.first,
      );
    }

    setState(() {
      _conversations = conversations;
      _messages.clear();
      if (active != null) {
        _conversationId = active.id;
        _sessionId = active.sessionId;
        _messages.addAll(active.messages);
      } else {
        _conversationId = null;
        _sessionId = null;
      }
      if (cachedStatus != null && cachedStatus.installed) {
        _status = cachedStatus;
        _api.seedBinary(cachedStatus.binary);
        _loading = false;
        _error = null;
        if (_messages.isEmpty) {
          _messages.add(_welcomeMessage(cachedStatus));
        }
      }
    });

    if (cachedStatus != null && cachedStatus.installed) {
      _scrollToBottom();
      return;
    }

    await _loadStatus(force: true);
  }

  HermesChatMessage _welcomeMessage(HermesStatus status) => HermesChatMessage(
        false,
        text: status.configured
            ? L10n.t('hermes.welcome', {'model': status.model})
            : L10n.t('hermes.needConfig'),
      );

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadStatus({bool force = false}) async {
    final state = context.read<AppState>();
    final serverId = _currentServerId(state);
    if (!force) {
      final cached = await _store.loadStatus(serverId);
      if (cached != null && cached.installed) {
        _api.seedBinary(cached.binary);
        if (!mounted) return;
        setState(() {
          _status = cached;
          _loading = false;
          _error = null;
          if (_messages.isEmpty) _messages.add(_welcomeMessage(cached));
        });
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await _api.status();
      if (status.installed) {
        await _store.saveStatus(serverId, status);
      }
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
        if (status.installed && _messages.isEmpty) {
          _messages.add(_welcomeMessage(status));
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _persistConversation() async {
    final serverId = _activeServerId ?? _currentServerId(context.read<AppState>());
    final hasUserMsg = _messages.any((m) => m.isUser);
    if (!hasUserMsg) return;

    final id = _conversationId ??
        'chat_${DateTime.now().millisecondsSinceEpoch}';
    _conversationId = id;
    final firstUser = _messages.firstWhere((m) => m.isUser).text.trim();
    final title = firstUser.length > 48
        ? '${firstUser.substring(0, 48)}…'
        : firstUser;

    final conv = HermesConversation(
      id: id,
      title: title.isEmpty ? 'Percakapan' : title,
      sessionId: _sessionId,
      updatedAt: DateTime.now(),
      messages: List<HermesChatMessage>.from(_messages),
    );
    final updated = await _store.upsertConversation(serverId, conv);
    if (!mounted) return;
    setState(() => _conversations = updated);
  }

  Future<void> _install() async {
    if (_installing) return;
    setState(() => _installing = true);
    final log = ValueNotifier<String>('');
    var closed = false;
    void close() {
      if (closed) return;
      closed = true;
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }

    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(L10n.t('hermes.installing')),
          content: SizedBox(
            width: double.maxFinite,
            height: 240,
            child: ValueListenableBuilder<String>(
              valueListenable: log,
              builder: (_, text, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const LinearProgressIndicator(minHeight: 4),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      reverse: true,
                      child: Text(
                        text.trim().isEmpty
                            ? L10n.t('hermes.installerWaiting')
                            : text,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    try {
      final result = await _api.installAndVerify(
        onLog: (text) => log.value = text,
      );
      close();
      if (!mounted) return;
      final state = context.read<AppState>();
      await state.audit.log(
        'Hermes: install',
        result,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, result);
      await _loadStatus(force: true);
    } catch (e) {
      close();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      log.dispose();
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _configure() async {
    final model = TextEditingController(text: _status.model);
    final provider = TextEditingController(text: _status.provider);
    final key = TextEditingController();
    var envKey = _envKeyFor(_status.provider);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.t('hermes.configure'),
                    style: sheetContext.theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    L10n.t('hermes.configureSub'),
                    style: sheetContext.theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: provider,
                    decoration: InputDecoration(
                      labelText: L10n.t('hermes.provider'),
                      hintText: 'openrouter',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: model,
                    decoration: InputDecoration(
                      labelText: L10n.t('hermes.model'),
                      hintText: 'anthropic/claude-sonnet-4.6',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: envKey,
                    decoration: InputDecoration(
                      labelText: L10n.t('hermes.envKey'),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'OPENROUTER_API_KEY',
                        child: Text('OPENROUTER_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'ANTHROPIC_API_KEY',
                        child: Text('ANTHROPIC_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'OPENAI_API_KEY',
                        child: Text('OPENAI_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'DEEPSEEK_API_KEY',
                        child: Text('DEEPSEEK_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'GOOGLE_API_KEY',
                        child: Text('GOOGLE_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'XAI_API_KEY',
                        child: Text('XAI_API_KEY'),
                      ),
                      DropdownMenuItem(
                        value: 'HF_TOKEN',
                        child: Text('HF_TOKEN'),
                      ),
                    ],
                    onChanged: (value) =>
                        setSheetState(() => envKey = value ?? envKey),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: key,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: L10n.t('hermes.apiKey'),
                      helperText: L10n.t('hermes.apiKeyHelp'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    icon: const Icon(Icons.save_rounded),
                    label: Text(L10n.t('common.save')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      try {
        final result = await _api.configure(
          model: model.text,
          provider: provider.text,
          apiKey: key.text,
          envKey: envKey,
        );
        if (!mounted) return;
        snack(context, result);
        await _loadStatus(force: true);
      } catch (e) {
        if (!mounted) return;
        snack(context, L10n.t('common.failed', {'error': '$e'}));
      }
    }
    model.dispose();
    provider.dispose();
    key.dispose();
  }

  static String _envKeyFor(String provider) {
    final value = provider.toLowerCase();
    if (value.contains('anthropic')) return 'ANTHROPIC_API_KEY';
    if (value.contains('openai')) return 'OPENAI_API_KEY';
    if (value.contains('deepseek')) return 'DEEPSEEK_API_KEY';
    if (value.contains('gemini') || value.contains('google')) {
      return 'GOOGLE_API_KEY';
    }
    if (value.contains('xai') || value.contains('grok')) return 'XAI_API_KEY';
    if (value.contains('hugging')) return 'HF_TOKEN';
    return 'OPENROUTER_API_KEY';
  }

  Future<void> _send() async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty || _busy) return;
    if (!_status.installed) {
      snack(context, L10n.t('hermes.notInstalledShort'));
      return;
    }
    if (!_status.configured) {
      await _configure();
      return;
    }
    _controller.clear();
    HapticFeedback.selectionClick();
    final message = HermesChatMessage(true, text: prompt);
    final reply = HermesChatMessage(false, text: '', loading: true);
    setState(() {
      _messages
        ..add(message)
        ..add(reply);
      _busy = true;
    });
    _scrollToBottom();
    await _persistConversation();
    try {
      final result = await _api.chat(
        prompt: prompt,
        sessionId: _sessionId,
        yolo: _yolo,
        onProgress: (partial) {
          if (!mounted) return;
          setState(() {
            reply
              ..text = partial
              ..loading = true;
          });
          _scrollToBottom();
        },
        onTool: (event) {
          if (!mounted) return;
          final detail = event.detail == null ? '' : ': ${event.detail}';
          setState(() {
            reply.activity.add(
              '${event.finished ? '✓' : '→'} ${event.name}$detail',
            );
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _sessionId = result.sessionId;
        reply
          ..text = result.text
          ..loading = false;
      });
      await _persistConversation();
      if (!mounted) return;
      final state = context.read<AppState>();
      state.audit.log(
        'Hermes: chat',
        prompt.length > 180 ? '${prompt.substring(0, 180)}…' : prompt,
        server: state.serverKey,
        risk: 'safe',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        reply
          ..text = L10n.t('common.failed', {'error': '$e'})
          ..loading = false;
      });
      await _persistConversation();
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollToBottom();
    }
  }

  Future<void> _stop() async {
    await _api.stop();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _newChat() async {
    final serverId = _activeServerId ?? _currentServerId(context.read<AppState>());
    await _store.saveActiveConversationId(serverId, null);
    if (!mounted) return;
    setState(() {
      _conversationId = null;
      _sessionId = null;
      _messages
        ..clear()
        ..add(_welcomeMessage(_status));
    });
  }

  Future<void> _openHistory() async {
    final serverId = _activeServerId ?? _currentServerId(context.read<AppState>());
    final list = await _store.loadConversations(serverId);
    if (!mounted) return;
    setState(() => _conversations = list);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          L10n.t('hermes.history'),
                          style: sheetContext.theme.textTheme.titleLarge,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _newChat();
                        },
                        icon: const Icon(Icons.add_comment_outlined, size: 16),
                        label: Text(L10n.t('ai.newChat')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_conversations.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          L10n.t('hermes.historyEmpty'),
                          style: sheetContext.theme.textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.55,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _conversations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final conv = _conversations[index];
                          final active = conv.id == _conversationId;
                          final stamp =
                              '${conv.updatedAt.day}/${conv.updatedAt.month} '
                              '${conv.updatedAt.hour.toString().padLeft(2, '0')}:'
                              '${conv.updatedAt.minute.toString().padLeft(2, '0')}';
                          return SoftCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            borderColor: active ? context.accent : null,
                            onTap: () async {
                              await _store.saveActiveConversationId(
                                serverId,
                                conv.id,
                              );
                              if (!mounted) return;
                              setState(() {
                                _conversationId = conv.id;
                                _sessionId = conv.sessionId;
                                _messages
                                  ..clear()
                                  ..addAll(conv.messages);
                              });
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              _scrollToBottom();
                            },
                            child: Row(
                              children: [
                                Icon(
                                  active
                                      ? Icons.chat_bubble_rounded
                                      : Icons.chat_bubble_outline_rounded,
                                  size: 18,
                                  color: active
                                      ? context.accent
                                      : context.textSoft,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        conv.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: sheetContext
                                            .theme.textTheme.bodyLarge,
                                      ),
                                      Text(
                                        '${L10n.t('hermes.messagesCount', {'count': '${conv.messages.length}'})}  •  $stamp',
                                        style: sheetContext
                                            .theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: L10n.t('common.delete'),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: Palette.rose,
                                  ),
                                  onPressed: () async {
                                    final remaining =
                                        await _store.deleteConversation(
                                      serverId,
                                      conv.id,
                                    );
                                    if (!mounted) return;
                                    setState(() {
                                      _conversations = remaining;
                                      if (_conversationId == conv.id) {
                                        if (remaining.isNotEmpty) {
                                          final next = remaining.first;
                                          _conversationId = next.id;
                                          _sessionId = next.sessionId;
                                          _messages
                                            ..clear()
                                            ..addAll(next.messages);
                                        } else {
                                          _conversationId = null;
                                          _sessionId = null;
                                          _messages
                                            ..clear()
                                            ..add(_welcomeMessage(_status));
                                        }
                                      }
                                    });
                                    setSheetState(() {});
                                  },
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
          );
        },
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hermes'),
        actions: [
          IconButton(
            tooltip: L10n.t('hermes.history'),
            onPressed: _openHistory,
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: L10n.t('ai.newChat'),
            onPressed: _newChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: L10n.t('hermes.refreshStatus'),
            onPressed: _loading ? null : () => _loadStatus(force: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: L10n.t('hermes.settings'),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const HermesSettingsScreen(),
                ),
              );
              if (mounted) {
                await _loadYolo();
                await _loadStatus();
              }
            },
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _statusBanner(),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: _messages.length,
              itemBuilder: (context, index) => _bubble(_messages[index]),
            ),
          ),
          _inputBar(),
        ],
      ),
    );
  }

  Widget _statusBanner() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: LinearProgressIndicator(minHeight: 3),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: SoftCard(
          color: Palette.rose.withValues(alpha: 0.12),
          padding: const EdgeInsets.all(12),
          child: Text(
            _error!,
            style: const TextStyle(color: Palette.rose, fontSize: 11.5),
          ),
        ),
      );
    }
    if (!_status.installed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: SoftCard(
          color: Palette.tangerine.withValues(alpha: 0.12),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                L10n.t('hermes.notInstalled'),
                style: context.theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                L10n.t('hermes.notInstalledBody'),
                style: context.theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _installing ? null : _install,
                icon: _installing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
                label: Text(L10n.t('hermes.install')),
              ),
            ],
          ),
        ),
      );
    }
    final accent = context.accent;
    return Material(
      color: accent.withValues(alpha: context.isDark ? 0.16 : 0.10),
      child: InkWell(
        onTap: _configure,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.smart_toy_rounded,
                size: 17,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _status.configured
                      ? '${_status.model}  •  ${_status.version}'
                      : L10n.t('hermes.needConfigShort'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: context.isDark
                        ? Color.lerp(accent, Colors.white, 0.35)!
                        : accent,
                  ),
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble(HermesChatMessage message) {
    final isUser = message.isUser;
    final time =
        '${message.time.hour.toString().padLeft(2, '0')}:'
        '${message.time.minute.toString().padLeft(2, '0')}';
    final textColor = isUser ? Colors.white : context.text;
    final metaColor = isUser
        ? Colors.white.withValues(alpha: 0.78)
        : context.textSoft;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        decoration: BoxDecoration(
          color: isUser ? context.accent : context.surfaceAlt,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUser
                ? context.accent
                : context.border.withValues(alpha: 0.65),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.activity.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final item in message.activity.take(6))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (isUser ? Colors.white : context.accent)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          item,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            color: textColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (message.loading && message.text.isEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Hermes berpikir…',
                    style: TextStyle(fontSize: 11.5, color: textColor),
                  ),
                ],
              )
            else
              SelectableText(
                message.text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: textColor,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              time,
              style: TextStyle(
                fontSize: 9,
                color: metaColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: L10n.t('hermes.hint'),
                  prefixIcon: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _busy
                ? IconButton.filled(
                    tooltip: L10n.t('ai.stop'),
                    onPressed: _stop,
                    icon: const Icon(Icons.stop_rounded),
                  )
                : IconButton.filled(
                    tooltip: L10n.t('ai.send'),
                    onPressed: _send,
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
          ],
        ),
      ),
    );
  }
}
