# ServerSaku — Backlog Fitur

Status: **selesai dieksekusi pada ServerSaku v1.5.0 (1 Desember 2026).**
Baseline sebelumnya: v1.4.5. Semua tujuh fitur di bawah sudah masuk kode, lolos
`flutter analyze` tanpa error, dan release APK/AAB berhasil dibangun.

Legenda effort: **S** ≤ 1 hari, **M** 2–4 hari, **L** ≥ 1 minggu (perkiraan kasar, 1 developer).

---

## Ringkasan

| # | Fitur | Prioritas | Effort | Status |
|---|-------|-----------|--------|--------|
| 1 | Log viewer | Tinggi | M | **Selesai** |
| 2 | Panel Docker | Tinggi | M | **Selesai** |
| 3 | Process manager | Sedang | S–M | **Selesai** |
| 4 | SFTP lebih lengkap | Tinggi | M | **Selesai** |
| 5 | Terminal (tmux, extra keys, font) | Tinggi | M | **Selesai** |
| 6 | Widget & Quick Settings tile | Sedang | M | **Selesai** |
| 7 | AI Copilot (streaming, approval, history) | Tinggi | L | **Selesai** |

Urutan pengerjaan yang disarankan: **4 → 5 → 1 → 2 → 7 → 3 → 6**.
Alasannya: SFTP dan Terminal memperkuat alur kerja harian yang sudah ada, Log viewer dan
Docker membuka kemampuan operasional baru, AI Copilot butuh fondasi streaming + approval,
Process manager cepat, Widget/Tile terakhir karena butuh background refresh yang stabil.

---

## Status implementasi v1.5.0

Catatan singkat apa yang benar-benar dikirim, termasuk bagian yang sengaja
disederhanakan dari scope awal:

1. **Log viewer** — `lib/screens/logs_screen.dart` + `lib/services/ops_service.dart`.
   Sumber systemd/journal, file kustom, snapshot 500 baris, live tail lewat channel
   SSH, filter level, pencarian, pause, salin, dan export `.log`. Ring buffer dibatasi
   2.000 baris; stream ditutup saat layar ditinggalkan.
2. **Panel Docker** — `lib/screens/docker_screen.dart`. Deteksi `docker`, daftar
   container/image/compose, start/stop/restart/pause/remove dengan konfirmasi,
   log + stats polling, prune, dan shell masuk container lewat terminal.
3. **Process manager** — `lib/screens/processes_screen.dart`. Snapshot `ps`, cari,
   sortir CPU/RAM/PID, auto-refresh 2 detik, SIGTERM/SIGKILL dengan konfirmasi,
   detail proses, dan proteksi PID kritis/sesi SSH.
4. **SFTP** — `lib/screens/file_browser_screen.dart` + `file_editor_screen.dart`.
   Editor teks remote dengan deteksi konflik mtime+size, buat folder/file, chown,
   copy/move single dan batch, download batch, pilih semua, dan highlight seleksi.
   Ekstrak arsip serta antrean upload berprogress belum masuk v1.5.0.
5. **Terminal** — `lib/screens/terminal_screen.dart` + `assets/web/terminal.html`.
   Tombol Ctrl/Alt/panah/Home/End/simbol, Ctrl+C nyata, font yang diingat, salin
   pilihan, paste, clear, reconnect, `initialCommand` untuk `docker exec`, dan
   tombol tmux `new -A -s`. Multi-tab tetap seperti sebelumnya.
6. **Widget & Quick Settings tile** — AppWidget yang ada dimodernkan, ditambah
   `ServerSakuTileService.kt` native: status CPU/online, buka `/ops` sekali ketuk,
   dan tombol “Pasang tile sekarang” memakai `requestAddTileService` (Android 13+).
