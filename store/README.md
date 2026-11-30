# store/ — bahan listing toko

Teks dan aset untuk itch.io, Uptodown, dan Microsoft Store. Langkah build & checklist lengkap ada di
[`RELEASE.md`](../RELEASE.md).

| Berkas | Isi |
|---|---|
| `description_id.md` | Nama, tagline, deskripsi singkat & panjang, fitur, kata kunci (Bahasa Indonesia) |
| `description_en.md` | Sama, Bahasa Inggris |
| `assets/icon_1024.png`, `assets/icon_300.png` | Ikon toko (dibuat `tool/make_logo.py`, sumber `assets/branding/visionguard_logo.svg`) |
| `screenshots/` | **Belum ada** — ambil dari aplikasi asli (lihat ukuran di bawah) |

Sebelum mengunggah: ganti `<domain-backend>` dengan domain HTTPS backend produksi, dan hapus kalimat
"mode demo" bila pembayaran produksi sudah aktif (label di aplikasi mengikuti server otomatis).

## Batas teks per toko

Angka berikut dari dokumentasi masing-masing toko saat dokumen ini ditulis; cek ulang di formulir toko
karena bisa berubah.

| Toko | Kolom | Batas | Pakai |
|---|---|---|---|
| Microsoft Store | Description | 10.000 karakter | Deskripsi panjang |
| Microsoft Store | Short description | 1.000 karakter | Deskripsi singkat |
| Microsoft Store | Product features | ≤ 20 butir, 200 karakter/butir | Daftar fitur |
| Microsoft Store | Search terms | ≤ 7 istilah | Kata kunci |
| itch.io | Short description / tagline | satu kalimat pendek | Tagline |
| itch.io | Description | bebas (editor teks kaya) | Deskripsi panjang |
| Uptodown | Descripción / description | bebas | Deskripsi singkat + panjang |

## Aset visual

| Aset | Microsoft Store | itch.io | Uptodown |
|---|---|---|---|
| Ikon | dari paket MSIX (`logo_path`) + logo toko 1:1 300×300 (`icon_300.png`) | ikon opsional | 512×512 (dari APK / `icon_1024.png`) |
| Gambar sampul | poster 2:3 720×1080 & 1:1 1080×1080 (disarankan) | cover 630×500 (disarankan) | banner opsional |
| Screenshot | min. 1, PNG desktop ≥ 1366×768 (maks. 10) | 3–5 disarankan | min. 2–3 (ponsel & desktop) |
| Video | opsional (trailer) | opsional (YouTube) | opsional |

Screenshot yang disarankan (Windows & Android): Dashboard dengan skor & badge kamera aktif, pop-up
pengingat, Statistik (tren 7 hari), Kredit (dengan label "Mode demo" bila masih Sandbox), Pengaturan,
dan halaman privasi onboarding. Jangan memakai foto wajah orang lain tanpa izin.
