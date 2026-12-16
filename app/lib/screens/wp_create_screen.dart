import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/wp_service.dart';
import '../state/app_state.dart';

class WpCreateScreen extends StatefulWidget {
  const WpCreateScreen({super.key});

  @override
  State<WpCreateScreen> createState() => _WpCreateScreenState();
}

class _WpCreateScreenState extends State<WpCreateScreen> {
  final _domain = TextEditingController();
  final _path = TextEditingController();
  final _dbName = TextEditingController();
  final _dbUser = TextEditingController();
  final _dbPassword = TextEditingController();
  final _title = TextEditingController();
  final _adminUser = TextEditingController(text: 'admin');
  final _adminPassword = TextEditingController();
  final _adminEmail = TextEditingController();
  bool _nginx = true;
  bool _running = false;
  String? _error;

  WpService get _service => WpService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _dbPassword.text = _randomPassword();
    _adminPassword.text = _randomPassword();
  }

  @override
  void dispose() {
    for (final controller in [
      _domain,
      _path,
      _dbName,
      _dbUser,
      _dbPassword,
      _title,
      _adminUser,
      _adminPassword,
      _adminEmail,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String _randomPassword() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%&*';
    final random = Random.secure();
    return List.generate(20, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  String get _slug {
    final host = _domain.text.trim().toLowerCase();
    final base = host.replaceAll(RegExp(r'[^a-z0-9]'), '_');
    return base.isEmpty ? 'wordpress' : base;
  }

  void _fillDefaults() {
    if (_path.text.trim().isEmpty && _domain.text.trim().isNotEmpty) {
      _path.text = '/var/www/${_domain.text.trim()}';
    }
    if (_dbName.text.trim().isEmpty) _dbName.text = '${_slug}_wp';
    if (_dbUser.text.trim().isEmpty) _dbUser.text = '${_slug}_wp';
    if (_title.text.trim().isEmpty) _title.text = _domain.text.trim();
  }

  Future<void> _submit() async {
    _fillDefaults();
    final state = context.read<AppState>();
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final output = await _service.createSite(
        domain: _domain.text,
        path: _path.text,
        dbName: _dbName.text,
        dbUser: _dbUser.text,
        dbPassword: _dbPassword.text,
        title: _title.text,
        adminUser: _adminUser.text,
        adminPassword: _adminPassword.text,
        adminEmail: _adminEmail.text,
        nginx: _nginx,
      );
      await state.audit.log(
        'WP Toolkit: buat ${_domain.text.trim()}',
        output,
        server: state.serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      snack(context, L10n.t('wp.created', {'domain': _domain.text.trim()}));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('wp.newSiteTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          PageHeader(
            eyebrow: 'wp-cli',
            title: L10n.t('wp.newSiteTitle'),
            subtitle: L10n.t('wp.createHint'),
            icon: Icons.add_business_rounded,
            accent: Palette.pine,
          ),
          const SizedBox(height: 16),
          _field(_domain, L10n.t('wp.domain'), 'example.com',
              keyboard: TextInputType.url),
          const SizedBox(height: 10),
          _field(_path, L10n.t('wp.path'), '/var/www/example.com'),
          const SizedBox(height: 10),
          _field(_title, L10n.t('wp.siteTitle'), 'My Site'),
          const SizedBox(height: 18),
          SectionHeader(title: L10n.t('db.title')),
          const SizedBox(height: 10),
          _field(_dbName, L10n.t('wp.dbName'), 'my_wp'),
          const SizedBox(height: 10),
          _field(_dbUser, L10n.t('wp.dbUser'), 'my_wp'),
          const SizedBox(height: 10),
          _secret(_dbPassword, L10n.t('wp.dbPassword')),
          const SizedBox(height: 18),
          SectionHeader(title: L10n.t('wp.adminUser')),
          const SizedBox(height: 10),
          _field(_adminUser, L10n.t('wp.adminUser'), 'admin'),
          const SizedBox(height: 10),
          _secret(_adminPassword, L10n.t('wp.adminPassword')),
          const SizedBox(height: 10),
          _field(_adminEmail, L10n.t('wp.adminEmail'), 'you@example.com',
              keyboard: TextInputType.emailAddress),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _nginx,
            onChanged: (value) => setState(() => _nginx = value),
            title: Text(L10n.t('wp.createNginx')),
            subtitle: Text(
              L10n.t('wp.createNginxSub'),
              style: context.theme.textTheme.bodySmall,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: SelectableText(
                _error!,
                style: const TextStyle(
                  color: Palette.rose,
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _running ? null : _submit,
            icon: _running
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.rocket_launch_rounded),
            label: Text(
              _running ? L10n.t('wp.creating') : L10n.t('wp.newSite'),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            L10n.t('store.sudoWait'),
            style: context.theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    TextInputType? keyboard,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      autocorrect: false,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Widget _secret(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      obscureText: true,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          tooltip: L10n.t('common.copy'),
          onPressed: () async {
            await _copy(controller.text);
            if (!mounted) return;
            snack(context, L10n.t('common.copied'));
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
        ),
      ),
    );
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
  }
}