7. **AI Copilot** — `lib/screens/ai_chat_screen.dart`. Streaming token, stop,
   kartu usulan perintah dengan klasifikasi risiko, blokir perintah destruktif,
   dialog approval, salin perintah, output yang bisa disalin, riwayat per server
   (cari/hapus/export), catatan server, serta quick prompts. Mode edit perintah
   sebelum eksekusi belum ada; user bisa menyalin lalu mengubahnya manual.

Perubahan UI: palet hangat dipertahankan tetapi neobrutalisme diganti kartu
lembut (radius 16–28 px), shadow halus, gradien, Plus Jakarta Sans + Baloo 2,
dock mengambang, dan hub **Server Tools** di dashboard.

---

## 1. Log viewer

**Tujuan:** membaca log layanan dan sistem tanpa membuka terminal penuh.

**Scope**
- Pilih sumber: unit systemd (`journalctl -u <unit>`), proses non-systemd (mis. OpenCode via PID),
  atau seluruh system log.
- Mode snapshot (`-n 500`) dan live tail (streaming channel SSH).
- Filter level (error/warn/info), pencarian teks, filter waktu (sejak 15 m / 1 j / 24 j).
- Pause/resume auto-scroll, ring buffer maksimum ~2.000 baris agar RAM aman.
- Salin, share, dan export `.log`/`.txt`.
- Highlight baris error/warning; tampilkan timestamp relatif.

**Catatan teknis**
- Jalankan perintah lewat kanal SSH yang sudah ada; jangan interpolasi input user ke shell.
  Nama unit divalidasi terhadap daftar layanan yang sudah dipindai.
- Reuse layanan SSH di `lib/services/`; tambah screen baru di `lib/screens/`.
- Sanitasi ANSI dan karakter kontrol sebelum render.
- Live tail harus berhenti saat tab tidak aktif / app background.

**Out of scope (v1)**
- Query Elasticsearch/Loki, alerting dari log, parsing format log kustom.

**Acceptance**
- Log 3 sumber tampil < 2 s pada koneksi normal.
- Live tail berhenti bersih tanpa membocorkan channel SSH.
- Tidak ada perintah shell yang bisa disisipi dari input UI.

---

## 2. Panel Docker

**Tujuan:** mengelola container dan compose project dari HP.

**Scope**
- Deteksi otomatis `docker` saat login; jika tidak ada, menu disembunyikan dengan pesan jelas.
- Daftar container: nama, image, status, uptime, port; filter running/all.
- Aksi: start, stop, restart, pause/unpause, hapus container (konfirmasi ganda).
- Logs container (tail + live), stats ringkas (`docker stats --no-stream`).
- Daftar image + ukuran, prune image/volume dengan konfirmasi.
- Compose: daftar project, `up -d`, `down`, `restart`, lihat config; **tanpa** editor YAML di v1.
- Shell masuk container (`docker exec -it ... sh`) lewat viewer terminal yang sudah ada.

**Catatan teknis**
- Format output JSON (`docker ps --format '{{json .}}'`) agar parsing stabil.
- Perhatikan izin: user non-root biasanya butuh grup `docker` atau sudo; tampilkan error yang bisa
  ditindaklanjuti, jangan diam-diam fallback ke root.
- Semua aksi destruktif memakai dialog konfirmasi dengan nama container yang harus disebut ulang.

**Out of scope (v1)**
- Docker Swarm/Kubernetes, registry push/pull dengan kredensial, editor compose.

**Acceptance**
- Tidak crash saat Docker tidak terpasang atau daemon mati.
- Aksi stop/restart memberi umpan balik status dalam < 3 s.

---

## 3. Process manager

**Tujuan:** melihat dan menghentikan proses bermasalah tanpa terminal.

**Scope**
- Snapshot `ps` berisi PID, PPID, user, CPU%, RAM%, RSS, uptime proses, command.
- Sortir CPU/RAM/umur, pencarian nama/command, filter user.
- Kill dengan pilihan `SIGTERM` (default) lalu `SIGKILL` bila perlu; konfirmasi eksplisit.
- Tandai proses berisiko: PID 1, proses milik sesi SSH aktif, proses sistem kritis.
- Refresh manual + auto-refresh 2 s saat layar aktif; berhenti saat background.

