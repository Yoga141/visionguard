/// Membatasi aliran frame ke [fps] tanpa "terjebak" di kelipatan interval
/// kamera.
///
/// Pembatas naif (`now - last < interval` → buang) pada kamera 25 fps dengan
/// target 15 fps hanya meloloskan tiap frame ke-2 (12,5 fps), karena frame
/// datang tiap 40 ms. Di sini jadwal berikutnya dihitung dari jadwal
/// sebelumnya (bukan dari waktu frame), sehingga rata-rata tetap [fps] selama
/// kamera cukup cepat. Bila frame terlambat jauh, jadwal tidak menumpuk
/// (tidak ada "utang" frame yang dikirim beruntun).
class FrameThrottle {
  FrameThrottle(int fps)
      : assert(fps > 0),
        interval = Duration(microseconds: Duration.microsecondsPerSecond ~/ fps);

  final Duration interval;
  DateTime? _next;

  /// true bila frame pada [now] boleh diteruskan.
  bool accept(DateTime now) {
    final next = _next;
    if (next != null && now.isBefore(next)) return false;
    final base = next == null || now.difference(next) > interval ? now : next;
    _next = base.add(interval);
    return true;
  }

  void reset() => _next = null;
}
