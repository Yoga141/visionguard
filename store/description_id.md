# VisionGuard — Deskripsi Toko (Bahasa Indonesia)

Salin bagian yang dibutuhkan ke itch.io, Uptodown, dan Microsoft Store Partner Center.
Batas karakter tiap toko ada di `store/README.md`. URL privasi: `https://<domain-backend>/privacy`.

## Nama

VisionGuard

## Tagline (≤ 80 karakter)

Jaga mata dari kelelahan layar — deteksi di perangkat, tanpa kirim gambar.

## Deskripsi singkat (≤ 250 karakter)

VisionGuard memantau tanda kelelahan mata saat Anda menatap layar — laju kedipan, mata tertutup, dan
jarak wajah — lalu mengingatkan Anda untuk berkedip, menjauh, atau istirahat 20-20-20. Kamera
diproses di perangkat; gambar tidak pernah dikirim.

## Deskripsi panjang

Terlalu lama menatap layar membuat mata kering, perih, dan cepat lelah. VisionGuard membantu Anda
menyadarinya lebih awal.

**Cara kerja**
VisionGuard memakai kamera depan atau webcam untuk menghitung angka sederhana: berapa kali Anda
berkedip per menit, berapa lama mata tertutup (PERCLOS), dan seberapa dekat wajah Anda ke layar.
Angka itu digabung menjadi skor kelelahan 0–100. Saat skor naik atau kebiasaan mulai berisiko,
VisionGuard menampilkan pengingat yang tidak mengganggu.

**Fitur**
- Pengingat berkedip saat laju kedipan terlalu rendah.
- Pengingat jarak saat wajah terlalu dekat ke layar.
- Pengingat istirahat 20-20-20 (setiap 20 menit, lihat sejauh 6 meter selama 20 detik) dengan
  verifikasi berpaling dari layar.
- Kalibrasi singkat agar ambang mata dan jarak sesuai wajah dan kamera Anda.
- Statistik harian dan tren 7/30 hari: waktu layar, rata-rata kedipan, jarak, skor, dan istirahat.
- Saran AI: 2–3 saran praktis dari angka ringkasan Anda (hanya angka yang dikirim, bukan gambar).
- Tunda pengingat dan Mode Fokus 30–120 menit saat rapat atau presentasi.
- Windows: berjalan di system tray dan bisa dijalankan otomatis saat komputer menyala.
- Android: Sesi Cek Mata 2 menit untuk pemeriksaan cepat.
- Mode Timer tanpa kamera bila Anda tidak ingin memakai kamera.

**Privasi lebih dulu**
Frame kamera hanya diproses di memori perangkat dan tidak pernah disimpan atau dikirim ke mana pun.
Indikator kamera aktif selalu terlihat. Tidak ada iklan dan tidak ada pelacak analitik. Kebijakan
privasi lengkap: https://<domain-backend>/privacy

**Kredit**
Setiap bulan Anda mendapat 2 Hari Pemantauan AI gratis. Hari berikutnya memakai 1 kredit per hari;
kredit dapat dibeli lewat Midtrans (QRIS, e-wallet, virtual account). Mode Timer selalu gratis.
<!-- Hapus kalimat berikut setelah pembayaran produksi aktif: -->
Versi ini masih **mode demo**: pembayaran memakai Midtrans Sandbox dan tidak ada uang sungguhan.

**Catatan platform**
<!-- Pertahankan selama Windows masih memakai DummyFaceAnalyzer (HANDOFF §6). -->
- Android: deteksi wajah di perangkat dengan MediaPipe Face Landmarker.
- Windows: pratinjau kamera asli, tetapi deteksi wajah masih **mode simulasi** (metrik disimulasikan)
  sampai dukungan image stream kamera Windows tersedia. Pengingat 20-20-20, Mode Timer, statistik,
  tray, dan autostart berfungsi penuh.

**Penting**
VisionGuard bukan alat medis dan tidak memberikan diagnosis. Bila keluhan mata berlanjut, periksakan
ke dokter mata.

## Fitur (daftar pendek, untuk "Product features" Microsoft Store, ≤ 200 karakter per butir)

- Pengingat berkedip, jarak layar, dan istirahat 20-20-20
- Skor kelelahan mata 0–100 dari kedipan, PERCLOS, dan jarak wajah
- Kamera diproses di perangkat — gambar tidak pernah dikirim
- Statistik harian dan tren 7/30 hari
- Saran AI dari angka ringkasan
- Mode Fokus dan tunda pengingat
- Berjalan di system tray dan autostart (Windows)
- Mode Timer tanpa kamera

## Kata kunci

kesehatan mata, kelelahan mata, 20-20-20, pengingat istirahat, kedipan, ergonomi, produktivitas
