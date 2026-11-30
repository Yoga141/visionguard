# Kebijakan Privasi VisionGuard

Berlaku sejak: 29 November 2026 · Versi publik: `https://<domain-backend>/privacy`
(*English version below.*)

VisionGuard adalah aplikasi deteksi dini kelelahan mata digital untuk Windows dan Android.
Kebijakan ini menjelaskan data apa yang diproses, di mana, untuk apa, dan cara menghapusnya.
VisionGuard **bukan** alat medis dan tidak memberikan diagnosis.

## 1. Kamera — diproses di perangkat, tidak pernah dikirim

- Frame kamera hanya diproses **di memori perangkat Anda** untuk menghitung angka: laju kedipan
  (kedipan/menit), PERCLOS (persentase mata tertutup), perkiraan jarak wajah ke layar, dan skor
  kelelahan 0–100.
- Frame, foto, video, dan titik wajah (landmark) **tidak pernah** disimpan ke disk, log, atau cache,
  dan **tidak pernah** dikirim ke server kami, ke Gemini, maupun ke pihak lain.
- Indikator "kamera aktif" selalu tampil selama kamera menyala. Anda dapat menolak izin kamera;
  aplikasi tetap berjalan dalam **Mode Timer** (pengingat 20-20-20 tanpa kamera).

## 2. Data yang disimpan di perangkat

Basis data lokal (SQLite) berisi **angka saja**: kalibrasi (ambang mata & focal length per kamera),
sesi pemantauan, sampel metrik per 60 detik (dihapus otomatis setelah 30 hari), riwayat pengingat,
ringkasan harian, dan pengaturan. Token login disimpan terenkripsi di penyimpanan aman sistem
operasi. Tidak ada kolom gambar.

## 3. Data akun di server

Saat Anda mendaftar dan memakai aplikasi, server VisionGuard menyimpan:

| Data | Isi | Tujuan |
|---|---|---|
| Akun | nama, email, kata sandi (hash bcrypt, bukan teks asli), zona waktu, tanggal daftar | login, reset sandi, menentukan "hari" pemantauan |
| Perangkat | platform (windows/android), nama perangkat, waktu terakhir aktif | mengelola sesi login & statistik per perangkat |
| Hari pemantauan | tanggal, sumber (kuota gratis/kredit), perangkat | aturan 2 hari gratis per bulan & pemakaian kredit |
| Statistik harian | menit layar, rata-rata kedipan, jarak, skor, jumlah pengingat & istirahat | grafik tren 7/30 hari & sinkron antarperangkat |

Statistik dikirim sebagai ringkasan angka per hari, bukan data mentah per frame. Alamat IP dipakai
sementara untuk membatasi percobaan login (5 kali gagal → ditahan 5 menit) dan tidak disimpan di
basis data akun.

## 4. Kredit & pembayaran (Midtrans)

- 1 kredit = 1 Hari Pemantauan AI; ada 2 hari gratis per bulan. Saldo dihitung di server dari
  catatan mutasi kredit (pembelian, pemakaian, penyesuaian admin).
- Pembelian kredit diproses oleh **Midtrans** (PT Midtrans) di browser. Kami mengirim ke Midtrans:
  kode order, nominal, nama paket, serta nama dan email Anda (untuk bukti transaksi). Data kartu,
  e-wallet, atau rekening Anda dimasukkan langsung di halaman Midtrans dan **tidak** kami terima.
- Kami menyimpan: kode order, paket, nominal, status, jenis pembayaran (mis. QRIS), dan waktu bayar.
- Selama **mode demo**, pembayaran memakai Midtrans Sandbox (tidak ada uang sungguhan); aplikasi
  menampilkan label "Mode demo" di halaman Kredit.

## 5. Saran AI (Google Gemini)

Fitur "Saran AI" bersifat opsional dan hanya berjalan saat Anda menekan tombolnya. Aplikasi mengirim ke
server kami **hanya angka ringkasan**: skor kelelahan, laju kedipan, PERCLOS, jarak (cm), dan menit
layar. Server meneruskan angka tersebut ke **Google Gemini API** untuk membuat 2–3 saran singkat.
Nama, email, ID pengguna, gambar, dan landmark wajah **tidak** dikirim. Server tidak menyimpan
permintaan maupun jawaban AI; hanya penghitung batas pemakaian (10 permintaan/jam) yang disimpan
sementara. Pemrosesan oleh Google tunduk pada ketentuan Gemini API.

## 6. Email

Email hanya dipakai untuk tautan reset kata sandi (berlaku 60 menit). Tidak ada email pemasaran.

## 7. Yang tidak kami lakukan

Tidak ada iklan, pelacak analitik, atau SDK pihak ketiga untuk profil pengguna. Data tidak dijual
dan tidak dibagikan selain kepada Midtrans (pembayaran) dan Google Gemini (angka Saran AI) seperti
dijelaskan di atas, atau bila diwajibkan hukum.

