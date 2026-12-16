# ServerSaku ☕🖥️

Aplikasi Flutter (Android) untuk mengelola VPS dari HP. Terinspirasi gaya visual
[meowslim.id](https://www.meowslim.id/): cream hangat, aksen tangerine, kartu
membulat, grid halus, dan mode gelap.

## Fitur

- **Login SSH + host key pinning** — kredensial di Android Keystore, sidik jari
  SSH disetujui sekali lalu di-pin.
- **Deteksi otomatis per VPS** — setiap kali login ke VPS baru, aplikasi
  memindai systemd, port yang Listening, proses, dan konfigurasi Nginx lalu
  menyusun daftar layanan & web app sendiri. Konfigurasi disimpan **per server**,
  jadi VPS lain tidak memakai daftar VPS sebelumnya. Tombol *Deteksi ulang*
  ada di Setelan.
- **Dashboard** — hostname, IP, OS, uptime, load, CPU, memori, disk, aksi
  restart & backup database.
- **Layanan** — start/stop/restart (systemd **atau** proses non-systemd seperti
  OpenCode) + log.
- **Web Apps** — WebView + tunnel SSH otomatis untuk port lokal VPS.
- **Server Tools** — hub operasional baru: log viewer (systemd/file kustom,
  filter level, live tail, export), panel Docker (container, image, compose,
  stats, shell), dan process manager (cari, sortir, auto-refresh, SIGTERM/SIGKILL
  dengan proteksi PID kritis).
- **Playbooks / runbook** — jalankan beberapa langkah sekaligus: perintah shell,
  restart layanan, cek exit code, tunggu, dan minta persetujuan. Ada template
  cek kesehatan, reload Nginx, bersihkan disk, dan deploy Laravel; bisa
  diduplikasi, diberi variabel, dipratinjau, dan berhenti otomatis saat gagal.
  Setiap eksekusi masuk audit log.
- **Disk Rescue** — pindai pemakaian root, journal, cache APT/DNF, Docker,
  log lama, file temp, trash, dan file besar. Setiap kandidat punya estimasi
  ruang kembali, pratinjau perintah, konfirmasi PIN, dan hasil before/after.
  Tidak ada penghapusan otomatis tanpa persetujuan.
- **Alert yang bisa ditindak** — notifikasi layanan mati punya tombol Restart,
  Lihat log, dan Snooze; alert disk membuka Disk Rescue. Riwayat notifikasi
  menyediakan aksi cepat, snooze per jenis alert, dan bisukan layanan. Restart
  dan aksi destruktif meminta PIN bila diaktifkan.
- **Cron scheduler** — lihat, tambah, aktif/nonaktifkan, dan hapus cron job
  crontab user SSH dengan preset jadwal atau ekspresi kustom.
- **App Store 2.0** — 33 paket server dalam 9 kategori (web, database,
  runtime, DevOps, keamanan, monitoring, backup, jaringan, utilitas). Cari,
  filter terpasang/update, lihat versi terpasang & status service, detail
  aplikasi + dokumentasi, segarkan indeks repo, update tool custom (WP-CLI,
  Composer), serta copot dengan opsi hapus konfigurasi. Mendukung apt dan dnf
  dengan pengecekan konflik (Nginx vs Apache) dan post-install service enable.
- **Kelola aplikasi (App Control Center)** — setiap aplikasi terpasang punya
  tombol **Kelola**: status service systemd (PID, memori, uptime), start/stop/
  restart/reload/autostart, log journalctl, daftar port & listener, info runtime,
  aksi cepat per aplikasi (tes Nginx, ping MySQL/Redis, status jail Fail2ban,
  scan ClamAV, health disk SMART, status WireGuard, analitik trafik Nginx),
  preset Terminal sekali ketuk, dan Web UI lokal (phpMyAdmin, Cockpit) lewat
  tunnel SSH tanpa membuka port ke internet.
- **Hermes Agent** — agen NousResearch sebagai pilihan kedua di samping
  OpenCode. Tombol AI membuka popup pilih agen; Hermes bisa dipasang otomatis
  dari Setelan → AI Agents, diatur model/provider/API key-nya, dijalankan
  doctor, dan diajak chat streaming dengan resume sesi. API key disimpan di
  `~/.hermes/.env` (600), mode `--yolo` tetap opt-in dengan konfirmasi.
- **Backup Center** — backup terenkripsi restic (repo lokal atau remote
  rclone), snapshot + restore, retensi 7/4/6, jadwal cron harian, dan log
  backup. Password repo disimpan di Keystore + `/etc/serversaku/restic.env`
  (600).
- **SSL Otomatis** — daftar domain Nginx, terbitkan Let's Encrypt via Certbot
  dengan redirect HTTPS, uji & jalankan renew, dan status certbot.timer.
- **Push alert eksternal** — kirim alert CPU, disk, memori, layanan, dan SSL
  ke ntfy, Telegram, atau webhook; token disimpan di Android Keystore.
- **Database manager** — kelola MySQL/MariaDB dan PostgreSQL: daftar database
  + ukuran, user, buat database/user baru, dan hapus database.
- **WP Toolkit** — deteksi instalasi WordPress, cek versi & update plugin/tema,
  pasang WP-CLI, dan perbarui core + plugin + tema + skema database sekali tap.
- **VPS Doctor** — satu tombol untuk memeriksa load, memori, swap, disk & inode,
  service gagal, update tertunda, kebutuhan reboot, container tidak sehat, NTP,
  OOM, dan error journal. Hasil diberi skor 0–100.
- **SSL & domain monitor** — masa berlaku sertifikat, status HTTP, redirect,
  HSTS, dan issuer per domain. Domain disimpan per server dan dicek otomatis
  di latar belakang.
- **Panel keamanan** — status firewall & fail2ban, kebijakan root/password SSH,
  login gagal 24 jam, login terakhir, port terbuka, update tertunda, dan skor
  risiko.
- **Monitoring latar belakang** — interval 1–60 menit, ambang CPU/disk/memori
  yang bisa diatur, alert SSL, jam tenang, snooze per alert, bisukan layanan,
  dan notifikasi uji lewat foreground service yang sudah ada.
- **Antrean transfer SFTP** — unggah/unduh berurutan dengan progres, jeda,
  lanjutkan dari offset, retry, batal, dan layar antrean khusus.
- **Archive manager** — lihat isi arsip, ekstrak `.zip/.tar/.tar.gz/.tar.bz2/
  .tar.xz/.7z/.gz`, dan kompres pilihan ke TAR.GZ atau ZIP.
- **Docker lebih dalam** — edit & validasi compose YAML di server, serta
  jelajahi, edit, buat, dan hapus file di dalam container yang berjalan.
- **Audit log lokal** — aksi berisiko (layanan, container, compose down, kill
  proses, hapus file, arsip, edit compose/file container, reboot, backup)
  dicatat di perangkat dengan filter, salin, dan bersihkan.
- **Terminal besar** — multi-tab, pewarnaan ANSI, snippet tersimpan, tombol
  ekstra (Ctrl/Alt/panah/Home/End), ukuran font yang diingat, salin pilihan,
  paste, clear, reconnect, dan sesi `tmux` sekali ketuk.
- **File browser SFTP** — jelajah file VPS, upload dari HP, download ke
  `Documents/serversaku/downloads`, editor teks remote dengan deteksi konflik,
  chown, buat folder/file, serta copy/move/download batch.
- **AI Assistant (OpenCode)** — chat memanggil `opencode run` di VPS, streaming
  token demi token, lampiran file dari HP (upload via SFTP), unduh hasil ke HP,
  dan riwayat per server. Sejak 1.5.0: kartu usulan perintah dengan klasifikasi
  risiko, approval sebelum eksekusi, quick prompts, dan salin perintah/output.
  Sejak 1.13.0 agen kedua (Hermes) bisa dipilih dari popup yang sama.
- **Widget & Quick Settings tile** — status server di layar utama, tile status di
  panel Quick Settings, dan tombol “Pasang tile sekarang” (Android 13+).
- **Update sistem & ganti password SSH** — dari menu Setelan.
- **Notifikasi alert** — layanan mati / CPU & disk tinggi, plus sertifikat SSL
  hampir kedaluwarsa. Dicek berkala lewat foreground service, dengan ambang dan
  jam tenang yang bisa diatur.
- **UI** — tema cream–tangerine yang dimodernkan: kartu lembut, gradien,
  sudut besar, Plus Jakarta Sans + Baloo 2, dock mengambang, ikon launcher
  kucing oren, dan mode gelap. Tersedia 12 preset tema, termasuk Kali Linux,
  AA Panel, Naruto, One Piece, Black Clover, dan Waifu.

## Build

Toolchain yang dipakai di mesin ini:

```bash
export PATH=/home/kuro/.toolchains/flutter/bin:$PATH
export JAVA_HOME=/home/kuro/.toolchains/jdk21   # lint butuh Java 21
export PATH=$JAVA_HOME/bin:$PATH
export ANDROID_SDK_ROOT=/home/kuro/.toolchains/android-sdk
export ANDROID_HOME=$ANDROID_SDK_ROOT

flutter pub get
flutter analyze
flutter build apk --release
# -> build/app/outputs/flutter-apk/app-release.apk
```

Pasang di HP:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

## Isi VPS yang sudah dipetakan (43.156.151.234)

Hasil inspeksi SSH pada 28 Nov 2026:

| Item | Detail |
|---|---|
| OS | Ubuntu 26.04.1 LTS, kernel 7.0.0-30-generic |
| Resource | 1.9 GiB RAM, 39 GiB disk (35% terpakai), uptime 30 hari |
| Web server | Nginx (80/443), Certbot aktif |
| Aplikasi | `kopiinlombok-api.service` → Express di `127.0.0.1:8787` |
| Database | `postgresql@18-main.service` → `127.0.0.1:5432` |
| PHP | `php8.5-fpm.service` (untuk `bimbelruangtumbuh.my.id`) |
| OpenCode | Proses `/root/.opencode/bin/opencode serve --service` → `127.0.0.1:49374` (**bukan systemd**) |
| Domain | `kopiinlombok.my.id`, `arldumpsdev.com`, `bimbelruangtumbuh.my.id` |
| Cron | Backup DB 02.30, GSC check 07.00–07.10, Certbot |
| Tidak ada | Docker, PM2, binary `agy` |

Karena OpenCode bukan unit systemd, aplikasi memakai `pgrep -f 'opencode serve'`
untuk cek status dan perintah `pkill`/`nohup` untuk start/stop/restart.
Web UI OpenCode dibuka lewat tunnel SSH ke port 49374.

> Catatan: binary `agy` tidak ditemukan. Yang ada di `/root` antara lain
> `koma.bin`, `qoder`, `gemini`, dan `deepseek-harness-cli`. Beri tahu saya kalau
> salah satu itu yang dimaksud, nanti saya tambahkan sebagai layanan/web app.

## Prasyarat di VPS

- SSH server aktif dan **password login diizinkan** (`PasswordAuthentication yes`
  di `/etc/ssh/sshd_config`) untuk user yang dipakai.
  - Alternatif lebih aman: gunakan user non-root + sudo (password dikirim via
    stdin, bukan argv).
- Untuk fitur layanan: systemd tersedia (`systemctl`).
- Untuk web app tunneled: layanan mendengar di `127.0.0.1:<port>` pada VPS.

## Menambah layanan / web app

Buka tab **Setelan**:

- **Layanan** → tombol `+`: isi nama tampilan, unit systemd (mis. `traefik`),
  dan deskripsi.
- **Web app** → tombol `+`: isi nama dan salah satu dari:
  - **URL publik**, mis. `https://kopiinlombok.my.id`, atau
  - **Port lokal VPS**, mis. `3000` → dibuka lewat tunnel SSH.

## Catatan keamanan

- Password hanya disimpan di keystore perangkat dan dikirim ke VPS lewat kanal
  SSH terenkripsi.
- Sidik jari host SSH di-`pin` setelah persetujuan pertama; perubahan sidik jari
  akan membatalkan koneksi.
- `usesCleartextTraffic` hanya diperlukan agar WebView bisa membuka tunnel
  `http://127.0.0.1:<port>`; lalu lintas ke VPS tetap berada di dalam SSH.
- Untuk produksi jangka panjang, pertimbangkan **SSH key** + passthrough atau
  agent di VPS, agar password tidak perlu disimpan di HP sama sekali.

## Struktur

```
lib/
├── main.dart                  # entry + navigasi bawah
├── core/                      # tema & widget bersama
├── data/                      # model + penyimpanan (secure storage)
├── services/                  # SSH, probe metrik, tunnel
├── state/                     # provider state bersama
└── screens/                   # connect, dashboard, services, web apps, terminal, settings
```
