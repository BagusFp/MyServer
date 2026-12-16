import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/hermes_api.dart';
import '../services/hermes_store.dart';
import '../state/app_state.dart';
import 'hermes_chat_screen.dart';

/// Setelan Hermes: status, pemasangan otomatis, konfigurasi model, doctor,
/// dan izin eksekusi tool.
class HermesSettingsScreen extends StatefulWidget {
  const HermesSettingsScreen({super.key});

  @override
  State<HermesSettingsScreen> createState() => _HermesSettingsScreenState();
}

class _HermesSettingsScreenState extends State<HermesSettingsScreen> {
  static const _yoloKey = 'hermes_yolo';

  late final HermesApi _api;
  final _store = HermesStore();
  HermesStatus _status = HermesStatus.missing;
  bool _loading = true;
  bool _busy = false;
  bool _installing = false;
  bool _yolo = false;
  String? _log;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api = HermesApi(context.read<AppState>().ssh);
    _load();
    _loadYolo();
  }

  Future<void> _loadYolo() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _yolo = prefs.getBool(_yoloKey) ?? false);
  }

  Future<void> _setYolo(bool value) async {
    if (value) {
      final ok = await confirmRisk(
        context,
        title: L10n.t('hermes.yolo'),
        body: L10n.t('hermes.yoloWarning'),
        confirmLabel: L10n.t('common.run'),
        destructive: true,
      );
      if (!ok) return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_yoloKey, value);
    if (!mounted) return;
    setState(() => _yolo = value);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final state = context.read<AppState>();
    final serverId = state.serverKey ?? state.profile?.host;
    final status = await _api.status();
    if (status.installed) {
      await _store.saveStatus(serverId, status);
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _loading = false;
    });
  }

  Future<void> _install() async {
    if (_installing) return;
    setState(() => _installing = true);
    final notifier = ValueNotifier<String>('');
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
              valueListenable: notifier,
              builder: (_, text, __) => Column(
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
        onLog: (text) => notifier.value = text,
      );
      close();
      if (!mounted) return;
      snack(context, result);
      await _load();
    } catch (e) {
      close();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      notifier.dispose();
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
      setState(() => _busy = true);
      try {
        final result = await _api.configure(
          model: model.text,
          provider: provider.text,
          apiKey: key.text,
          envKey: envKey,
        );
        if (!mounted) return;
        snack(context, result);
        await _load();
      } catch (e) {
        if (!mounted) return;
        snack(context, L10n.t('common.failed', {'error': '$e'}));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    model.dispose();
    provider.dispose();
    key.dispose();
  }

  Future<void> _doctor() async {
    setState(() => _busy = true);
    try {
      _log = await _api.doctor();
    } catch (e) {
      _log = L10n.t('common.failed', {'error': '$e'});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('hermes.settings')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading || _installing ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            PageHeader(
              eyebrow: L10n.t('settings.group.ai'),
              title: 'Hermes Agent',
              subtitle: L10n.t('settings.aiHermesSub'),
              icon: Icons.smart_toy_rounded,
              accent: Palette.lavender,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 4)
            else
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: _status.installed
                              ? Icons.verified_rounded
                              : Icons.cloud_download_rounded,
                          color: _status.installed
                              ? Palette.mint
                              : Palette.tangerine,
                          size: 44,
                          radius: 14,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _status.installed
                                    ? L10n.t('hermes.status')
                                    : L10n.t('hermes.notInstalled'),
                                style: context.theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _status.installed
                                    ? '${_status.version}'
                                    : L10n.t('hermes.notInstalledBody'),
                                style: context.theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_status.installed) ...[
                      const SizedBox(height: 14),
                      _KV(
                        label: L10n.t('hermes.activeModel'),
                        value: _status.configured
                            ? _status.model
                            : L10n.t('hermes.needConfigShort'),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: _busy ? null : _configure,
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: Text(L10n.t('hermes.reconfigure')),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _doctor,
                            icon: const Icon(Icons.medical_services_rounded,
                                size: 18),
                            label: Text(L10n.t('hermes.doctor')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const HermesChatScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.chat_bubble_rounded,
                                size: 18),
                            label: Text(L10n.t('settings.aiOpen')),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _installing ? null : _install,
                        icon: _installing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.download_rounded),
                        label: Text(L10n.t('settings.aiHermesInstall')),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shield_rounded,
                          size: 18, color: Palette.tangerineDeep),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.t('hermes.yolo'),
                          style: context.theme.textTheme.titleSmall,
                        ),
                      ),
                      Switch(
                        value: _yolo,
                        onChanged: _setYolo,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    L10n.t('hermes.yoloSub'),
                    style: context.theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (_log != null) ...[
              const SizedBox(height: 16),
              SectionHeader(
                title: L10n.t('hermes.doctor'),
                subtitle: L10n.t('hermes.doctorDone'),
              ),
              const SizedBox(height: 8),
              _CodeCard(text: _log!),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Palette.rose, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KV extends StatelessWidget {
  const _KV({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        SelectableText(
          value,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.isDark ? Palette.inkDeep : Palette.creamDeep,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.border),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          height: 1.35,
        ),
      ),
    );
  }
}