## 8. Keamanan

Komunikasi aplikasi ↔ server memakai HTTPS (TLS). Kata sandi disimpan sebagai hash bcrypt. Kredit
pembelian hanya ditambahkan setelah notifikasi Midtrans terverifikasi tanda tangan digitalnya.

## 9. Menghapus akun & data

- **Dari aplikasi:** Pengaturan → **Hapus akun** → masukkan kata sandi → konfirmasi.
- Server langsung menghapus akun, daftar perangkat, statistik harian, dan semua token login.
  Catatan transaksi (order, mutasi kredit, hari pemantauan) **dilepaskan dari identitas Anda**
  (anonim) karena diperlukan untuk pembukuan; data itu tidak lagi terhubung ke nama atau email.
  **Sisa kredit hilang** dan tidak dapat dikembalikan.
- Semua data lokal (kalibrasi, sesi, metrik, pengaturan) ikut dihapus dari perangkat. Uninstall
  lewat Android, Microsoft Store, atau installer Windows juga menghapus basis data lokal (versi ZIP:
  hapus folder `%APPDATA%\id.ac.itk\VisionGuard`).
- Bila tidak dapat masuk ke aplikasi, kirim permintaan hapus akun ke kontak di bawah dari email
  yang terdaftar.

## 10. Hak Anda & penyimpanan

Sesuai UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi, Anda dapat meminta akses, koreksi, atau
penghapusan data. Data akun disimpan selama akun aktif; data lokal sampel metrik dihapus otomatis
setelah 30 hari. Aplikasi tidak ditujukan untuk anak di bawah 13 tahun.

## 11. Kontak & perubahan

Kontak pengelola data: `<email-kontak>` (diisi lewat `PRIVACY_CONTACT_EMAIL` di server; bila kosong,
gunakan kontak pengembang di halaman toko). Perubahan kebijakan diumumkan di halaman ini dengan
tanggal berlaku baru.

---

# VisionGuard Privacy Policy (English)

Effective: November 29, 2026

VisionGuard is an early digital eye-strain detection app for Windows and Android. It is **not** a
medical device and does not provide diagnoses.

1. **Camera — processed on your device, never sent.** Camera frames are processed only in device
   memory to compute numbers (blink rate, PERCLOS, estimated face-to-screen distance, fatigue score
   0–100). Frames, photos, video, and face landmarks are **never** written to disk, logs or cache
   and **never** sent to our server, Gemini, or anyone else. A "camera active" indicator is always
   shown. Without camera permission the app runs in Timer Mode (20-20-20 reminders).
2. **On-device data.** A local SQLite database holds numbers only: calibration, sessions, 60-second
   metric samples (auto-deleted after 30 days), reminder history, daily summaries, settings. The
   login token is kept in the OS secure storage.
3. **Account data on our server.** Name, email, bcrypt password hash, time zone, sign-up date;
   devices (platform, device name, last seen); monitoring days (date, free/credit); daily statistics
   (screen minutes, average blink rate, distance, score, reminder and break counts). IP addresses are
   used transiently to rate-limit logins and are not stored with your account.
4. **Credits & payments (Midtrans).** Credits are bought through Midtrans in your browser. We send
   Midtrans the order code, amount, package name, and your name and email. Card, e-wallet, or bank
   details are entered on Midtrans' page and are **not** received by us. We store order code,
   package, amount, status, payment type, and payment time. In **demo mode** payments use the
   Midtrans Sandbox (no real money) and the Credits screen shows a "Demo mode" label.
5. **AI Advice (Google Gemini).** Optional, only when you tap it. Only summary numbers (fatigue
   score, blink rate, PERCLOS, distance, screen minutes) are sent via our server to the Google Gemini
   API. No name, email, user ID, images, or landmarks. Prompts and answers are not stored.
6. **Email** is used only for password-reset links. No marketing email.
7. **No ads, no analytics trackers, no sale of data.**
8. **Security:** HTTPS/TLS, bcrypt password hashing, signature-verified payment notifications.
9. **Deleting your account:** Settings → **Delete account** → enter password → confirm. The server
   deletes your account, devices, daily statistics and all tokens; transaction records (orders,
   credit ledger, monitoring days) are **anonymized** for bookkeeping. Remaining credits are lost.
   All local data is wiped from the device (uninstalling via Android, Microsoft Store, or the Windows
   installer also removes the local database). If you cannot sign in, email the contact below from your
   registered address.
10. **Your rights:** access, correction, and deletion under Indonesia's Personal Data Protection Law
    (Law No. 27 of 2022). Not intended for children under 13.
11. **Contact:** `<contact-email>` (set via `PRIVACY_CONTACT_EMAIL`; otherwise use the developer
    contact on the store page). Changes are published on this page with a new effective date.
