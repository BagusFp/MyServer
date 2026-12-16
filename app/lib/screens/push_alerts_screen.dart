import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../core/confirm.dart';
import '../services/push_alert_service.dart';

/// Setelan push alert eksternal: ntfy, Telegram, atau webhook.
class PushAlertsScreen extends StatefulWidget {
  const PushAlertsScreen({super.key});

  @override
  State<PushAlertsScreen> createState() => _PushAlertsScreenState();
}

class _PushAlertsScreenState extends State<PushAlertsScreen> {
  final _ntfy = TextEditingController();
  final _token = TextEditingController();
  final _chat = TextEditingController();
  final _webhook = TextEditingController();
  var _config = const PushConfig();
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ntfy.dispose();
    _token.dispose();
    _chat.dispose();
    _webhook.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config = await PushAlertService.instance.load();
    if (!mounted) return;
    setState(() {
      _config = config;
      _ntfy.text = config.ntfy;
      _token.text = config.telegramToken;
      _chat.text = config.telegramChat;
      _webhook.text = config.webhook;
      _loading = false;
    });
  }

  PushConfig _fromForm() => _config.copyWith(
        ntfy: _ntfy.text.trim(),
        telegramToken: _token.text.trim(),
        telegramChat: _chat.text.trim(),
        webhook: _webhook.text.trim(),
      );

  Future<void> _save({bool test = false}) async {
    final config = _fromForm();
    setState(() => _busy = true);
    try {
      await PushAlertService.instance.save(config);
      if (!mounted) return;
      setState(() => _config = config);
      if (test) {
        final result = config.configured
            ? await PushAlertService.instance.test(config)
            : L10n.t('push.notConfigured');
        if (!mounted) return;
        snack(context, result);
      } else {
        snack(context, L10n.t('push.saved'));
      }
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('push.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('push.test'),
            onPressed: _loading || _busy ? null : () => _save(test: true),
            icon: const Icon(Icons.send_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          PageHeader(
            eyebrow: L10n.t('settings.group.data'),
            title: L10n.t('push.title'),
            subtitle: L10n.t('push.subtitle'),
            icon: Icons.notifications_active_rounded,
            accent: Palette.tangerineDeep,
          ),
          const SizedBox(height: 16),
          if (_loading)
            const SkeletonCard(lines: 5)
          else ...[
            SoftCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _config.enabled,
                    onChanged: (value) =>
                        setState(() => _config = _config.copyWith(enabled: value)),
                    title: Text(
                      L10n.t('push.enabled'),
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      L10n.t('push.secretHelp'),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _config.channel,
                    decoration: InputDecoration(
                      labelText: L10n.t('push.channel'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'ntfy',
                        child: Text(L10n.t('push.ntfy')),
                      ),
                      DropdownMenuItem(
                        value: 'telegram',
                        child: Text(L10n.t('push.telegram')),
                      ),
                      DropdownMenuItem(
                        value: 'webhook',
                        child: Text(L10n.t('push.webhook')),
                      ),
                    ],
                    onChanged: (value) => setState(
                      () => _config = _config.copyWith(channel: value ?? 'ntfy'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_config.channel == 'ntfy')
                    TextField(
                      controller: _ntfy,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: L10n.t('push.ntfyTopic'),
                        hintText: L10n.t('push.ntfyHint'),
                      ),
                    )
                  else if (_config.channel == 'telegram') ...[
                    TextField(
                      controller: _token,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: L10n.t('push.telegramToken'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _chat,
                      decoration: InputDecoration(
                        labelText: L10n.t('push.telegramChat'),
                      ),
                    ),
                  ] else
                    TextField(
                      controller: _webhook,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: L10n.t('push.webhookUrl'),
                        hintText: 'https://example.com/hook',
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _save(),
                        icon: const Icon(Icons.save_rounded),
                        label: Text(L10n.t('push.save')),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed:
                            _busy ? null : () => _save(test: true),
                        icon: const Icon(Icons.send_rounded),
                        label: Text(L10n.t('push.test')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.all(16),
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
                      L10n.t('push.secretHelp'),
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
