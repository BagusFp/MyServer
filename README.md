<div align="center">
  <img src="./docs/banner-liquid-glass.svg" alt="MyServer Liquid Glass Banner" width="100%" />

  <br />
  <br />

  ![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)
  ![Dart](https://img.shields.io/badge/Dart-3.9+-0175C2?style=for-the-badge&logo=dart&logoColor=white)
  ![Android](https://img.shields.io/badge/Android-API%2024+-3DDC84?style=for-the-badge&logo=android&logoColor=black)
  ![Tailscale](https://img.shields.io/badge/Tailscale-Serve%20Ready-7C3AED?style=for-the-badge&logo=tailscale&logoColor=white)
</div>

---

**MyServer** adalah aplikasi Android berbasis Flutter untuk mengelola VPS dan homelab Linux langsung dari HP melalui **SSH/SFTP** dan **Tailscale**, dirancang ringan dengan navigasi **Liquid Glass** interaktif.

## Fitur Utama

| Kategori | Kemampuan |
| --- | --- |
| **Dashboard & Monitoring** | Metrik real-time CPU, Memori, Penyimpanan, Uptime ringkas, dan ringkasan monitor **Uptime Kuma** langsung di layar utama. |
| **Web Apps & Tailscale Serve** | Deteksi otomatis URL HTTPS `tailscale serve status --json` (Nextcloud, Uptime Kuma, 9Router, dll.), dibuka cepat via **Chrome Custom Tabs**, dengan fallback **SSH Tunnel** otomatis. |
| **Liquid Glass Navigation** | Bar navigasi 4 tab (`Dashboard`, `Web`, `File`, `AI`) bergaya frosted glass transparan dengan lensa interaktif (ketuk & geser dengan fisika pegas). |
| **File Manager (SFTP)** | Mode Grid & List, upload/download banyak file, antrean transfer, editor teks, arsip (`tar`/`zip`), chmod/chown, dan pencarian remote. |
| **Ops & Maintenance** | Kontrol service `systemd`, **Disk Rescue**, **Playbooks** otomatis dengan dry-run & exit-code check, **Nginx Sites**, **Database Manager** (MariaDB/PostgreSQL), **Docker**, **Cron**, **Log Viewer**, dan **Terminal SSH**. |
| **Hermes AI Agent** | Chat AI streaming langsung lewat SSH dengan riwayat percakapan tersimpan per server. |

## Keamanan & Privasi

- Kredensial SSH & kunci privat disimpan terenkripsi di **Android Keystore** (`flutter_secure_storage`).
- Mendukung autentikasi **SSH Key** maupun **Password**, verifikasi host fingerprint, **PIN Lock**, dan audit log lokal.
- **100% lokal & langsung ke server kamu** — tanpa server perantara, tanpa telemetri, tanpa cek update eksternal.

## Struktur Proyek

```text
Myserver/
├── docs/
│   └── banner-liquid-glass.svg
└── app/
    ├── android/          # Konfigurasi Android, Widget, Quick Settings Tile, Foreground Service
    ├── assets/           # Ikon, gambar, dan xterm.js untuk Terminal SSH
    ├── lib/
    │   ├── core/         # Tema, Liquid Glass AppDock, lokalisasi (ID/EN), widget dasar
    │   ├── data/         # Model data & penyimpanan lokal
    │   ├── screens/      # Halaman UI (Dashboard, Web Apps, File, AI, Ops, Settings)
    │   ├── services/     # SSH/SFTP, Discovery, Uptime Kuma, Disk Rescue, Playbook, Hermes
    │   └── state/        # State management (Provider)
    └── test/             # Unit test Flutter
```

## Menjalankan & Build

Pastikan **Flutter SDK** (`Dart >= 3.9`) dan **Android SDK** sudah terpasang.

```bash
cd app

# Install dependency
flutter pub get

# Jalankan unit test
flutter test

# Jalankan di HP Android (mode release agar performa maksimal)
flutter run --release

# Build APK release
flutter build apk --release
```

## Tips Jaringan Tailscale

- Gunakan alamat IP Tailscale (`100.x.y.z`) atau MagicDNS (`host.tailnet.ts.net`) untuk koneksi SSH.
- Untuk membuka Web Apps HTTPS Tailscale Serve via **Chrome Custom Tabs**, pastikan **MagicDNS** aktif di Tailscale Android dan **Private DNS** Android disetel ke *Off* / *Automatic*.

