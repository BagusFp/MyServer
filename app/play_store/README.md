# ServerSaku – Play Store release kit

## Bundel siap unggah
Jalankan dari root proyek Flutter:

```bash
flutter build appbundle --release
```

Output: `build/app/outputs/bundle/release/app-release.aab`.
APK signed untuk pengujian: `flutter build apk --release`.

Keduanya ditandatangani dengan **upload key** di `android/app/upload-keystore.jks`
(konfigurasi ada di `android/key.properties` dan `android/app/build.gradle.kts`).

> Simpan keystore dan `key.properties` di tempat aman. Jika kunci hilang,
> Anda tidak dapat memperbarui aplikasi di Play Console. Jangan commit kunci
> ke repositori publik; untuk produksi, ganti dengan kunci milik Anda sendiri.

## Isi folder ini
- `store-listing.md` – nama, deskripsi singkat/panjang (ID & EN), kategori, tag.
- `release-notes.txt` – catatan rilis versi 1.2.0.
- `data-safety.md` – deklarasi keamanan data (draft, sesuaikan sebelum submit).
- `privacy-policy.md` – template kebijakan privasi; host di URL publik.
- `assets/icon-512.png` – ikon 512×512.
- `assets/feature-graphic-1024x500.png` – feature graphic 1024×500.
- `assets/screenshots/` – 4 screenshot 1080×2340 dari emulator pengujian.
  Ganti dengan screenshot marketing bersih sebelum rilis (tanpa IP/server uji).

## Checklist Play Console
1. Buat aplikasi dengan package name `id.apps.serversaku`.
2. Ubah app bundle di jalur rilis Internal testing.
3. Isi store listing dari `store-listing.md` + aset grafis.
4. Masukkan URL kebijakan privasi yang sudah di-host.
5. Isi kuesioner Data safety (lihat `data-safety.md`) dan Content rating.
6. Pastikan target API memenuhi persyaratan Play (proyek ini menargetkan API 36).
7. Tambahkan tester internal, jalankan smoke test, lalu promosikan ke produksi.
8. Arsipkan keystore + `__APP_ID__.pepk` jika memakai App Signing by Google Play.

## Catatan teknis
- `minSdk` mengikuti Flutter; `compileSdk` 37, `targetSdk` 36.
- R8/minify dan resource shrinking aktif pada build release.
- `android:allowBackup="false"` mencegah kredensial tercadangkan ke cloud.
- Cleartext traffic diizinkan karena tunnel OpenCode lokal (`127.0.0.1`) dan
  web app yang URL-nya ditentukan pengguna; nyatakan ini di kuesioner Data safety.
