import 'dart:convert';

import 'ssh_service.dart';

class DbInfo {
  final String name;
  final double sizeMb;

  const DbInfo({required this.name, this.sizeMb = 0});
}

class DbEngineStatus {
  final bool mysql;
  final bool postgres;

  const DbEngineStatus({this.mysql = false, this.postgres = false});

  bool get any => mysql || postgres;
}

class DbQueryResult {
  final List<String> columns;
  final List<List<String>> rows;
  final String message;

  const DbQueryResult({
    this.columns = const [],
    this.rows = const [],
    this.message = '',
  });

  bool get isEmpty => columns.isEmpty && rows.isEmpty;

  static DbQueryResult parse(String output) {
    final lines = output
        .split('\n')
        .map((line) => line.replaceAll('\r', ''))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return const DbQueryResult();
    final first = lines.first;
    if (!first.contains('\t')) {
      return DbQueryResult(message: lines.join('\n'));
    }
    final columns = first.split('\t');
    final rows = <List<String>>[];
    for (final line in lines.skip(1)) {
      rows.add(line.split('\t'));
    }
    return DbQueryResult(columns: columns, rows: rows);
  }
}

/// Kelola database MySQL/MariaDB dan PostgreSQL lewat SSH + sudo.
class DatabaseService {
  final SshService ssh;
  DatabaseService(this.ssh);

  String _mysqlClient = 'mysql';

  static final _identifier = RegExp(r'^[A-Za-z0-9_]{1,64}$');

