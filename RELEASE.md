# RELEASE — VisionGuard 1.0.0

Panduan build & unggah ke **itch.io**, **Uptodown**, dan **Microsoft Store**. Urutan baca untuk agent:
`AGENTS.md` → `DOCS_SPEC.md` → `HANDOFF.md` → dokumen ini.

| Kanal | Paket | Pembayaran kredit |
|---|---|---|
| itch.io | APK Android + installer `.exe` / ZIP Windows | Midtrans (di browser) |
| Uptodown | APK Android (+ installer `.exe` Windows bila diunggah) | Midtrans (di browser) |
| Microsoft Store | MSIX (`dart run msix:create --store`) | Midtrans — kebijakan Store 10.8.2 mengizinkan pembayaran pihak ketiga untuk aplikasi **non-game**; centang opsi pembayaran pihak ketiga di Partner Center |
| Google Play / App Store | **tidak** untuk v1.0 | wajib Play Billing / IAP (DOCS_SPEC §16 #36) |

> **Rahasia tidak pernah ditulis di repo, dokumen, atau perintah yang dibagikan:** kata sandi keystore,
> `key.properties`, sertifikat `.pfx`, key Midtrans/Gemini/SMTP. Semua contoh di bawah memakai
> placeholder `<...>`.

---

## 0. Sebelum build (wajib)

1. **Backend produksi HTTPS** sudah jalan (HANDOFF §7 P2): `APP_ENV=production`, `APP_URL=https://<domain>`,
   TLS, akun seeder demo diganti/dihapus, `PRIVACY_CONTACT_EMAIL` diisi.
   Halaman privasi publik: `https://<domain>/privacy` (sumber: `PRIVACY.md`).
2. **Mode pembayaran.** `MIDTRANS_IS_PRODUCTION=false` → aplikasi menampilkan label
   "Mode demo — pembayaran Midtrans Sandbox, tidak ada uang sungguhan" di halaman Kredit (dari
   `GET /api/payments/config`, bukan hardcode). Saat beralih ke produksi: isi key produksi di
   `backend/.env`, `MIDTRANS_IS_PRODUCTION=true`, `php artisan config:clear`, `php artisan payments:check --ping`;
   label hilang otomatis. Hapus juga kalimat "mode demo" di `store/description_*.md`.
3. **Versi** di `pubspec.yaml` (`version: 1.0.0+1`). Naikkan angka setelah `+` setiap unggahan APK baru
   (versionCode Android) dan versi semantik untuk MSIX (Store menolak versi yang sama/lebih kecil).
   Samakan `AppVersion` di `windows/installer/visionguard.iss`.
4. **Base URL API** selalu lewat `--dart-define=API_BASE_URL=https://<domain>/api`. Build rilis Android
   hanya mengizinkan HTTPS (KMN-01).
5. **Ikon aplikasi.** `windows/runner/resources/app_icon.ico`, `assets/tray/tray_icon.ico`, dan
   `android/app/src/main/res/mipmap-*/ic_launcher.png` **masih ikon bawaan Flutter**. Ganti dengan logo
   VisionGuard (`assets/branding/visionguard_logo.svg` / `.png`) sebelum rilis, mis. lewat
   `flutter_launcher_icons` (paket baru — minta persetujuan) atau ekspor manual. Logo MSIX sudah
   memakai `assets/branding/visionguard_logo.png`.
6. **Verifikasi kode:** `flutter analyze`, `flutter test`, `cd backend && php artisan test && ./vendor/bin/pint --test`.
7. **Runtime TFLite Windows** (`libtensorflowlite_c-win.dll`) ikut di folder Release setelah build —
   dibundel `flutter_litert` otomatis, lihat §2.0.

Build release tidak pernah memakai mode simulasi: analyzer tiruan hanya ada di `flutter test` dan build
debug/profile dengan `--dart-define=VG_SIMULATION=true` (diabaikan di release). Bila kamera tidak ada,
izin ditolak, atau model gagal dimuat, aplikasi menampilkan pesan error dan menawarkan Mode Timer.

Uji sebelum unggah:
- Windows: `visionguard.exe --diagnose-camera=diag.txt` di PC dengan webcam → `HASIL kamera_terbuka=true
  landmark_terdeteksi=true`, `fps_analisis` ≥ 15 (README "Performa").
- Android: MediaPipe belum diuji di HP fisik (HANDOFF §7 P1) — uji dulu sebelum unggah.

---

## 1. Android — APK bertanda tangan (itch.io, Uptodown)

### 1.1 Keystore (sekali saja, simpan di luar repo)

```powershell
keytool -genkey -v -keystore <path-aman>\visionguard-upload.jks -keyalg RSA -keysize 2048 `
  -validity 10000 -alias visionguard
```
`keytool` menanyakan kata sandi secara interaktif — jangan menuliskannya di skrip/riwayat. Cadangkan
keystore + kata sandi di pengelola kata sandi; **kehilangan keystore = tidak bisa memperbarui aplikasi**
di Uptodown/itch.io dengan tanda tangan yang sama.

### 1.2 `android/key.properties` (di-ignore Git)

```properties
storeFile=<path-aman>/visionguard-upload.jks
storePassword=<isi sendiri>
keyAlias=visionguard
keyPassword=<isi sendiri>
```
`android/app/build.gradle.kts` membaca file ini untuk `signingConfigs.release`. Bila file tidak ada,
build release memakai kunci **debug** dan Gradle mencetak peringatan — APK seperti itu jangan diunggah.

### 1.3 Build & cek

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://<domain>/api
# hasil: build\app\outputs\flutter-apk\app-release.apk
# opsional, APK lebih kecil per arsitektur:
flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://<domain>/api

# pastikan bukan sertifikat debug (CN=Android Debug):
& "$env:ANDROID_HOME\build-tools\<versi>\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk
```
Ganti nama untuk unggah, mis. `VisionGuard-1.0.0-android.apk`.

---

## 2. Windows — ZIP & installer `.exe` (itch.io, Uptodown)

### 2.0 Runtime deteksi wajah

`flutter_litert` (DOCS_SPEC §16 #40) membundel runtime TFLite Windows sendiri: `flutter build windows
--release` menyalin `libtensorflowlite_c-win.dll` (TFLite C 2.21.0), pustaka custom ops, dan
`vcruntime140_threads.dll` langsung di samping `visionguard.exe`. Tidak perlu membangun DLL sendiri.
`windows/CMakeLists.txt` mematikan `FLUTTER_LITERT_BUNDLE_DESKTOP_RUNTIME` (VisionGuard hanya memakai
`Interpreter`), jadi build tidak mengunduh akselerator WebGPU/DXC dari GitHub.

DLL yang **wajib** ada di folder Release (dan karenanya di ZIP, installer Inno, dan MSIX):

| Berkas | Asal | Fungsi |
|---|---|---|
| `visionguard.exe`, `flutter_windows.dll`, `data\` | Flutter | aplikasi, engine, aset (termasuk `assets\models\*.tflite`) |
| `libtensorflowlite_c-win.dll`, `tflite_custom_ops.dll`, `vcruntime140_threads.dll` | `flutter_litert` (bundled libraries) | runtime LiteRT/TFLite untuk MediaPipe |
| `dartcv.dll` (±11 MB) | `opencv_dart` (native assets) | pengambil frame webcam (Media Foundation) |
| `camera_windows_plugin.dll`, `sqlite3.dll`, `cnativeapi.dll`, `flutter_local_notifications_windows.dll`, `flutter_secure_storage_windows_plugin.dll`, `url_launcher_windows_plugin.dll` | plugin | daftar kamera, database, tray, notifikasi, token, browser |
| `msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll` | System32 (§2.2) / otomatis di MSIX | runtime Visual C++ |

Cek cepat setelah build: `Test-Path build\windows\x64\runner\Release\libtensorflowlite_c-win.dll`
dan `Test-Path build\windows\x64\runner\Release\dartcv.dll`.

### 2.1 Build

```powershell
flutter build windows --release --dart-define=API_BASE_URL=https://<domain>/api
# hasil: build\windows\x64\runner\Release\  (visionguard.exe + DLL + data\)
```
Butuh Visual Studio 2022 + "Desktop development with C++" + komponen **C++ ATL** (AGENTS §5).

### 2.2 ZIP portabel

Flutter Windows butuh runtime Visual C++; sertakan DLL-nya agar jalan di PC tanpa VC++ Redistributable:

```powershell
$rel = "build\windows\x64\runner\Release"
Copy-Item C:\Windows\System32\msvcp140.dll, C:\Windows\System32\vcruntime140.dll, C:\Windows\System32\vcruntime140_1.dll $rel
Compress-Archive -Path "$rel\*" -DestinationPath build\VisionGuard-1.0.0-windows-x64.zip -Force
```
ZIP harus berisi `libtensorflowlite_c-win.dll` & `dartcv.dll` di samping exe (Compress-Archive `"$rel\*"` sudah ikut menyertakannya). Versi ZIP
memakai autostart registri `HKCU\...\Run` (bukan paket MSIX). Data lokal di
`%APPDATA%\id.ac.itk\VisionGuard`.

### 2.3 Installer `.exe` (Inno Setup 6)

Pasang [Inno Setup 6](https://jrsoftware.org/isinfo.php), lalu dari root repo:

```powershell
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" windows\installer\visionguard.iss
# hasil: build\installer\VisionGuard-Setup-1.0.0-x64.exe
```
Script `windows/installer/visionguard.iss`: instal per pengguna (tanpa admin) ke
`%LOCALAPPDATA%\Programs\VisionGuard`, menyalin seluruh folder Release secara rekursif (termasuk
`libtensorflowlite_c-win.dll` dan `dartcv.dll`; ISCC berhenti dengan `#error` bila salah satunya hilang), menyertakan DLL
runtime VC++, menutup aplikasi (tray) sebelum
uninstall, menghapus nilai autostart HKCU Run dan basis data lokal saat uninstall. Belum diuji compile
di mesin ini (Inno Setup belum terpasang).

Opsional: tanda tangani `.exe` dengan sertifikat code signing (`signtool sign /fd SHA256 /tr <timestamp-url> /td SHA256 /f <cert.pfx> ...`)
agar SmartScreen tidak memperingatkan. Kata sandi sertifikat dimasukkan saat diminta, bukan di skrip.

---

## 3. Microsoft Store — MSIX

### 3.1 Identitas dari Partner Center

Partner Center → aplikasi VisionGuard (reservasi nama dulu) → **Product management → Product identity**.
Salin ke `msix_config` di `pubspec.yaml` (ganti placeholder `GANTI_*`):

| Partner Center | `msix_config` |
|---|---|
| Package/Identity/Name | `identity_name` |
| Package/Identity/Publisher (`CN=...`) | `publisher` |
| Package/Properties/PublisherDisplayName | `publisher_display_name` |

Konfigurasi lain yang sudah diisi: `display_name: VisionGuard`, `capabilities: internetClient,webcam`,
`logo_path: assets\branding\visionguard_logo.png`, `languages: id-ID, en-US`,
`os_min_version: 10.0.19041.0`, dan `startup_task` (TaskId `VisionGuardStartup`, parameter `--autostart`,
bawaan nonaktif).

### 3.2 Build paket Store

```powershell
dart run msix:create --store --windows-build-args="--dart-define=API_BASE_URL=https://<domain>/api"
# (setara perintah lama: flutter pub run msix:create --store ...)
# hasil: build\windows\x64\runner\Release\visionguard.msix
```
`--store` tidak menandatangani paket (Microsoft menandatanganinya saat sertifikasi). Unggah `.msix` di
Partner Center → Submission → Packages. Runtime VC++ sudah disertakan `msix` otomatis. `msix` mengemas
seluruh folder Release, jadi `libtensorflowlite_c-win.dll` dan `dartcv.dll` ikut (§2.0). Cek isi paket:
`Expand-Archive visionguard.msix -DestinationPath $env:TEMP\vgmsix` lalu pastikan
`libtensorflowlite_c-win.dll` dan `dartcv.dll` ada.

### 3.3 Uji lokal sebelum unggah (sideload)

```powershell
dart run msix:create --windows-build-args="--dart-define=API_BASE_URL=https://<domain>/api"
```
Tanpa `--store`, `msix` menandatangani dengan sertifikat uji bawaannya dan memasangnya ke penyimpanan
sertifikat tepercaya (butuh konfirmasi admin) — **hanya di PC uji**. Pasang `.msix`, lalu cek:
- Aplikasi terbuka, login ke backend HTTPS, kamera berjalan (izin webcam Windows): Kalibrasi
  menampilkan pratinjau, "Wajah terdeteksi", dan EAR langsung; Dashboard menampilkan
  "Mesin deteksi: MediaPipe … fps".
- Matikan akses kamera (Pengaturan Windows → Privasi & keamanan → Kamera) → Kalibrasi/Dashboard
  menampilkan pesan error kamera, bukan data tiruan.
- Pengaturan → "Jalankan saat komputer menyala" → aktif → Windows **Pengaturan → Aplikasi → Startup**
  menampilkan VisionGuard aktif → keluar & masuk ulang Windows → VisionGuard terbuka di tray.
- Matikan dari Pengaturan Windows → toggle di aplikasi menampilkan pesan "dimatikan di Pengaturan Windows".
- Uninstall → Startup & data paket hilang.

Autostart di paket memakai **startup task MSIX** (`MsixStartupTaskAutostart`, WinRT
`Windows.ApplicationModel.StartupTask` lewat PowerShell yang mewarisi identitas paket); di luar paket
tetap registri `HKCU\...\Run` (`WindowsAutostart`). Deteksi paket: `GetCurrentPackageFullName`
(`lib/features/background/data/msix_package.dart`).

### 3.4 Isian Partner Center

- **Privacy policy URL:** `https://<domain>/privacy` (wajib karena aplikasi memakai webcam & internet).
- **Pembayaran pihak ketiga:** aplikasi non-game boleh memakai Midtrans (Store Policy 10.8.2); tandai
  di Partner Center bahwa aplikasi memakai platform pembayaran pihak ketiga. Cek ulang teks kebijakan
  terbaru sebelum submit.
- **Age ratings:** isi kuesioner IARC (tanpa konten dewasa; ada pembelian dalam aplikasi; berbagi data
  dengan pihak ketiga = pembayaran & Saran AI).
- **Properties:** kategori *Health & fitness* (atau *Productivity*), dukungan kontak, "Requires: webcam"
  (disarankan).
- **Notes for certification:** sertakan akun uji (buat akun baru khusus reviewer di backend produksi,
  jangan akun seeder) dan jelaskan bahwa pembayaran mode demo memakai Midtrans Sandbox.

---

## 4. Checklist aset per platform

Teks: `store/description_id.md` & `store/description_en.md`. Aset & batas ukuran: `store/README.md`.

### itch.io

- [ ] Halaman proyek: *Kind of project* = Downloadable, klasifikasi *Tool*, harga $0 (kredit dibeli di aplikasi)
- [ ] Unggah `VisionGuard-1.0.0-android.apk` (tandai Android) dan `VisionGuard-Setup-1.0.0-x64.exe` / ZIP (tandai Windows)
- [ ] Ikon/cover 630×500 dari logo (`store/assets/icon_1024.png` sebagai dasar)
- [ ] Screenshot 3–5 (Windows & Android)
- [ ] Tagline + deskripsi panjang ID/EN
- [ ] Tautan kebijakan privasi `https://<domain>/privacy` di deskripsi
- [ ] Catatan "mode demo (Midtrans Sandbox)" bila masih berlaku
- [ ] ZIP/installer Windows berisi `libtensorflowlite_c-win.dll` & `dartcv.dll` (§2.0); `--diagnose-camera` lulus

### Uptodown

- [ ] Akun Uptodown Developer Console, klaim/daftarkan aplikasi `id.ac.itk.visionguard`
- [ ] APK release bertanda tangan keystore rilis (§1) — versionCode naik setiap pembaruan
- [ ] (Opsional) installer Windows `.exe`
- [ ] Ikon 512×512 (dari APK; `store/assets/icon_1024.png`)
- [ ] Screenshot ponsel (dan desktop bila Windows diunggah)
- [ ] Deskripsi singkat + panjang ID/EN
- [ ] URL kebijakan privasi
- [ ] Ikon launcher Android sudah diganti dari bawaan Flutter (§0.5)

### Microsoft Store

- [ ] Nama "VisionGuard" direservasi; identitas diisi di `msix_config` (§3.1)
- [ ] `visionguard.msix` dari `dart run msix:create --store` (§3.2) + uji sideload (§3.3), berisi `libtensorflowlite_c-win.dll` & `dartcv.dll`
- [ ] Logo paket (otomatis dari `logo_path`) + logo toko 1:1 300×300 (`store/assets/icon_300.png`)
- [ ] (Disarankan) poster 2:3 720×1080 & kotak 1:1 1080×1080
- [ ] Screenshot desktop ≥ 1366×768, min. 1 (disarankan 4–6)
- [ ] Description, Short description, Product features, Search terms (ID & EN)
- [ ] Privacy policy URL `https://<domain>/privacy`
- [ ] Opsi pembayaran pihak ketiga + kuesioner IARC + notes for certification (akun uji)
- [ ] `exe`/tray icon sudah diganti dari ikon bawaan Flutter (§0.5)

---

## 5. Setelah rilis

- Pantau `/admin` → Transaksi dan log backend untuk notifikasi Midtrans.
- Simpan hash/berkas rilis per versi di luar repo (folder `build/` di-ignore Git).
- Perbarui `ROADMAP.md` (catatan sesi) dan `HANDOFF.md` bila ada temuan saat sertifikasi toko.
