import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/data/models.dart';
import 'package:serversaku/screens/alert_actions.dart';

AlertItem _item(String kind, {String? unit}) => AlertItem(
  title: 'Judul',
  body: 'Isi',
  time: DateTime(2026, 12, 9, 10),
  kind: kind,
  unit: unit,
);

void main() {
  group('Aksi alert', () {
    test('alert layanan punya restart, log, snooze, dan mute', () {
      final ids = alertActionsFor(
        _item('service', unit: 'nginx'),
      ).map((action) => action.id).toSet();
      expect(ids, containsAll(['restart', 'logs', 'snooze', 'mute']));
      expect(
        alertActionsFor(
          _item('service', unit: 'nginx'),
        ).firstWhere((action) => action.id == 'restart').destructive,
        isTrue,
      );
    });

    test('alert disk mengarah ke Disk Rescue', () {
      final ids = alertActionsFor(
        _item('disk'),
      ).map((action) => action.id).toList();
      expect(ids, ['diskRescue', 'snooze']);
    });

    test('alert SSL dan metrik punya snooze', () {
      for (final kind in ['ssl', 'cpu', 'memory']) {
        final ids = alertActionsFor(_item(kind)).map((action) => action.id);
        expect(ids, contains('snooze'), reason: kind);
      }
      expect(
        alertActionsFor(_item('ssl')).map((action) => action.id),
        contains('ssl'),
      );
    });

    test('alert umum hanya membuka aplikasi', () {
      expect(alertActionsFor(_item('general')).map((action) => action.id), [
        'open',
      ]);
    });
  });

  group('Serialisasi AlertItem', () {
    test('kind dan unit bertahan setelah JSON', () {
      final item = _item('service', unit: 'nginx');
      final decoded = AlertItem.fromJson(item.toJson());
      expect(decoded.kind, 'service');
      expect(decoded.unit, 'nginx');
      expect(decoded.title, item.title);
    });

    test('riwayat lama tanpa kind dianggap general', () {
      final decoded = AlertItem.fromJson({
        'title': 'Lama',
        'body': 'Isi',
        'time': '2026-01-01T00:00:00.000',
      });
      expect(decoded.kind, 'general');
      expect(decoded.unit, isNull);
    });
  });
}