**Catatan teknis**
- `ps -eo pid,ppid,user,pcpu,pmem,rss,etime,comm,args --sort=-pcpu`.
- Lindungi sesi sendiri: kirim PID sesi SSH saat ini ke UI dan blokir kill.
- Jangan simpan daftar proses ke storage.

**Out of scope (v1)**
- Nice/renice, cgroup limit, kill by port (bisa menyusul).

**Acceptance**
- Kill berhasil dan daftar ter-refresh otomatis.
- Proses kritis tidak bisa dibunuh lewat UI tanpa peringatan tambahan.

---

## 4. SFTP lebih lengkap

**Tujuan:** file manager yang cukup untuk kerja harian, bukan hanya lihat/upload/download.

**Scope**
- **Edit & simpan file teks** (UTF-8, batas ~1 MB) dengan indikator perubahan dan konfirmasi simpan.
- Deteksi konflik: bandingkan `mtime` + `size` sebelum overwrite; tawarkan reload/overwrite.
- chmod dan chown (input tervalidasi), rename, buat folder, hapus dengan konfirmasi.
- Multi-select: copy, move, delete, download batch.
- Extract arsip `.zip`, `.tar.gz`, `.tgz` ke folder tujuan; progress + error per file.
- Toggle file tersembunyi, sorting, breadcrumb, dan ukuran folder.
- Upload/download: progress, retry, dan antrean; batalkan operasi.

**Catatan teknis**
- Reuse layanan SFTP yang sudah ada; jangan buka koneksi baru per operasi.
- Operasi batch dijalankan berurutan dengan laporan hasil per item.
- Edit file harus menulis ke file sementara lalu rename atomik bila memungkinkan.
- Sanitasi path untuk mencegah traversal di luar direktori yang dipilih.

**Out of scope (v1)**
- Sinkronisasi dua arah, editor kode dengan syntax highlighting penuh, preview gambar besar.

**Acceptance**
- Edit–simpan–reload konsisten; konflik tidak menimpa perubahan diam-diam.
- Batch delete tidak pernah menghapus di luar path yang dikonfirmasi.

---

## 5. Terminal

**Tujuan:** terminal yang nyaman dipakai di layar HP dan tahan koneksi putus.

**Scope**
- Sesi persisten lewat `tmux`/`screen`: buat, attach, detach, pilih sesi; reconnect otomatis.
- Baris tombol ekstra: `Ctrl`, `Alt`, `Esc`, `Tab`, panah, `|`, `~`, `/`, `-`, `:`, `*`.
- Ukuran font (kecil/normal/besar), scrollback search, dan copy mode.
- Multi-tab yang sudah ada: tambah nama tab, duplikat tab, dan indikator sesi mati.
- Tangani keyboard overlay agar prompt tidak tertutup; resize PTY mengikuti ukuran layar.
- Paste multi-baris dengan konfirmasi bila mengandung perintah berisiko.

**Catatan teknis**
- Cek `command -v tmux` / `screen`; jika tidak ada, tetap sediakan shell biasa dengan peringatan.
- Reconnect memakai kredensial Keystore yang sama; jangan simpan sesi tmux name di plain text.
- Pastikan Ctrl+C pada UI benar-benar mengirim `\x03`, bukan menutup app.

**Out of scope (v1)**
- Sinkronisasi clipboard dua arah, mouse mode penuh, terminal tema kustom.

**Acceptance**
- Putus koneksi 10–30 s lalu reconnect: isi sesi tmux tetap ada.
- Semua tombol ekstra mengirim kode kontrol yang benar.

---

## 6. Widget & Quick Settings tile

**Tujuan:** akses status dan aksi cepat tanpa membuka app.

**Scope**
- **Widget status server** (Android AppWidget): hostname, CPU/RAM/disk, status layanan kunci,
  timestamp terakhir diperbarui, tombol refresh.
