import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/database_service.dart';
import '../state/app_state.dart';

class DbQueryScreen extends StatefulWidget {
  const DbQueryScreen({
    super.key,
    required this.engine,
    this.database,
    this.databases = const [],
  });

  final String engine;
  final String? database;
  final List<String> databases;

  @override
  State<DbQueryScreen> createState() => _DbQueryScreenState();
}

class _DbQueryScreenState extends State<DbQueryScreen> {
  late final TextEditingController _sql = TextEditingController(
    text: 'SELECT 1;',
  );
  late String? _database = widget.database;
  DbQueryResult? _result;
  bool _running = false;
  String? _error;

  DatabaseService get _service =>
      DatabaseService(context.read<AppState>().ssh);

  @override
  void dispose() {
    _sql.dispose();
    super.dispose();
  }

  static bool _isReadOnly(String sql) {
    final first = sql
        .trimLeft()
        .replaceFirst(RegExp(r'^\(+'), '')
        .split(RegExp(r'\s+'))
        .first
        .toUpperCase();
    return const {
      'SELECT',
      'SHOW',
      'DESCRIBE',
      'DESC',
      'EXPLAIN',
      'TABLE',
      'VALUES',
    }.contains(first);
  }

  Future<void> _run() async {
    final sql = _sql.text.trim();
    if (sql.isEmpty) return;
    if (!_isReadOnly(sql)) {
      final ok = await confirmRisk(
        context,
        title: L10n.t('db.queryRun'),
        body: L10n.t('db.queryRisk'),
        confirmLabel: L10n.t('db.queryRun'),
      );
      if (!ok || !mounted) return;
    }
    final state = context.read<AppState>();
    setState(() {
      _running = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await _service.runQuery(
        engine: widget.engine,
        sql: sql,
        database: _database,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _running = false;
      });
      await state.audit.log(
        'Database: query ${widget.engine}',
        sql,
        server: state.serverKey,
        risk: _isReadOnly(sql) ? 'safe' : 'danger',
      );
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
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('db.queryTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          if (widget.databases.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: _database,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: L10n.t('db.chooseDb'),
              ),
              items: [
                for (final db in widget.databases)
                  DropdownMenuItem(
                    value: db,
                    child: Text(db, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _running
                  ? null
                  : (value) => setState(() => _database = value),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _sql,
            minLines: 8,
            maxLines: 16,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              hintText: L10n.t('db.queryHint'),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _running ? null : _run,
            icon: _running
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(L10n.t('db.queryRun')),
          ),
          const SizedBox(height: 18),
          if (_error != null)
            SoftCard(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _error!,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Palette.rose,
                ),
              ),
            )
          else if (result != null) ...[
            if (result.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Text(L10n.t('db.queryEmpty')),
              )
            else if (result.columns.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  result.message,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
              )
            else
              SoftCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      L10n.t('db.queryRows', {'count': '${result.rows.length}'}),
                      style: context.theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 36,
                        dataRowMinHeight: 32,
                        dataRowMaxHeight: 44,
                        columnSpacing: 18,
                        columns: [
                          for (final column in result.columns)
                            DataColumn(
                              label: Text(
                                column,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                        rows: [
                          for (final row in result.rows.take(200))
                            DataRow(
                              cells: [
                                for (var i = 0; i < result.columns.length; i++)
                                  DataCell(
                                    Text(
                                      i < row.length ? row[i] : '',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    if (result.rows.length > 200) ...[
                      const SizedBox(height: 6),
                      Text(
                        '200 / ${result.rows.length}',
                        style: context.theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
