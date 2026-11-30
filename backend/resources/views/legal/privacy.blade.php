@php
    // Sumber isi: PRIVACY.md di root repo. Ubah keduanya bersamaan.
    $contact = config('visionguard.privacy.contact_email');
@endphp
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="description" content="Kebijakan privasi VisionGuard: frame kamera diproses di perangkat dan tidak pernah dikirim.">
    <title>Kebijakan Privasi · VisionGuard</title>
    <style>
        :root { --bg: #f4f6f8; --card: #fff; --text: #1d2730; --muted: #5b6b78; --accent: #1f7a6d; --border: #d9e0e6; --note: #e8f4f1; }
        @media (prefers-color-scheme: dark) {
            :root { --bg: #12171c; --card: #1b232b; --text: #e6edf3; --muted: #9fb0bf; --accent: #4cc3ae; --border: #2c3741; --note: #17302b; }
        }
        * { box-sizing: border-box; }
        body { margin: 0; background: var(--bg); color: var(--text); font: 16px/1.65 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
        main { max-width: 760px; margin: 0 auto; padding: 32px 16px 64px; }
        article { background: var(--card); border: 1px solid var(--border); border-radius: 12px; padding: 28px 24px; margin-bottom: 24px; }
        h1 { font-size: 1.6rem; line-height: 1.25; margin: 0 0 4px; }
        h2 { font-size: 1.1rem; margin: 28px 0 8px; color: var(--accent); }
        p, li { margin: 0 0 10px; }
        ul { padding-left: 20px; margin: 0 0 10px; }
        .meta { color: var(--muted); margin-bottom: 16px; }
        .note { background: var(--note); border-radius: 8px; padding: 12px 14px; }
        .lang { display: flex; gap: 12px; font-size: .95rem; margin-bottom: 16px; }
        a { color: var(--accent); }
        .table { width: 100%; overflow-x: auto; }
        table { border-collapse: collapse; width: 100%; font-size: .95rem; }
        th, td { border-bottom: 1px solid var(--border); padding: 8px 6px; text-align: left; vertical-align: top; }
        th { color: var(--muted); font-weight: 600; }
    </style>
</head>
<body>
<main>
    <nav class="lang"><a href="#id">Bahasa Indonesia</a><a href="#en">English</a></nav>

    <article id="id" lang="id">
        <h1>Kebijakan Privasi VisionGuard</h1>
        <p class="meta">Berlaku sejak {{ config('visionguard.privacy.effective_date') }}</p>
        <p>VisionGuard adalah aplikasi deteksi dini kelelahan mata digital untuk Windows dan Android. Kebijakan ini
            menjelaskan data apa yang diproses, di mana, untuk apa, dan cara menghapusnya. VisionGuard <strong>bukan</strong>
            alat medis dan tidak memberikan diagnosis.</p>

        <h2>1. Kamera — diproses di perangkat, tidak pernah dikirim</h2>
        <p class="note">Frame kamera hanya diproses <strong>di memori perangkat Anda</strong> untuk menghitung angka: laju kedipan,
            PERCLOS (persentase mata tertutup), perkiraan jarak wajah ke layar, dan skor kelelahan 0–100. Frame, foto, video, dan
            titik wajah (landmark) <strong>tidak pernah</strong> disimpan ke disk, log, atau cache, dan <strong>tidak pernah</strong>
            dikirim ke server kami, ke Gemini, maupun ke pihak lain.</p>
        <p>Indikator "kamera aktif" selalu tampil selama kamera menyala. Anda dapat menolak izin kamera; aplikasi tetap berjalan
            dalam <strong>Mode Timer</strong> (pengingat 20-20-20 tanpa kamera).</p>

        <h2>2. Data yang disimpan di perangkat</h2>
        <p>Basis data lokal berisi <strong>angka saja</strong>: kalibrasi (ambang mata &amp; focal length per kamera), sesi
            pemantauan, sampel metrik per 60 detik (dihapus otomatis setelah 30 hari), riwayat pengingat, ringkasan harian, dan
            pengaturan. Token login disimpan terenkripsi di penyimpanan aman sistem operasi. Tidak ada kolom gambar.</p>

        <h2>3. Data akun di server</h2>
        <div class="table">
            <table>
                <tr><th>Data</th><th>Isi</th><th>Tujuan</th></tr>
                <tr><td>Akun</td><td>nama, email, kata sandi (hash bcrypt), zona waktu, tanggal daftar</td><td>login, reset sandi, menentukan "hari" pemantauan</td></tr>
                <tr><td>Perangkat</td><td>platform, nama perangkat, waktu terakhir aktif</td><td>sesi login &amp; statistik per perangkat</td></tr>
                <tr><td>Hari pemantauan</td><td>tanggal, sumber (kuota gratis/kredit), perangkat</td><td>2 hari gratis per bulan &amp; pemakaian kredit</td></tr>
                <tr><td>Statistik harian</td><td>menit layar, rata-rata kedipan, jarak, skor, jumlah pengingat &amp; istirahat</td><td>grafik tren 7/30 hari &amp; sinkron antarperangkat</td></tr>
            </table>
        </div>
        <p>Statistik dikirim sebagai ringkasan angka per hari, bukan data mentah per frame. Alamat IP dipakai sementara untuk
            membatasi percobaan login (5 kali gagal → ditahan 5 menit) dan tidak disimpan di basis data akun.</p>

        <h2>4. Kredit &amp; pembayaran (Midtrans)</h2>
        <ul>
            <li>1 kredit = 1 Hari Pemantauan AI; ada 2 hari gratis per bulan. Saldo dihitung di server dari catatan mutasi kredit.</li>
            <li>Pembelian kredit diproses oleh <strong>Midtrans</strong> di browser. Kami mengirim ke Midtrans: kode order, nominal,
                nama paket, serta nama dan email Anda. Data kartu, e-wallet, atau rekening dimasukkan langsung di halaman Midtrans dan
                <strong>tidak</strong> kami terima.</li>
            <li>Kami menyimpan: kode order, paket, nominal, status, jenis pembayaran, dan waktu bayar.</li>
            <li>Selama <strong>mode demo</strong>, pembayaran memakai Midtrans Sandbox (tidak ada uang sungguhan) dan halaman Kredit
                menampilkan label "Mode demo".</li>
        </ul>

        <h2>5. Saran AI (Google Gemini)</h2>
        <p>Opsional, hanya saat Anda menekan tombolnya. Aplikasi mengirim ke server kami <strong>hanya angka ringkasan</strong>
            (skor kelelahan, laju kedipan, PERCLOS, jarak, menit layar). Server meneruskannya ke <strong>Google Gemini API</strong>
            untuk membuat 2–3 saran singkat. Nama, email, ID pengguna, gambar, dan landmark wajah <strong>tidak</strong> dikirim.
            Server tidak menyimpan permintaan maupun jawaban AI; hanya penghitung batas pemakaian (10 permintaan/jam) yang disimpan
            sementara.</p>

        <h2>6. Email</h2>
        <p>Email hanya dipakai untuk tautan reset kata sandi (berlaku 60 menit). Tidak ada email pemasaran.</p>

        <h2>7. Yang tidak kami lakukan</h2>
        <p>Tidak ada iklan, pelacak analitik, atau SDK pembuat profil pengguna. Data tidak dijual dan tidak dibagikan selain kepada
            Midtrans (pembayaran) dan Google Gemini (angka Saran AI) seperti di atas, atau bila diwajibkan hukum.</p>

        <h2>8. Keamanan</h2>
        <p>Komunikasi aplikasi ↔ server memakai HTTPS (TLS). Kata sandi disimpan sebagai hash bcrypt. Kredit pembelian hanya
            ditambahkan setelah notifikasi Midtrans terverifikasi tanda tangan digitalnya.</p>

        <h2>9. Menghapus akun &amp; data</h2>
        <ul>
            <li><strong>Dari aplikasi:</strong> Pengaturan → <strong>Hapus akun</strong> → masukkan kata sandi → konfirmasi.</li>
            <li>Server langsung menghapus akun, daftar perangkat, statistik harian, dan semua token login. Catatan transaksi (order,
                mutasi kredit, hari pemantauan) <strong>dilepaskan dari identitas Anda</strong> (anonim) untuk pembukuan.
                <strong>Sisa kredit hilang.</strong></li>
            <li>Semua data lokal (kalibrasi, sesi, metrik, pengaturan) ikut dihapus dari perangkat. Uninstall lewat Android, Microsoft Store, atau
                installer Windows juga menghapus basis data lokal (versi ZIP: hapus folder <code>%APPDATA%\id.ac.itk\VisionGuard</code>).</li>
            <li>Bila tidak dapat masuk ke aplikasi, kirim permintaan hapus akun ke kontak di bawah dari email yang terdaftar.</li>
        </ul>

        <h2>10. Hak Anda &amp; penyimpanan</h2>
        <p>Sesuai UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi, Anda dapat meminta akses, koreksi, atau penghapusan data.
            Data akun disimpan selama akun aktif; sampel metrik lokal dihapus otomatis setelah 30 hari. Aplikasi tidak ditujukan
            untuk anak di bawah 13 tahun.</p>

        <h2>11. Kontak &amp; perubahan</h2>
        <p>Kontak pengelola data:
            @if ($contact)
                <a href="mailto:{{ $contact }}">{{ $contact }}</a>.
            @else
                gunakan kontak pengembang di halaman toko tempat Anda mengunduh VisionGuard.
            @endif
            Perubahan kebijakan diumumkan di halaman ini dengan tanggal berlaku baru.</p>
    </article>

    <article id="en" lang="en">
        <h1>VisionGuard Privacy Policy</h1>
        <p class="meta">Effective {{ config('visionguard.privacy.effective_date_en') }}</p>
        <p>VisionGuard is an early digital eye-strain detection app for Windows and Android. It is <strong>not</strong> a medical
            device and does not provide diagnoses.</p>

        <h2>1. Camera — processed on your device, never sent</h2>
        <p class="note">Camera frames are processed only in <strong>device memory</strong> to compute numbers (blink rate, PERCLOS,
            estimated face-to-screen distance, fatigue score 0–100). Frames, photos, video, and face landmarks are
            <strong>never</strong> written to disk, logs, or cache and <strong>never</strong> sent to our server, Gemini, or anyone
            else.</p>
        <p>A "camera active" indicator is always shown. Without camera permission the app runs in Timer Mode (20-20-20 reminders).</p>

        <h2>2. On-device data</h2>
        <p>A local database holds numbers only: calibration, sessions, 60-second metric samples (auto-deleted after 30 days),
            reminder history, daily summaries, and settings. The login token is stored encrypted in the OS secure storage.</p>

        <h2>3. Account data on our server</h2>
        <p>Name, email, bcrypt password hash, time zone, sign-up date; devices (platform, device name, last seen); monitoring days
            (date, free/credit); daily statistics (screen minutes, average blink rate, distance, score, reminder and break counts).
            IP addresses are used transiently to rate-limit logins and are not stored with your account.</p>

        <h2>4. Credits &amp; payments (Midtrans)</h2>
        <p>Credits are bought through <strong>Midtrans</strong> in your browser. We send Midtrans the order code, amount, package
            name, and your name and email. Card, e-wallet, or bank details are entered on Midtrans' page and are
            <strong>not</strong> received by us. We store order code, package, amount, status, payment type, and payment time. In
            <strong>demo mode</strong> payments use the Midtrans Sandbox (no real money) and the Credits screen shows a "Demo mode"
            label.</p>

        <h2>5. AI Advice (Google Gemini)</h2>
        <p>Optional, only when you tap it. Only summary numbers (fatigue score, blink rate, PERCLOS, distance, screen minutes) are
            sent via our server to the Google Gemini API. No name, email, user ID, images, or landmarks. Prompts and answers are not
            stored.</p>

        <h2>6. Email, ads, and sharing</h2>
        <p>Email is used only for password-reset links. No ads, no analytics trackers, no sale of data. Data is shared only with
            Midtrans (payments) and Google Gemini (AI Advice numbers) as described, or when required by law.</p>

        <h2>7. Security</h2>
        <p>HTTPS/TLS, bcrypt password hashing, and signature-verified payment notifications.</p>

        <h2>8. Deleting your account</h2>
        <p>In the app: Settings → <strong>Delete account</strong> → enter your password → confirm. The server deletes your account,
            devices, daily statistics, and all tokens; transaction records (orders, credit ledger, monitoring days) are
            <strong>anonymized</strong> for bookkeeping. Remaining credits are lost. All local data is wiped from the device; uninstalling via Android, Microsoft Store, or the Windows installer also
            removes the local database. If you
            cannot sign in, email the contact below from your registered address.</p>

        <h2>9. Your rights &amp; contact</h2>
        <p>You may request access, correction, or deletion under Indonesia's Personal Data Protection Law (Law No. 27 of 2022). Not
            intended for children under 13. Contact:
            @if ($contact)
                <a href="mailto:{{ $contact }}">{{ $contact }}</a>.
            @else
                use the developer contact on the store page where you downloaded VisionGuard.
            @endif
            Changes are published on this page with a new effective date.</p>
    </article>
</main>
</body>
</html>