  Future<DbEngineStatus> detect() async {
    final out = await ssh.run(
      'command -v mysql >/dev/null 2>&1 && echo mysql; '
      'command -v mariadb >/dev/null 2>&1 && echo mariadb; '
      'command -v psql >/dev/null 2>&1 && echo psql; true',
    );
    final lines = out
        .split(RegExp(r'\s+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toSet();
    if (lines.contains('mysql')) {
      _mysqlClient = 'mysql';
    } else if (lines.contains('mariadb')) {
      _mysqlClient = 'mariadb';
    }
    return DbEngineStatus(
      mysql: lines.contains('mysql') || lines.contains('mariadb'),
      postgres: lines.contains('psql'),
    );
  }

  // ── MySQL / MariaDB ──────────────────────────────────────────────────────

  Future<List<DbInfo>> mysqlDatabases() async {
    final out = await _mysql(
      'SELECT table_schema, '
      'COALESCE(ROUND(SUM(data_length + index_length) / 1048576, 1), 0) '
      "FROM information_schema.tables WHERE table_schema NOT IN "
      "('information_schema','performance_schema','mysql','sys') "
      'GROUP BY table_schema ORDER BY table_schema',
    );
    return _parseSized(out);
  }

  Future<List<String>> mysqlUsers() async {
    final out = await _mysql(
      'SELECT user FROM mysql.user '
      "WHERE user NOT LIKE 'mysql.%' GROUP BY user ORDER BY user",
    );
    _throwIfError(out);
    return out
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<void> createMysqlDatabase({
    required String name,
    String? user,
    String? password,
  }) async {
    final db = _checkIdentifier(name, 'Nama database');
    final statements = <String>[
      'CREATE DATABASE `$db` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci',
    ];
    if (user != null && user.trim().isNotEmpty) {
      final account = _checkIdentifier(user, 'Username');
      final secret = _escapeMysqlPassword(password ?? '');
      statements.add(
        "CREATE USER IF NOT EXISTS '$account'@'localhost' IDENTIFIED BY '$secret'",
      );
      statements.add(
        "GRANT ALL PRIVILEGES ON `$db`.* TO '$account'@'localhost'",
      );
      statements.add('FLUSH PRIVILEGES');
    }
    final out = await _mysql('${statements.join('; ')};');
    _throwIfError(out);
  }

  Future<void> dropMysqlDatabase(String name) async {
    final db = _checkIdentifier(name, 'Nama database');
    final out = await _mysql('DROP DATABASE `$db`;');
    _throwIfError(out);
  }

  Future<String> _mysql(String sql) async {
    final out = await ssh.runSudo(
      '$_mysqlClient -N -B -e ${SshService.quote(sql)}',
    );
    return out;
  }

  // ── PostgreSQL ───────────────────────────────────────────────────────────

  Future<List<DbInfo>> postgresDatabases() async {
    final out = await _psql(
      'SELECT datname, pg_database_size(datname) FROM pg_database '
      "WHERE datistemplate = false AND datname NOT IN ('postgres') "
      'ORDER BY datname',
    );
    final result = <DbInfo>[];
    for (final raw in out.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final parts = line.split('|');
      if (parts.length < 2) continue;
      final bytes = int.tryParse(parts[1].trim()) ?? 0;
      result.add(DbInfo(
        name: parts[0].trim(),
        sizeMb: bytes / 1048576,
      ));
    }
    return result;
  }

  Future<List<String>> postgresUsers() async {
    final out = await _psql(
      'SELECT rolname FROM pg_roles '
      "WHERE rolcanlogin AND rolname NOT LIKE 'pg\\_%' ORDER BY rolname",
    );
    return out
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<void> createPostgresDatabase({
    required String name,
    String? user,
    String? password,
  }) async {
    final db = _checkIdentifier(name, 'Nama database');
    final statements = <String>[];
    if (user != null && user.trim().isNotEmpty) {
      final account = _checkIdentifier(user, 'Username');
      final secret = _escapePostgresPassword(password ?? '');
      statements.add('CREATE USER "$account" WITH PASSWORD \'$secret\'');
      statements.add('CREATE DATABASE "$db" OWNER "$account"');
    } else {
      statements.add('CREATE DATABASE "$db"');
    }
    final out = await _psql('${statements.join('; ')};');
    _throwIfError(out);
  }

  Future<void> dropPostgresDatabase(String name) async {
    final db = _checkIdentifier(name, 'Nama database');
    final out = await _psql('DROP DATABASE "$db";');
    _throwIfError(out);
  }

  Future<String> _psql(String sql) =>
      ssh.runSudo('sudo -u postgres psql -tA -c ${SshService.quote(sql)}');

  // ── Query, dump, user & privilege ────────────────────────────────────────

  /// Jalankan SQL bebas dan kembalikan tabel hasil (header + baris).
  Future<DbQueryResult> runQuery({
    required String engine,
    required String sql,
    String? database,
  }) async {
    final text = sql.trim();
    if (text.isEmpty) throw StateError('Query kosong.');
    final encoded = base64.encode(utf8.encode(text));
    final String out;
    if (engine == 'mysql') {
      final db = database == null || database.trim().isEmpty
          ? ''
          : '-D ${SshService.quote(database.trim())}';
      out = await ssh.runSudo(
        "printf %s '$encoded' | base64 -d | $_mysqlClient -B $db 2>&1",
        timeout: const Duration(seconds: 90),
      );
    } else {
      final db = database == null || database.trim().isEmpty
          ? ''
          : '-d ${SshService.quote(database.trim())}';
      out = await ssh.runSudo(
        "printf %s '$encoded' | base64 -d | "
        "sudo -u postgres psql -A -F \$'\\t' -P footer=off $db 2>&1",
        timeout: const Duration(seconds: 90),
      );
    }
    _throwIfError(out);
    return DbQueryResult.parse(out);
  }

  /// Buat dump SQL di server dan kembalikan path remote-nya.
  Future<String> exportDatabase({
    required String engine,
    required String name,
  }) async {
    final db = _checkIdentifier(name, 'Nama database');
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-');
    final path = '/tmp/serversaku-$db-$stamp.sql';
    final errFile = '/tmp/servaku-dump.err';
    final command = engine == 'mysql'
        ? '$_mysqlClient --single-transaction --quick --routines --triggers '
            '--no-tablespaces ${SshService.quote(db)} > ${SshService.quote(path)}'
        : 'sudo -u postgres pg_dump --no-owner --no-privileges '
            '${SshService.quote(db)} > ${SshService.quote(path)}';
    final out = await ssh.runSudo(
      '$command 2>${SshService.quote(errFile)}; '
      'code=\$?; cat ${SshService.quote(errFile)} 2>/dev/null; '
      'rm -f ${SshService.quote(errFile)}; echo "__SAKU_EXIT__\$code"',
      timeout: const Duration(minutes: 10),
    );
    if (!out.contains('__SAKU_EXIT__0')) {
      await ssh.runSudo('rm -f ${SshService.quote(path)}').catchError(
            (_) => '',
          );
      throw StateError(_tail(out));
    }
    await ssh.runSudo('chmod 644 ${SshService.quote(path)}');
    return path;
  }

  /// Impor file SQL yang sudah diunggah ke server.
  Future<void> importDatabase({
    required String engine,
    required String remotePath,
    String? database,
  }) async {
    final path = SshService.quote(remotePath);
    final String command;
    if (engine == 'mysql') {
      final db = database == null || database.trim().isEmpty
          ? ''
          : _checkIdentifier(database, 'Nama database');
      command = '$_mysqlClient ${db.isEmpty ? '' : SshService.quote(db)} < $path';
    } else {
      final db = database == null || database.trim().isEmpty
          ? ''
          : _checkIdentifier(database, 'Nama database');
      command = 'sudo -u postgres psql -v ON_ERROR_STOP=1 '
          '${db.isEmpty ? '' : '-d ${SshService.quote(db)}'} -f $path';
    }
    final out = await ssh.runSudo(
      '$command 2>&1; echo "__SAKU_EXIT__\$?"',
      timeout: const Duration(minutes: 15),
    );
    if (!out.contains('__SAKU_EXIT__0')) {
      throw StateError(_tail(out));
    }
  }

  Future<void> removeRemoteFile(String path) async {
    await ssh.runSudo('rm -f ${SshService.quote(path)}').catchError(
          (_) => '',
        );
  }

  /// Daftar hak akses user (baris teks siap tampil).
  Future<List<String>> grants({
    required String engine,
    required String user,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    if (engine == 'mysql') {
      final hostsOut = await _mysql(
        "SELECT host FROM mysql.user WHERE user = "
        "'${_escapeMysqlPassword(account)}' GROUP BY host",
      );
      final hosts = hostsOut
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      if (hosts.isEmpty) hosts.add('localhost');
      final result = <String>[];
      for (final host in hosts) {
        final out = await _mysql(
          "SHOW GRANTS FOR '${_escapeMysqlPassword(account)}'@"
          "'${_escapeMysqlPassword(host)}'",
        );
        _throwIfError(out);
        result.addAll(out
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty));
      }
      return result;
    }
    final out = await ssh.runSudo(
      'sudo -u postgres psql -c ${SshService.quote('\\du $account')}',
    );
    _throwIfError(out);
    return out
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<void> grantAll({
    required String engine,
    required String user,
    required String database,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    final db = _checkIdentifier(database, 'Nama database');
    if (engine == 'mysql') {
      final secret = _escapeMysqlPassword(account);
      final out = await _mysql(
        "CREATE USER IF NOT EXISTS '$secret'@'localhost'; "
        'GRANT ALL PRIVILEGES ON `$db`.* TO '
        "'$secret'@'localhost'; FLUSH PRIVILEGES;",
      );
      _throwIfError(out);
    } else {
      final out = await _psql(
        'GRANT ALL PRIVILEGES ON DATABASE "$db" TO "$account";',
      );
      _throwIfError(out);
      final schema = await _psqlOn(
        db,
        'GRANT ALL ON SCHEMA public TO "$account"; '
        'GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO "$account"; '
        'GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO "$account";',
      );
      _throwIfError(schema);
    }
  }

  Future<void> revokeAll({
    required String engine,
    required String user,
    required String database,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    final db = _checkIdentifier(database, 'Nama database');
    if (engine == 'mysql') {
      final out = await _mysql(
        'REVOKE ALL PRIVILEGES ON `$db`.* FROM '
        "'${_escapeMysqlPassword(account)}'@'localhost'; FLUSH PRIVILEGES;",
      );
      _throwIfError(out);
    } else {
      final out = await _psql(
        'REVOKE ALL PRIVILEGES ON DATABASE "$db" FROM "$account";',
      );
      _throwIfError(out);
      final schema = await _psqlOn(
        db,
        'REVOKE ALL ON SCHEMA public FROM "$account"; '
        'REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM "$account"; '
        'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM "$account";',
      );
      _throwIfError(schema);
    }
  }

  Future<void> createMysqlUser({
    required String user,
    required String password,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    final secret = _escapeMysqlPassword(password);
    final out = await _mysql(
      "CREATE USER IF NOT EXISTS '$account'@'localhost' "
      "IDENTIFIED BY '$secret'; FLUSH PRIVILEGES;",
    );
    _throwIfError(out);
  }

  Future<void> createPostgresUser({
    required String user,
    required String password,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    final secret = _escapePostgresPassword(password);
    final out = await _psql(
      'CREATE USER "$account" WITH PASSWORD \'$secret\';',
    );
    _throwIfError(out);
  }

  Future<void> dropUser({
    required String engine,
    required String user,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    if (engine == 'mysql') {
      final hostsOut = await _mysql(
        "SELECT host FROM mysql.user WHERE user = "
        "'${_escapeMysqlPassword(account)}' GROUP BY host",
      );
      final hosts = hostsOut
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      if (hosts.isEmpty) hosts.add('localhost');
      final statements = [
        for (final host in hosts)
          "DROP USER IF EXISTS '$account'@'${_escapeMysqlPassword(host)}'",
        'FLUSH PRIVILEGES',
      ];
      final out = await _mysql('${statements.join('; ')};');
      _throwIfError(out);
    } else {
      final out = await _psql('DROP USER IF EXISTS "$account";');
      _throwIfError(out);
    }
  }

  Future<void> changePassword({
    required String engine,
    required String user,
    required String password,
  }) async {
    final account = _checkIdentifier(user, 'Username');
    if (engine == 'mysql') {
      final secret = _escapeMysqlPassword(password);
      final out = await _mysql(
        "ALTER USER '$account'@'localhost' IDENTIFIED BY '$secret'; "
        'FLUSH PRIVILEGES;',
      );
      _throwIfError(out);
    } else {
      final secret = _escapePostgresPassword(password);
      final out = await _psql(
        'ALTER USER "$account" WITH PASSWORD \'$secret\';',
      );
      _throwIfError(out);
    }
  }

  Future<String> _psqlOn(String database, String sql) => ssh.runSudo(
        'sudo -u postgres psql -d ${SshService.quote(database)} '
        '-c ${SshService.quote(sql)}',
      );

  static String _tail(String output) {
    final lines = output
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return 'Tidak ada output.';
    return lines.length <= 8
        ? lines.join('\n')
        : lines.sublist(lines.length - 8).join('\n');
  }

  // ── parsing & validasi ───────────────────────────────────────────────────

  static List<DbInfo> _parseSized(String out) {
    _throwIfError(out);
    final result = <DbInfo>[];
    for (final raw in out.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final parts = line.split('\t');
      if (parts.length < 2) continue;
      result.add(DbInfo(
        name: parts[0].trim(),
        sizeMb: double.tryParse(parts[1].trim()) ?? 0,
      ));
    }
    return result;
  }

  static void _throwIfError(String out) {
    final match = RegExp(r'(ERROR \d+[^\n]*|psql: error:[^\n]*)',
            caseSensitive: false)
        .firstMatch(out);
    if (match != null) throw StateError(match.group(1)!.trim());
  }

  static String _checkIdentifier(String value, String label) {
    final text = value.trim();
    if (!_identifier.hasMatch(text)) {
      throw StateError(
        '$label hanya boleh huruf, angka, dan underscore (maks. 64).',
      );
    }
    return text;
  }

  static String _escapeMysqlPassword(String value) {
    if (value.contains('\n') || value.contains('\r')) {
      throw StateError('Password tidak boleh berisi baris baru.');
    }
    return value.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
  }

  static String _escapePostgresPassword(String value) {
    if (value.contains('\n') || value.contains('\r')) {
      throw StateError('Password tidak boleh berisi baris baru.');
    }
    return value.replaceAll("'", "''");
  }
}
