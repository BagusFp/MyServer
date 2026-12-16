import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/audit_service.dart';
import '../services/key_service.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _user;
  late final TextEditingController _password;
  late final TextEditingController _group;
  bool _obscure = true;
  final List<ServerProfile> _saved = [];
  final _keys = KeyService();
  bool _useKey = false;
  bool _hasKey = false;

  @override
  void initState() {
    super.initState();
    final saved = context.read<AppState>().profile;
    _name = TextEditingController(text: saved?.name ?? 'VPS Saya');
    _host = TextEditingController(text: saved?.host ?? '');
    _port = TextEditingController(text: '${saved?.port ?? 22}');
    _user = TextEditingController(text: saved?.username ?? 'root');
    _password = TextEditingController(text: saved?.password ?? '');
    _group = TextEditingController(text: saved?.group ?? 'Umum');
    _useKey = saved?.useKey ?? false;
    _loadSaved();
    _loadKeyState();
  }

  Future<void> _loadKeyState() async {
    final has = await _keys.hasKey();
    if (mounted) setState(() => _hasKey = has);
  }

  Future<void> _generateKey() async {
    try {
      final publicLine = await _keys.generate();
      if (!mounted) return;
      setState(() => _hasKey = true);
      snack(context, 'SSH key dibuat. Pasang ke VPS lewat menu Setelan.', action: SnackBarAction(
            label: 'Salin',
            onPressed: () => Clipboard.setData(ClipboardData(text: publicLine)),
          ));
    } catch (e) {
      if (mounted) {
        snack(context, 'Gagal: $e');
      }
    }
  }

  Future<void> _loadSaved() async {
    final profiles = await context.read<AppState>().store.loadProfiles();
    if (!mounted) return;
    setState(() {
      _saved
        ..clear()
        ..addAll(profiles);
    });
  }

  void _useProfile(ServerProfile profile) {
    setState(() {
      _name.text = profile.name;
      _host.text = profile.host;
      _port.text = '${profile.port}';
      _user.text = profile.username;
      _password.text = profile.password;
      _group.text = profile.group;
      _useKey = profile.useKey;
    });
  }

  Future<void> _removeProfile(ServerProfile profile) async {
    await context
        .read<AppState>()
        .store
        .removeProfile(profile.host, profile.port);
    await _loadSaved();
  }

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _user.dispose();
    _password.dispose();
    _group.dispose();
    super.dispose();
  }

  Future<bool> _verifyHost(String type, String fingerprint) async {
    if (!mounted) return false;
    final approved = await confirmRisk(context, title: L10n.t('login.newDevice'), barrierDismissible: false, cancelLabel: L10n.t('common.cancel'), confirmLabel: L10n.t('login.trust'), destructive: false, bodyWidget: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(L10n.t('login.newDeviceBody'), style: context.theme.textTheme.bodyMedium), const SizedBox(height: 16), SoftCard(padding: const EdgeInsets.all(14), child: SelectableText('\$type\n\$fingerprint', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),),]),);
    return approved;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final state = context.read<AppState>();
    final profile = ServerProfile(
      name: _name.text.trim().isEmpty ? 'VPS Saya' : _name.text.trim(),
      host: _host.text.trim(),
      port: int.tryParse(_port.text.trim()) ?? 22,
      username: _user.text.trim().isEmpty ? 'root' : _user.text.trim(),
      password: _password.text,
      useKey: _useKey,
      group: _group.text.trim().isEmpty ? 'Umum' : _group.text.trim(),
    );

    // SSH Key auth: pastikan key ada di perangkat dulu.
    if (_useKey && !_hasKey) {
      if (!mounted) return;
      snack(context, 'Buat/isi SSH key dulu lalu pasang public key ke VPS.');
      return;
    }

    try {
      await state.connect(profile, verifyHost: _verifyHost);
      await state.store.upsertProfile(profile);
      await AuditService.instance.log(
        'auth.login',
        profile.useKey ? 'SSH key login' : 'Password login',
        server: '${profile.username}@${profile.host}:${profile.port}',
        risk: 'safe',
      );
      await _loadSaved();
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/home');
    } catch (_) {
      if (!mounted) return;
      snack(context, state.lastError ?? 'Gagal terhubung.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final connecting = context.select<AppState, bool>((s) => s.connecting);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF7C3AED)
                                    .withValues(alpha: 0.35),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.dns_rounded,
                              color: Colors.white, size: 28),
                        ),
                        const SizedBox(width: 12),
                        Text('MyServer',
                            style: context.theme.textTheme.titleLarge),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      L10n.t('login.subtitle'),
                      style: context.theme.textTheme.bodyMedium?.copyWith(
                        color: context.textSoft,
                        height: 1.5,
                      ),
                    ),
                    if (_saved.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      SectionHeader(
                        title: L10n.t('login.savedServers'),
                        subtitle: L10n.t('login.savedServersSub'),
                      ),
                      const SizedBox(height: 12),
                      for (final profile in _saved) ...[
                        Builder(
                          builder: (context) {
                            final selected = _host.text.trim() == profile.host &&
                                _name.text.trim() == profile.name;
                            return SoftCard(
                              onTap: () => _useProfile(profile),
                              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                              radius: 18,
                              color: selected ? const Color(0xFF3B245A) : null,
                              borderColor:
                                  selected ? const Color(0xFF7C3AED) : null,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: selected
                                        ? Colors.white.withValues(alpha: 0.14)
                                        : const Color(0xFF7C3AED)
                                            .withValues(alpha: 0.16),
                                    child: Icon(
                                      Icons.dns_rounded,
                                      color: selected
                                          ? const Color(0xFFD8B4FE)
                                          : const Color(0xFF7C3AED),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                profile.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: context
                                                    .theme.textTheme.titleMedium
                                                    ?.copyWith(
                                                  color: selected
                                                      ? Colors.white
                                                      : null,
                                                ),
                                              ),
                                            ),
                                            if (selected) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF7C3AED),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  L10n.t('login.active'),
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${profile.username}@${profile.host}:${profile.port}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context
                                              .theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: selected
                                                ? const Color(0xFFD8CCF0)
                                                : context.textSoft,
                                          ),
                                        ),
                                        if (profile.group.isNotEmpty) ...[
                                          const SizedBox(height: 5),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? Colors.white
                                                      .withValues(alpha: 0.14)
                                                  : Palette.pine
                                                      .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              profile.group,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: selected
                                                    ? const Color(0xFFE9D5FF)
                                                    : Palette.pine,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: L10n.t('common.delete'),
                                    icon: const Icon(Icons.delete_outline_rounded,
                                        size: 20, color: Palette.rose),
                                    onPressed: () => _removeProfile(profile),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                    const SizedBox(height: 20),
                    SoftCard(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                      child: Column(
                        children: [
                          _field(_name, L10n.t('login.name'), Icons.tag_rounded,
                              validator: null),
                          const SizedBox(height: 14),
                          _field(_group, L10n.t('login.group'),
                              Icons.folder_special_rounded,
                              validator: null),
                          const SizedBox(height: 14),
                          _field(_host, L10n.t('login.host'), Icons.public_rounded,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'IP / hostname wajib diisi'
                                  : null),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: _field(_user, L10n.t('login.username'), Icons.person_rounded,
                                    validator: null),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _field(_port, L10n.t('login.port'), Icons.numbers_rounded,
                                    keyboard: TextInputType.number,
                                    validator: (v) {
                                      final n = int.tryParse(v ?? '');
                                      if (n == null || n < 1 || n > 65535) {
                                        return 'Port 1–65535';
                                      }
                                      return null;
                                    }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: L10n.t('login.password'),
                              prefixIcon: const Icon(Icons.key_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(_obscure
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) => (!_useKey && (v == null || v.isEmpty))
                                ? 'Password wajib diisi'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Checkbox(
                                value: _useKey,
                                visualDensity: VisualDensity.compact,
                                onChanged: (v) =>
                                    setState(() => _useKey = v ?? false),
                              ),
                              Expanded(
                                child: Text(
                                  L10n.t('login.useKey'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: _generateKey,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.vpn_key_rounded, size: 18),
                                label: Text(_hasKey
                                    ? L10n.t('login.newKey')
                                    : L10n.t('login.createKey')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 56,
                      child: FilledButton.icon(
                        onPressed: connecting ? null : _submit,
                        icon: connecting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.bolt_rounded),
                        label: Text(connecting
                            ? L10n.t('login.connecting')
                            : L10n.t('login.connect')),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 14, color: context.textSoft),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            L10n.t('login.secure'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    String? Function(String?)? validator,
    TextInputType? keyboard,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
      ),
    );
  }
}