- **Widget aksi cepat**: buka terminal server default, restart satu layanan favorit,
  atau jalankan snippet aman yang sudah disimpan.
- **Quick Settings tile**: buka server default / jalankan aksi cepat; status tile
  (aktif/nonaktif) sesuai koneksi.
- Konfigurasi widget per server; dukung beberapa instance widget.
- Tampilkan data "stale" dengan jelas bila refresh gagal.

**Catatan teknis**
- Gunakan `home_widget` untuk AppWidget; `TileService` native Android untuk Quick Settings.
- Refresh background lewat WorkManager minimal ~15 menit; refresh manual saat widget disentuh.
- Kredensial tetap di Keystore dan hanya dibaca oleh proses app; widget tidak menyimpan password.
- Jika update background tidak memungkinkan, tampilkan data terakhir + label waktu.

**Out of scope (v1)**
- Widget interaktif penuh (scroll list), iOS (app saat ini Android), watch.

**Acceptance**
- Widget tidak menampilkan data tanpa label waktu.
- Tile tidak menyebabkan app crash bila server belum dikonfigurasi.

---

## 7. AI Copilot

**Tujuan:** asisten yang aman dan transparan untuk mengubah bahasa natural menjadi perintah server.

**Scope**
- **Streaming output** token demi token; tombol stop/cancel.
- **Preview & approval**: perintah yang diusulkan ditampilkan sebagai diff/kartu sebelum dijalankan;
  user harus menyetujui, dengan opsi edit atau tolak.
- **Klasifikasi risiko**: read-only, mengubah konfigurasi, destruktif; perintah destruktif
  butuh konfirmasi tambahan dan alasan.
- **Explain command**: jelaskan perintah yang dipilih di terminal atau yang diusulkan AI.
- Riwayat percakapan per server: cari, pin, hapus, export markdown.
- Manfaatkan konteks server + lampiran file yang sudah ada; tambah ringkasan metadata server
  (OS, service, port) ke prompt secara otomatis.
- Setelah eksekusi: tampilkan exit code, ringkasan output, dan saran rollback (tanpa auto-rollback).

**Catatan teknis**
- Streaming dari `opencode run` perlu parsing output inkremental; jangan buffer seluruh respons.
- Approval gate harus di sisi app, bukan hanya prompt ke model.
- Simpan riwayat terenkripsi lokal; jangan kirim kredensial ke prompt.
- Batasi panjang konteks dan tampilkan perkiraan token/biaya bila memungkinkan.

**Out of scope (v1)**
- Auto-rollback otomatis, multi-agent, eksekusi tanpa persetujuan, fine-tuning model.

**Acceptance**
- Tidak ada perintah yang dieksekusi tanpa approval eksplisit.
- Streaming bisa dibatalkan dan channel SSH dibersihkan.
- Perintah destruktif selalu mendapat label risiko + konfirmasi tambahan.

---

## Catatan lintas fitur

- **Pengujian perangkat:** Widget, Quick Settings tile, dan terminal persisten wajib diuji di
  perangkat Android fisik; emulator tidak cukup untuk perilaku background dan keyboard.
- **Keamanan:** semua input yang masuk ke shell harus divalidasi/di-escape; jangan pernah
  membangun perintah dengan concat string mentah.
- **Konsistensi UI:** ikuti tema cream–tangerine yang sudah dimodernkan (kartu lembut, gradien, radius besar).
- **Tanpa backend baru:** seluruh fitur di atas tetap local-first; tidak ada server tambahan.
- **Rilis:** setiap fitur masuk changelog, screenshot baru, dan (bila perlu) update README.

## Ditunda / belum dipilih

SSH key auth, monitoring background, jump host, batch action, audit log, cron manager,
backup manager, firewall/fail2ban, storage analyzer, import `~/.ssh/config`, QR share profil,
biometric unlock, crash reporting. Bisa diangkat kembali kapan saja.
