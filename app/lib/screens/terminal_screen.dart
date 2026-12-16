import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

const _snippets = [
  'htop',
  'top',
  'uptime',
  'df -h',
  'free -h',
  'ss -tulpn | grep LISTEN',
  'journalctl -p err -n 30 --no-pager',
];

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key, this.initialCommand});

  /// Perintah yang langsung dikirim setelah shell siap, mis. `docker exec`.
  final String? initialCommand;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  static const _fontKey = 'terminal_font_size';

  WebViewController? _controller;
  SSHSession? _shell;
  StreamSubscription<Uint8List>? _stdout;
  StreamSubscription<Uint8List>? _stderr;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  bool _ready = false;
  bool _connecting = false;
  bool _ctrl = false;
  bool _alt = false;
  bool _showKeys = true;
  double _fontSize = 12;
  String _selection = '';
  String? _error;
  bool _initialSent = false;

  @override
  void initState() {
    super.initState();
    _restoreFont();
    _prepare();
  }

  Future<void> _restoreFont() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_fontKey);
    if (saved != null && mounted) setState(() => _fontSize = saved);
  }

  Future<void> _prepare() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Palette.inkDeep)
      ..addJavaScriptChannel(
        'Flutter',
        onMessageReceived: (message) => _onBridge(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _startShell(),
          onWebResourceError: (error) {
            if (mounted) {
              setState(() => _error = 'WebView: ${error.description}');
            }
          },
        ),
      )
      ..loadFlutterAsset('assets/web/terminal.html');
    if (!mounted) return;
    setState(() => _controller = controller);
  }

  Future<void> _startShell() async {
    if (_shell != null || _connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final shell = await context.read<AppState>().ssh.openShell(
            pty: const SSHPtyConfig(width: 80, height: 24),
          );
      _shell = shell;
      _stdout = shell.stdout.listen(_forward);
      _stderr = shell.stderr.listen(_forward);
      if (!mounted) return;
      setState(() {
        _ready = true;
        _connecting = false;
      });
      _applyFont();
      _sendInitial();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal membuka shell: $e';
        _connecting = false;
      });
    }
  }

  void _sendInitial() {
    final command = widget.initialCommand?.trim();
    if (_initialSent || command == null || command.isEmpty) return;
    _initialSent = true;
    // Tunggu prompt pertama muncul sebelum mengetik perintah.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!mounted || !_ready) return;
      _sendLine(command);
    });
  }

  void _forward(Uint8List bytes) {
    final encoded = base64Encode(bytes);
    _controller?.runJavaScript('window.termWrite("$encoded")');
  }

  void _onBridge(String message) {
    if (message.startsWith('D:')) {
      final bytes = base64Decode(message.substring(2));
      _shell?.write(bytes);
    } else if (message.startsWith('R:')) {
      final match = RegExp(r'^R:(\d+)x(\d+)$').firstMatch(message);
      if (match != null) {
        final cols = int.tryParse(match.group(1)!) ?? 80;
        final rows = int.tryParse(match.group(2)!) ?? 24;
        _shell?.resizeTerminal(cols, rows);
      }
    } else if (message.startsWith('S:')) {
      _selection = utf8.decode(
        base64Decode(message.substring(2)),
        allowMalformed: true,
      );
    }
  }

  String _withModifiers(String text) {
    if (text.isEmpty) return text;
    var value = text;
    if (_ctrl) {
      final upper = value.toUpperCase();
      final code = upper.codeUnitAt(0);
      if (code >= 64 && code <= 95) {
        value = String.fromCharCode(code & 0x1f) + value.substring(1);
      }
    }
    if (_alt) value = '\x1b$value';
    if (_ctrl || _alt) {
      _ctrl = false;
      _alt = false;
      if (mounted) setState(() {});
    }
    return value;
  }

  void _write(String text) {
    if (_shell == null) return;
    _shell!.write(Uint8List.fromList(utf8.encode(_withModifiers(text))));
  }

  void _sendLine(String line) {
    final command = line.trim();
    if (command.isEmpty || _shell == null) return;
    _ctrl = false;
    _alt = false;
    _shell!.write(Uint8List.fromList(utf8.encode('$command\r')));
    setState(() {});
  }

  void _sendText() {
    final command = _input.text;
    if (command.isEmpty || _shell == null) return;
    // Baris perintah tidak memakai sticky modifier huruf pertama.
    final ctrl = _ctrl;
    final alt = _alt;
    _ctrl = false;
    _alt = false;
    _shell!.write(Uint8List.fromList(utf8.encode('$command\r')));
    if (ctrl || alt) {
      // Biarkan modifier kembali seperti semula kalau user masih menahannya.
      _ctrl = ctrl;
      _alt = alt;
    }
    _input.clear();
    setState(() {});
  }

  void _sendKey(String sequence) {
    if (_shell == null) return;
    _shell!.write(Uint8List.fromList(utf8.encode(sequence)));
  }

  Future<void> _copySelection() async {
    var selected = _selection;
    if (selected.isEmpty && _controller != null) {
      try {
        final raw = await _controller!
            .runJavaScriptReturningResult('window.termSelection()');
        selected = raw.toString();
        selected = selected.replaceAll(RegExp(r'^"|"$'), '');
      } catch (_) {}
    }
    if (selected.trim().isEmpty) {
      _toast(L10n.t('term.noSelection'));
      return;
    }
    await Clipboard.setData(ClipboardData(text: selected));
    _toast(L10n.t('term.copied'));
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    _write(text);
  }

  Future<void> _pickFontSize() async {
    var value = _fontSize;
    final result = await showModalBottomSheet<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L10n.t('term.font'),
                    style: ctx.theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('A',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Expanded(
                      child: Slider(
                        value: value,
                        min: 9,
                        max: 22,
                        divisions: 13,
                        label: value.toStringAsFixed(0),
                        onChanged: (v) {
                          setSheet(() => value = v);
                          _setFont(v, persist: false);
                        },
                      ),
                    ),
                    const Text('A',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, value),
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null) await _setFont(result);
  }

  Future<void> _setFont(double size, {bool persist = true}) async {
    setState(() => _fontSize = size.clamp(9, 22));
    _applyFont();
    if (!persist) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontKey, _fontSize);
  }

  void _applyFont() {
    _controller?.runJavaScript(
      'window.termSetFontSize(${_fontSize.toStringAsFixed(0)})',
    );
  }

  Future<void> _tmux() async {
    final controller =
        TextEditingController(text: 'saku');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('term.tmux')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.t('term.tmuxHint'),
                style: ctx.theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Session',
                prefixIcon: const Icon(Icons.grid_view_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, controller.text.trim()),
            child: Text(L10n.t('common.run')),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    if (!RegExp(r'^[A-Za-z0-9_-]{1,32}$').hasMatch(name)) {
      _toast('Nama sesi hanya huruf, angka, - dan _.');
      return;
    }
    _sendLine('tmux new -A -s $name');
  }

  Future<void> _reconnect() async {
    await _stdout?.cancel();
    await _stderr?.cancel();
    _stdout = null;
    _stderr = null;
    _shell?.close();
    _shell = null;
    _selection = '';
    _initialSent = false;
    _controller?.runJavaScript('window.termClear()');
    if (mounted) {
      setState(() => _ready = false);
    }
    await _startShell();
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  @override
  void dispose() {
    _stdout?.cancel();
    _stderr?.cancel();
    _shell?.close();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(L10n.t('term.title')),
            const SizedBox(width: 8),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _ready ? Palette.mint : Palette.rose,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: L10n.t('term.ctrlC'),
            onPressed: _ready ? () => _sendKey('\x03') : null,
            icon: const Icon(Icons.front_hand_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: L10n.t('common.more'),
            onSelected: (value) {
              switch (value) {
                case 'copy':
                  _copySelection();
                case 'paste':
                  _paste();
                case 'font':
                  _pickFontSize();
                case 'tmux':
                  _tmux();
                case 'keys':
                  setState(() => _showKeys = !_showKeys);
                case 'clear':
                  _controller?.runJavaScript('window.termClear()');
                case 'reconnect':
                  _reconnect();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'copy',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.copy_rounded),
                  title: Text(L10n.t('term.copy')),
                ),
              ),
              PopupMenuItem(
                value: 'paste',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.content_paste_rounded),
                  title: Text(L10n.t('term.paste')),
                ),
              ),
              PopupMenuItem(
                value: 'font',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.text_fields_rounded),
                  title: Text(
                      '${L10n.t('term.font')} • ${_fontSize.toStringAsFixed(0)}'),
                ),
              ),
              PopupMenuItem(
                value: 'tmux',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.grid_view_rounded),
                  title: Text(L10n.t('term.tmux')),
                ),
              ),
              PopupMenuItem(
                value: 'keys',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_showKeys
                      ? Icons.keyboard_hide_rounded
                      : Icons.keyboard_rounded),
                  title: Text(L10n.t('term.keys')),
                ),
              ),
              PopupMenuItem(
                value: 'clear',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cleaning_services_rounded),
                  title: Text(L10n.t('term.clear')),
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'reconnect',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.refresh_rounded),
                  title: Text(L10n.t('term.reconnect')),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              children: [
                for (final snippet in _snippets)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: Material(
                      color: context.isDark
                          ? Palette.surfaceDarkAlt
                          : Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: _ready ? () => _sendLine(snippet) : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: context.isDark
                                  ? const Color(0xFF5B5149)
                                  : const Color(0xFFD8C8B0),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              snippet,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.1,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: _ready
                                    ? (context.isDark
                                        ? Palette.cream
                                        : Palette.ink)
                                    : context.textSoft.withValues(alpha: 0.75),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Palette.rose, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!,
                        style: const TextStyle(
                            color: Palette.rose, fontSize: 11.5)),
                  ),
                  TextButton(
                    onPressed: _reconnect,
                    child: Text(L10n.t('term.reconnect')),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(6, 2, 6, 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  children: [
                    if (_controller == null)
                      const Center(child: CircularProgressIndicator())
                    else
                      WebViewWidget(controller: _controller!),
                    if (_connecting && _controller != null)
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: LinearProgressIndicator(minHeight: 2.5),
                      ),
                    if (!_ready && !_connecting && _error == null)
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: Center(
                            child: Text(
                              'Menyiapkan shell…',
                              style: TextStyle(
                                color: Color(0xFF9C9188),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_showKeys)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  _KeyButton(
                    label: 'Esc',
                    onTap: _ready ? () => _sendKey('\x1b') : null,
                  ),
                  _KeyButton(
                    label: 'Tab',
                    onTap: _ready ? () => _sendKey('\t') : null,
                  ),
                  _KeyButton(
                    label: 'Ctrl',
                    active: _ctrl,
                    onTap: _ready
                        ? () => setState(() {
                              _ctrl = !_ctrl;
                              _alt = false;
                            })
                        : null,
                  ),
                  _KeyButton(
                    label: 'Alt',
                    active: _alt,
                    onTap: _ready
                        ? () => setState(() {
                              _alt = !_alt;
                              _ctrl = false;
                            })
                        : null,
                  ),
                  _KeyButton(
                    label: '↑',
                    onTap: _ready ? () => _sendKey('\x1b[A') : null,
                  ),
                  _KeyButton(
                    label: '↓',
                    onTap: _ready ? () => _sendKey('\x1b[B') : null,
                  ),
                  _KeyButton(
                    label: '←',
                    onTap: _ready ? () => _sendKey('\x1b[D') : null,
                  ),
                  _KeyButton(
                    label: '→',
                    onTap: _ready ? () => _sendKey('\x1b[C') : null,
                  ),
                  _KeyButton(
                    label: 'Home',
                    onTap: _ready ? () => _sendKey('\x1b[H') : null,
                  ),
                  _KeyButton(
                    label: 'End',
                    onTap: _ready ? () => _sendKey('\x1b[F') : null,
                  ),
                  for (final char in const ['|', '-', '/', '~', '_', r'$'])
                    _KeyButton(
                      label: char,
                      onTap: _ready ? () => _write(char) : null,
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                children: [
                  Text(
                    _ready ? '●' : '○',
                    style: TextStyle(
                        color: _ready ? Palette.pine : Palette.rose,
                        fontSize: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _inputFocus,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.send,
                      style: TextStyle(
                          fontFamily: 'monospace', fontSize: _fontSize),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        hintText: _ctrl
                            ? 'Ctrl + …'
                            : _alt
                                ? 'Alt + …'
                                : L10n.t('term.hint'),
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  IconButton(
                    onPressed: _ready ? _sendText : null,
                    icon: const Icon(Icons.send_rounded,
                        color: Palette.tangerineDeep),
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

class _KeyButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback? onTap;

  const _KeyButton({
    required this.label,
    this.active = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      child: Material(
        color: active
            ? Palette.tangerine
            : (context.isDark
                ? const Color(0xFF3A332E)
                : const Color(0xFFFFFBF4)),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minWidth: 40, minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? Palette.tangerine
                    : (context.isDark
                        ? const Color(0xFF5B5149)
                        : const Color(0xFFD8C8B0)),
              ),
            ),
            child: Center(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: !enabled
                      ? context.textSoft.withValues(alpha: 0.8)
                      : active
                          ? Colors.white
                          : (context.isDark ? Palette.cream : Palette.ink),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
