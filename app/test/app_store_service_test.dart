import 'package:flutter_test/flutter_test.dart';
import 'package:serversaku/core/l10n.dart';
import 'package:serversaku/services/app_store_service.dart';
import 'package:serversaku/services/ssh_service.dart';

void main() {
  group('Katalog App Store', () {
    test('semua id unik dan punya sumber pemasangan', () {
      final ids = <String>{};
      for (final app in AppStoreService.catalog) {
        expect(ids.add(app.id), isTrue, reason: 'id duplikat: ${app.id}');
        expect(
          app.isCustom ||
              (app.aptPackage ?? '').trim().isNotEmpty ||
              (app.dnfPackage ?? '').trim().isNotEmpty,
          isTrue,
          reason: '${app.id} tidak punya paket atau installer',
        );
      }
    });

    test('setiap aplikasi punya deskripsi Indonesia dan Inggris', () {
      for (final app in AppStoreService.catalog) {
        expect(app.description.trim(), isNotEmpty, reason: app.id);
        expect(app.descriptionEn.trim(), isNotEmpty, reason: app.id);
      }
    });

    test('semua kategori punya label terjemahan', () {
      for (final category in StoreCategory.values) {
        final label = L10n.t(category.labelKey);
        expect(label, isNot(category.labelKey));
        expect(label.trim(), isNotEmpty);
      }
    });

    test('katalog mencakup kategori web sampai utilitas', () {
      final categories = AppStoreService.catalog
          .map((app) => app.category)
          .toSet();
      expect(categories, containsAll(StoreCategory.values));
    });

    test('aplikasi apt-only tidak tersedia di dnf', () {
      final ufw = AppStoreService.byId('ufw')!;
      expect(ufw.isAvailable('apt'), isTrue);
      expect(ufw.isAvailable('dnf'), isFalse);
      expect(ufw.packageFor('dnf'), '-');
    });

    test('tool custom punya perintah update dan uninstall', () {
      for (final app in AppStoreService.catalog.where((app) => app.isCustom)) {
        expect(app.customUpdate, isNotNull, reason: app.id);
        expect(app.customUninstall, isNotNull, reason: app.id);
      }
    });

    test('konflik nginx dan apache terdeteksi dari status terpasang', () {
      final nginx = AppStoreService.byId('nginx')!;
      final service = AppStoreService(SshService());
      final conflicts = service.conflictsFor(nginx, {'apache': true});
      expect(conflicts.map((app) => app.id), contains('apache'));
      expect(service.conflictsFor(nginx, {'apache': false}), isEmpty);
    });
  });

  group('StoreSnapshot.parseSnapshot', () {
    test('membaca status, versi, dan service', () {
      const output = '''
@@APP nginx
i:1
v:nginx version: nginx/1.24.0
s:1
@@APP ufw
i:0
''';
      final snapshot = AppStoreService.parseSnapshot(output);
      expect(snapshot.installed['nginx'], isTrue);
      expect(snapshot.installed['ufw'], isFalse);
      expect(snapshot.versions['nginx'], contains('1.24.0'));
      expect(snapshot.services['nginx'], isTrue);
      expect(snapshot.services.containsKey('ufw'), isFalse);
    });

    test('mengabaikan versi kosong dan baris tanpa penanda', () {
      const output = '''
@@APP php
i:1
v:
s:0
baris liar
''';
      final snapshot = AppStoreService.parseSnapshot(output);
      expect(snapshot.installed['php'], isTrue);
      expect(snapshot.versions.containsKey('php'), isFalse);
      expect(snapshot.services['php'], isFalse);
    });

    test('memotong versi yang terlalu panjang', () {
      final long = 'x' * 120;
      final cleaned = AppStoreService.cleanVersion(long);
      expect(cleaned.length, lessThanOrEqualTo(70));
      expect(cleaned.endsWith('…'), isTrue);
    });
  });
}
