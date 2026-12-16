import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/services/disk_rescue_service.dart';

void main() {
  group('parseDf', () {
    test('membaca kapasitas root', () {
      const output = '''
Filesystem     1024-blocks     Used Available Capacity Mounted on
/dev/vda1        41152736 26738688  14414048      65% /
''';
      final space = DiskRescueService.parseDf(output);
      expect(space, isNotNull);
      expect(space!.totalKb, 41152736);
      expect(space.usedKb, 26738688);
      expect(space.availableKb, 14414048);
      expect(space.percent, closeTo(64.97, 0.1));
    });

    test('mengembalikan null untuk output kosong', () {
      expect(DiskRescueService.parseDf(''), isNull);
      expect(DiskRescueService.parseDf('bukan df'), isNull);
    });
  });

  group('parseHumanBytes', () {
    test('membaca satuan umum', () {
      expect(DiskRescueService.parseHumanBytes('0'), 0);
      expect(DiskRescueService.parseHumanBytes('512 B'), 512);
      expect(DiskRescueService.parseHumanBytes('1.5 KB'), 1536);
      expect(DiskRescueService.parseHumanBytes('2M'), 2 * 1024 * 1024);
      expect(
        DiskRescueService.parseHumanBytes('1.2GiB'),
        (1.2 * 1024 * 1024 * 1024).round(),
      );
    });

    test('membaca kalimat journalctl', () {
      expect(
        DiskRescueService.parseHumanBytes(
          'Archived and active journals take up 512.0M in the file system.',
        ),
        512 * 1024 * 1024,
      );
    });
  });

  group('formatBytes', () {
    test('format manusiawi', () {
      expect(DiskRescueService.formatBytes(0), '0 B');
      expect(DiskRescueService.formatBytes(1024), '1.00 KB');
      expect(DiskRescueService.formatBytes(1024 * 1024), '1.00 MB');
      expect(DiskRescueService.formatBytes(5 * 1024 * 1024 * 1024), '5.00 GB');
    });
  });

  group('parse output pemindaian', () {
    test('parseDuKb mengambil angka pertama', () {
      expect(
        DiskRescueService.parseDuKb('123\t/var/cache/apt/archives'),
        123 * 1024,
      );
      expect(
        DiskRescueService.parseDuKb(
          'du: cannot read directory: Permission denied\n48\t/var/cache/apt/archives',
        ),
        48 * 1024,
      );
      expect(DiskRescueService.parseDuKb(''), 0);
    });

    test('parseFindBytes menjumlahkan output integer', () {
      expect(DiskRescueService.parseFindBytes('1048576\n'), 1024 * 1024);
      expect(DiskRescueService.parseFindBytes('bukan angka'), 0);
    });

    test('parseDockerReclaimable menjumlahkan image dan build cache', () {
      const output = '''
Images|1.2GB (50%)
Containers|0B (0%)
Local Volumes|0B (0%)
Build Cache|300MB
''';
      expect(
        DiskRescueService.parseDockerReclaimable(output),
        (1.2 * 1024 * 1024 * 1024).round() + 300 * 1024 * 1024,
      );
    });

    test('parseLargeFiles membaca ukuran dan path', () {
      const output =
          '524288000\t/var/log/big.log\n'
          '209715200\t/home/user/video.mp4\n'
          'baris rusak\n';
      final files = DiskRescueService.parseLargeFiles(output);
      expect(files, hasLength(2));
      expect(files.first.bytes, 524288000);
      expect(files.first.path, '/var/log/big.log');
      expect(files.last.path, '/home/user/video.mp4');
    });
  });
}
