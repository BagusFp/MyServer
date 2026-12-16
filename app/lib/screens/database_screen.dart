import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/database_service.dart';
import '../state/app_state.dart';
import 'app_store_screen.dart';
import 'database_user_screen.dart';
import 'db_query_screen.dart';

class DatabaseScreen extends StatefulWidget {
  const DatabaseScreen({super.key});

  @override
  State<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends State<DatabaseScreen> {
  DbEngineStatus _engines = const DbEngineStatus();
  String _engine = 'mysql';
  List<DbInfo> _databases = const [];
  List<String> _users = const [];
  bool _loading = true;
  String? _error;
  bool _busy = false;

  DatabaseService get _service => DatabaseService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? engine}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final engines = await _service.detect();
      final chosen = engine ??
          (engines.mysql ? 'mysql' : (engines.postgres ? 'postgres' : 'mysql'));
      if (!engines.any) {
        if (!mounted) return;
        setState(() {
          _engines = engines;
          _engine = chosen;
          _databases = const [];
          _users = const [];
          _loading = false;
        });
        return;
      }
      final databases = chosen == 'mysql'
          ? await _service.mysqlDatabases()
          : await _service.postgresDatabases();
      final users = chosen == 'mysql'
          ? await _service.mysqlUsers()
          : await _service.postgresUsers();
      if (!mounted) return;
      setState(() {
        _engines = engines;
        _engine = chosen;
        _databases = databases;
        _users = users;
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

  Future<VoidCallback> _progress(String message) async {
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
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LinearProgressIndicator(minHeight: 4),
              const SizedBox(height: 14),
              Text(message),
              const SizedBox(height: 6),
              Text(
                L10n.t('store.sudoWait'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
    return close;
  }

  Future<void> _add() async {
    final result = await showModalBottomSheet<(String, String?, String?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddDatabaseSheet(),
    );
    if (result == null || !mounted) return;
    try {
      if (_engine == 'mysql') {
        await _service.createMysqlDatabase(
          name: result.$1,
          user: result.$2,
          password: result.$3,
        );
      } else {
        await _service.createPostgresDatabase(
          name: result.$1,
          user: result.$2,
          password: result.$3,
        );
      }
      if (!mounted) return;
      snack(context, L10n.t('db.created', {'name': result.$1}));
      await _load(engine: _engine);
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _drop(DbInfo db) async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.dropTitle'),
      body: L10n.t('db.dropBody', {'name': db.name}),
      confirmLabel: L10n.t('db.drop'),
    );
    if (!ok || !mounted) return;
    try {
      if (_engine == 'mysql') {
        await _service.dropMysqlDatabase(db.name);
      } else {
        await _service.dropPostgresDatabase(db.name);
      }
      if (!mounted) return;
      snack(context, L10n.t('db.dropped', {'name': db.name}));
      await _load(engine: _engine);
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _export(DbInfo db) async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.exportTitle'),
      body: L10n.t('db.exportBody', {'name': db.name}),
      confirmLabel: L10n.t('db.export'),
      destructive: false,
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = true);
    final close = await _progress(
      L10n.t('db.exporting', {'name': db.name}),
    );
    String? remote;
    try {
      remote = await _service.exportDatabase(engine: _engine, name: db.name);
      final dir = await getApplicationDocumentsDirectory();
      final target = Directory('${dir.path}/serversaku/backups');
      await target.create(recursive: true);
      final stamp = _timestamp();
      final local = '${target.path}/${db.name}-$stamp.sql';
      await state.files.downloadFile(remote, local);
      await _service.removeRemoteFile(remote);
      close();
      await state.audit.log(
        'Database: ekspor ${db.name}',
        local,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('db.exported', {'path': local}));
    } catch (e) {
      close();
      if (remote != null) await _service.removeRemoteFile(remote);
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _timestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  Future<void> _import() async {
    if (!_engines.any) return;
    final target = await showDialog<String>(
      context: context,
      builder: (_) => _ImportTargetDialog(
        title: L10n.t('db.importTitle'),
        initial: _databases.isNotEmpty ? _databases.first.name : '',
      ),
    );
    if (target == null || !mounted) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    final ok = await confirmRisk(
      context,
      title: L10n.t('db.importTitle'),
      body: L10n.t('db.importBody', {'engine': _engine}),
      confirmLabel: L10n.t('db.import'),
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = true);
    final close = await _progress(L10n.t('db.importing'));
    final name = path.split(RegExp(r'[\\/]')).last;
    final remote = '/tmp/$name';
    try {
      await state.files.uploadFile(path, '/tmp');
      await _service.importDatabase(
        engine: _engine,
        remotePath: remote,
        database: target,
      );
      await _service.removeRemoteFile(remote);
      close();
      await state.audit.log(
        'Database: impor $target',
        'file $name',
        server: state.serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      snack(context, L10n.t('db.imported'));
      await _load(engine: _engine);
    } catch (e) {
      close();
      await _service.removeRemoteFile(remote);
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addUser() async {
    final result = await showModalBottomSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddUserSheet(),
    );
    if (result == null || !mounted) return;
    try {
      if (_engine == 'mysql') {
        await _service.createMysqlUser(
          user: result.$1,
          password: result.$2,
        );
      } else {
        await _service.createPostgresUser(
          user: result.$1,
          password: result.$2,
        );
      }
      if (!mounted) return;
      snack(context, L10n.t('db.userCreated', {'name': result.$1}));
      await _load(engine: _engine);
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    }
  }

  Future<void> _manageUser(String user) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DatabaseUserScreen(
          engine: _engine,
          user: user,
          databases: _databases.map((db) => db.name).toList(),
        ),
      ),
    );
    if (!mounted) return;
    await _load(engine: _engine);
  }

  void _openQuery() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DbQueryScreen(
          engine: _engine,
          database: _databases.isNotEmpty ? _databases.first.name : null,
          databases: _databases.map((db) => db.name).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasEngine = _engines.any;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('db.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('db.queryTitle'),
            onPressed: hasEngine && !_busy ? _openQuery : null,
            icon: const Icon(Icons.terminal_rounded),
          ),
          IconButton(
            tooltip: L10n.t('db.import'),
            onPressed: hasEngine && !_busy ? _import : null,
            icon: const Icon(Icons.upload_file_rounded),
          ),
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading || _busy
                ? null
                : () => _load(engine: _engine),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: hasEngine
          ? FloatingActionButton.extended(
              onPressed: _loading || _busy ? null : _add,
              icon: const Icon(Icons.add_rounded),
              label: Text(L10n.t('db.add')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _load(engine: _engine),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
          children: [
            PageHeader(
              eyebrow: 'mysql · postgresql',
              title: L10n.t('db.title'),
              subtitle: L10n.t('db.subtitle'),
              icon: Icons.storage_rounded,
              accent: Palette.sky,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 4)
            else if (!hasEngine)
              SoftCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.storage_rounded,
                        size: 38, color: Palette.sky),
                    const SizedBox(height: 10),
                    Text(
                      L10n.t('db.noneTitle'),
                      style: context.theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      L10n.t('db.noneBody'),
                      textAlign: TextAlign.center,
                      style: context.theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AppStoreScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.storefront_rounded),
                      label: Text(L10n.t('db.openStore')),
                    ),
                  ],
                ),
              )
            else ...[
              if (_engines.mysql && _engines.postgres) ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'mysql',
                      label: Text('MySQL / MariaDB'),
                      icon: Icon(Icons.storage_rounded),
                    ),
                    ButtonSegment(
                      value: 'postgres',
                      label: Text('PostgreSQL'),
                      icon: Icon(Icons.dns_rounded),
                    ),
                  ],
                  selected: {_engine},
                  onSelectionChanged: (selection) =>
                      _load(engine: selection.first),
                ),
                const SizedBox(height: 14),
              ],
              if (_error != null)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => _load(engine: _engine),
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(L10n.t('common.retry')),
                      ),
                    ],
                  ),
                )
              else ...[
                SectionHeader(
                  title: L10n.t('db.databases'),
                  subtitle: L10n.t(
                    'db.count',
                    {'count': '${_databases.length}'},
                  ),
                ),
                const SizedBox(height: 8),
                if (_databases.isEmpty)
                  SoftCard(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        L10n.t('db.empty'),
                        textAlign: TextAlign.center,
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  for (final db in _databases) ...[
                    _DatabaseCard(
                      db: db,
                      busy: _busy,
                      onExport: () => _export(db),
                      onDelete: () => _drop(db),
                    ),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 18),
                SectionHeader(
                  title: L10n.t('db.users'),
                  action: TextButton.icon(
                    onPressed: _busy ? null : _addUser,
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text(L10n.t('db.addUser')),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final user in _users)
                      ActionChip(
                        avatar: const Icon(
                          Icons.person_outline_rounded,
                          size: 16,
                        ),
                        label: Text(user),
                        onPressed: () => _manageUser(user),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (_users.isEmpty)
                      Text(
                        L10n.t('db.noUsers'),
                        style: context.theme.textTheme.bodySmall,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  L10n.t('db.manageUser'),
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: context.textSoft,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DatabaseCard extends StatelessWidget {
  const _DatabaseCard({
    required this.db,
    required this.busy,
    required this.onExport,
    required this.onDelete,
  });

  final DbInfo db;
  final bool busy;
  final VoidCallback onExport;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.table_chart_rounded,
            color: Palette.sky,
            size: 42,
            radius: 14,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(db.name,
                    style: context.theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  L10n.t('db.size',
                      {'size': db.sizeMb.toStringAsFixed(1)}),
                  style: context.theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: L10n.t('db.export'),
            onPressed: busy ? null : onExport,
            icon: const Icon(Icons.download_rounded, size: 20),
          ),
          IconButton(
            tooltip: L10n.t('db.drop'),
            onPressed: busy ? null : onDelete,
            icon: const Icon(Icons.delete_outline_rounded,
                color: Palette.rose, size: 20),
          ),
        ],
      ),
    );
  }
}

class _ImportTargetDialog extends StatefulWidget {
  const _ImportTargetDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_ImportTargetDialog> createState() => _ImportTargetDialogState();
}

class _ImportTargetDialogState extends State<_ImportTargetDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _name.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_]{1,64}$').hasMatch(value)) {
      setState(() => _error = L10n.t('db.nameInvalid'));
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        decoration: InputDecoration(
          labelText: L10n.t('db.name'),
          errorText: _error,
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

class _AddDatabaseSheet extends StatefulWidget {
  const _AddDatabaseSheet();

  @override
  State<_AddDatabaseSheet> createState() => _AddDatabaseSheetState();
}

class _AddDatabaseSheetState extends State<_AddDatabaseSheet> {
  static final _identifier = RegExp(r'^[A-Za-z0-9_]{1,64}$');

  final _name = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _createUser = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final user = _user.text.trim();
    final password = _password.text;
    if (!_identifier.hasMatch(name)) {
      setState(() => _error = L10n.t('db.nameInvalid'));
      return;
    }
    if (_createUser) {
      if (!_identifier.hasMatch(user)) {
        setState(() => _error = L10n.t('db.userInvalid'));
        return;
      }
      if (password.isEmpty) {
        setState(() => _error = L10n.t('db.passwordRequired'));
        return;
      }
    }
    Navigator.of(context).pop(
      (name, _createUser ? user : null, _createUser ? password : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.t('db.addTitle'),
                style: context.theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: L10n.t('db.name'),
                hintText: 'my_database',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _createUser,
              onChanged: (value) => setState(() => _createUser = value),
              title: Text(L10n.t('db.createUser')),
              subtitle: Text(
                L10n.t('db.createUserSub'),
                style: context.theme.textTheme.bodySmall,
              ),
            ),
            if (_createUser) ...[
              TextField(
                controller: _user,
                decoration: InputDecoration(
                  labelText: L10n.t('db.username'),
                  hintText: 'db_user',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: L10n.t('db.password'),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(_obscure
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded),
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(L10n.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddUserSheet extends StatefulWidget {
  const _AddUserSheet();

  @override
  State<_AddUserSheet> createState() => _AddUserSheetState();
}

class _AddUserSheetState extends State<_AddUserSheet> {
  static final _identifier = RegExp(r'^[A-Za-z0-9_]{1,64}$');

  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final user = _user.text.trim();
    final password = _password.text;
    if (!_identifier.hasMatch(user)) {
      setState(() => _error = L10n.t('db.userInvalid'));
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = L10n.t('db.passwordRequired'));
      return;
    }
    Navigator.of(context).pop((user, password));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.t('db.addUserTitle'),
                style: context.theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            TextField(
              controller: _user,
              decoration: InputDecoration(
                labelText: L10n.t('db.username'),
                hintText: 'db_user',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: L10n.t('db.password'),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(color: Palette.rose, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(L10n.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
