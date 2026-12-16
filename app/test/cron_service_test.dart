import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/services/cron_service.dart';

void main() {
  group('CronService.parse', () {
    test('membaca 5 kolom cron', () {
      final parsed = CronService.parse('*/5 * * * * /usr/bin/backup.sh');
      expect(parsed, isNotNull);
      expect(parsed!.$1, '*/5 * * * *');
      expect(parsed.$2, '/usr/bin/backup.sh');
    });

    test('membaca jadwal khusus @reboot', () {
      final parsed = CronService.parse('@reboot /opt/app/start.sh --daemon');
      expect(parsed, isNotNull);
      expect(parsed!.$1, '@reboot');
      expect(parsed.$2, '/opt/app/start.sh --daemon');
    });

    test('menolak baris komentar dan baris tidak lengkap', () {
      expect(CronService.parse('# komentar biasa'), isNull);
      expect(CronService.parse('*/5 * * *'), isNull);
      expect(CronService.parse(''), isNull);
    });
  });

  group('CronService.isValidExpression', () {
    test('menerima lima kolom dan jadwal khusus', () {
      expect(CronService.isValidExpression('*/10 2 * * *'), isTrue);
      expect(CronService.isValidExpression('0 3 * * 1'), isTrue);
      expect(CronService.isValidExpression('@daily'), isTrue);
      expect(CronService.isValidExpression('@reboot'), isTrue);
    });

    test('menolak ekspresi berbahaya atau tidak valid', () {
      expect(CronService.isValidExpression(''), isFalse);
      expect(CronService.isValidExpression('* * * *'), isFalse);
      expect(CronService.isValidExpression('* * * * *; rm -rf /'), isFalse);
      expect(CronService.isValidExpression('@sometimes'), isFalse);
      expect(CronService.isValidExpression('1..5 * * * *'), isFalse);
    });
  });
}
