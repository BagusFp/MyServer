import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../core/confirm.dart';

class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _group;
  late final TextEditingController _model;
  String _colorKey = 'tangerine';
  String? _fingerprint;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<AppState>().profile;
    _name = TextEditingController(text: profile?.name ?? '');
    _group = TextEditingController(text: profile?.group ?? 'Umum');
    _model = TextEditingController(text: profile?.defaultModel ?? '');
    _colorKey = profile?.colorKey ?? 'tangerine';
    _loadFingerprint();
  }

  Future<void> _loadFingerprint() async {
    final profile = context.read<AppState>().profile;
    if (profile == null) return;
    final prefs = await SharedPreferences.getInstance();
    final known = prefs.getStringList('known_hosts') ?? <String>[];
    final key = '${profile.host}:${profile.port} ';
    String? fingerprint;
    for (final entry in known) {
      if (entry.startsWith(key)) {
        fingerprint = entry.substring(key.length);
        break;
      }
    }
    if (!mounted) return;
    setState(() => _fingerprint = fingerprint);
  }

  Future<void> _save() async {
    final state = context.read<AppState>();
    final profile = state.profile;
    if (profile == null || _saving) return;
    setState(() => _saving = true);
    final updated = profile.copyWith(
      name: _name.text.trim().isEmpty ? profile.name : _name.text.trim(),
      group: _group.text.trim().isEmpty ? 'Umum' : _group.text.trim(),
      colorKey: _colorKey,
      defaultModel: _model.text.trim(),
    );
    await state.updateProfile(updated);
    if (!mounted) return;
    setState(() => _saving = false);
    snack(context, L10n.t('serverSettings.saved'));
    Navigator.of(context).pop();
  }

  Future<void> _forget() async {
    final profile = context.read<AppState>().profile;
    if (profile == null) return;
    final confirmed = await confirmRisk(context, title: L10n.t('serverSettings.forgetTitle'), body: L10n.t('serverSettings.forgetBody'), confirmLabel: L10n.t('common.run'));
    if (confirmed != true || !mounted) return;
    await context.read<AppState>().forgetServer(profile);
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil('/connect', (route) => false);
  }

  @override
  void dispose() {
    _name.dispose();
    _group.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AppState>().profile;
    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: Text(L10n.t('serverSettings.title'))),
        body: Center(child: Text(L10n.t('common.empty'))),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('serverSettings.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _name,
                  decoration: InputDecoration(
                      labelText: L10n.t('serverSettings.name')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _group,
                  decoration:
                      InputDecoration(labelText: L10n.t('serverSettings.group')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _model,
                  decoration: InputDecoration(
                    labelText: L10n.t('serverSettings.model'),
                    hintText: L10n.t('serverSettings.modelHint'),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  L10n.t('serverSettings.color'),
                  style: context.theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final key in const [
                      'tangerine',
                      'pine',
                      'blue',
                      'pink',
                      'yellow'
                    ])
                      GestureDetector(
                        onTap: () => setState(() => _colorKey = key),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: colorForProfile(key),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Palette.neoBorder,
                              width: _colorKey == key ? 4 : 1.5,
                            ),
                          ),
                          child: _colorKey == key
                              ? const Icon(Icons.check_rounded,
                                  size: 20, color: Palette.ink)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(title: L10n.t('serverSettings.hostKey')),
          const SizedBox(height: 8),
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  _fingerprint ??
                      L10n.t('serverSettings.hostKeySub') + ' — ' +
                          L10n.t('common.notSet'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${profile.username}@${profile.address}',
                  style: const TextStyle(
                      fontSize: 11, color: Palette.inkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SoftCard(
            color: Palette.rose.withValues(alpha: 0.1),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.link_off_rounded, color: Palette.rose),
              title: Text(L10n.t('serverSettings.forget')),
              subtitle: Text(L10n.t('serverSettings.forgetSub')),
              onTap: _forget,
            ),
          ),
        ],
      ),
    );
  }
}
