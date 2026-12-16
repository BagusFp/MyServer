import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/database_service.dart';
import '../state/app_state.dart';

class DatabaseUserScreen extends StatefulWidget {
  const DatabaseUserScreen({
    super.key,
    required this.engine,
    required this.user,
    required this.databases,
  });

  final String engine;
  final String user;
  final List<String> databases;

  @override
  State<DatabaseUserScreen> createState() => _DatabaseUserScreenState();
}

class _DatabaseUserScreenState extends State<DatabaseUserScreen> {
  List<String> _grants = const [];
  bool _loading = true;
  String? _error;
  String? _busy;
  String? _selected;

  DatabaseService get _service =>
      DatabaseService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final grants = await _service.grants(
        engine: widget.engine,
        user: widget.user,
      );
      if (!mounted) return;
      setState(() {
        _grants = grants;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<bool> _grant(String database) async {
    final state = context.read<AppState>();
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.grantOn', {'db': database}),
      body: L10n.t('db.grantOn', {
        'db': database,
      }),
      confirmLabel: L10n.t('common.yes'),
      destructive: false,
    );
    if (!ok || !mounted) return false;
    setState(() => _busy = 'grant');
    try {
      await _service.grantAll(
        engine: widget.engine,
        user: widget.user,
        database: database,
      );
      await state.audit.log(
        'Database: grant ${widget.user} → $database',
        widget.engine,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return false;
      snack(context, L10n.t('db.granted', {'user': widget.user}));
      await _load();
      return true;
    } catch (e) {
      if (!mounted) return false;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
      return false;
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _revoke(String database) async {
    final state = context.read<AppState>();
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.revoke'),
      body: '$database',
      confirmLabel: L10n.t('db.revoke'),
      destructive: false,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = 'revoke');
    try {
      await _service.revokeAll(
        engine: widget.engine,
        user: widget.user,
        database: database,
      );
      await state.audit.log(
        'Database: revoke ${widget.user} ← $database',
        widget.engine,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('db.revoked', {'user': widget.user}));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _changePassword() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _PasswordDialog(user: widget.user),
    );
    if (password == null || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = 'password');
    try {
      await _service.changePassword(
        engine: widget.engine,
        user: widget.user,
        password: password,
      );
      await state.audit.log(
        'Database: ganti password ${widget.user}',
        widget.engine,
        server: state.serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      snack(context, L10n.t('common.saved'));
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _dropUser() async {
    final state = context.read<AppState>();
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.dropUserTitle'),
      body: L10n.t('db.dropUserBody', {'name': widget.user}),
      confirmLabel: L10n.t('db.dropUser'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = 'drop');
    try {
      await _service.dropUser(engine: widget.engine, user: widget.user);
      await state.audit.log(
        'Database: hapus user ${widget.user}',
        widget.engine,
        server: state.serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      snack(context, L10n.t('db.userDropped', {'name': widget.user}));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected ??
        (widget.databases.isNotEmpty ? widget.databases.first : null);
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('db.grantsTitle', {'user': widget.user})),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          PageHeader(
            eyebrow: widget.engine,
            title: widget.user,
            subtitle: L10n.t('db.grants'),
            icon: Icons.person_rounded,
            accent: Palette.sky,
          ),
          const SizedBox(height: 16),
          if (_loading)
            const SkeletonCard(lines: 4)
          else if (_error != null)
            SoftCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(L10n.t('common.retry')),
                  ),
                ],
              ),
            )
          else
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.t('db.grants'),
                    style: context.theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (_grants.isEmpty)
                    Text(
                      L10n.t('common.empty'),
                      style: context.theme.textTheme.bodySmall,
                    )
                  else
                    for (final grant in _grants)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: SelectableText(
                          grant,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          if (widget.databases.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(title: L10n.t('db.chooseDb')),
            const SizedBox(height: 10),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selected,
                    isExpanded: true,
                    decoration:
                        InputDecoration(labelText: L10n.t('db.chooseDb')),
                    items: [
                      for (final db in widget.databases)
                        DropdownMenuItem(
                          value: db,
                          child: Text(db, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _busy == null
                        ? (value) => setState(() => _selected = value)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _busy != null || selected == null
                              ? null
                              : () => _grant(selected),
                          icon: const Icon(Icons.key_rounded),
                          label: Text(L10n.t('db.grants')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy != null || selected == null
                              ? null
                              : () => _revoke(selected),
                          icon: const Icon(Icons.key_off_rounded),
                          label: Text(L10n.t('db.revoke')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.password_rounded),
                  title: Text(L10n.t('db.password')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _busy == null ? _changePassword : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_remove_rounded,
                      color: Palette.rose),
                  title: Text(
                    L10n.t('db.dropUser'),
                    style: const TextStyle(color: Palette.rose),
                  ),
                  onTap: _busy == null ? _dropUser : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.user});

  final String user;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.text.isEmpty) {
      setState(() => _error = L10n.t('db.passwordRequired'));
      return;
    }
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${L10n.t('db.password')} · ${widget.user}'),
      content: TextField(
        controller: _password,
        obscureText: _obscure,
        autofocus: true,
        decoration: InputDecoration(
          labelText: L10n.t('db.password'),
          errorText: _error,
          suffixIcon: IconButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(
              _obscure
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
            ),
          ),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(L10n.t('common.cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(L10n.t('common.save')),
        ),
      ],
    );
  }
}
