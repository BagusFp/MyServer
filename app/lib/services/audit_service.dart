import 'package:flutter/foundation.dart';

import '../data/ops_models.dart';
import '../data/store.dart';

/// Audit log lokal: mencatat aksi berisiko yang dijalankan dari aplikasi.
/// Tidak ada data yang dikirim ke server; semuanya disimpan di perangkat.
class AuditService extends ChangeNotifier {
  AuditService._();

  static final AuditService instance = AuditService._();

  final AppStore _store = AppStore();
  List<AuditEvent> _events = const [];
  bool _loaded = false;

  List<AuditEvent> get events => List.unmodifiable(_events);

  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    try {
      _events = await _store.loadAudit();
    } catch (_) {
      _events = const [];
    }
    _loaded = true;
    notifyListeners();
  }

  /// Catat satu aksi. [risk] berisi `safe`, `warn`, atau `danger`.
  Future<void> log(
    String action,
    String detail, {
    String? server,
    String risk = 'safe',
  }) async {
    final event = AuditEvent(
      time: DateTime.now(),
      action: action,
      detail: detail,
      server: server,
      risk: risk,
    );
    _events = [event, ..._events].take(500).toList();
    notifyListeners();
    try {
      await _store.saveAudit(_events);
    } catch (_) {}
  }

  /// Pintasan tanpa menunggu, dipakai di alur UI yang tidak async.
  static void record(
    String action,
    String detail, {
    String? server,
    String risk = 'safe',
  }) {
    instance.log(action, detail, server: server, risk: risk);
  }

  Future<void> clear() async {
    _events = const [];
    notifyListeners();
    try {
      await _store.clearAudit();
    } catch (_) {}
  }
}
