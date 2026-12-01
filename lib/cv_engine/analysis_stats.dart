import 'dart:collection';

/// Statistik bergulir analisis frame: laju (fps) dan latensi frame → hasil
/// (waktu tunggu + inferensi). Hanya angka; tidak menyimpan frame.
class AnalysisStats {
  AnalysisStats({this.window = const Duration(seconds: 5)});

  final Duration window;
  final _samples = Queue<({DateTime at, Duration latency})>();

  /// Satu frame selesai dianalisis pada [at]; [latency] = [at] − waktu ambil frame.
  void record(DateTime at, Duration latency) {
    _samples.addLast((at: at, latency: latency));
    final cutoff = at.subtract(window);
    while (_samples.isNotEmpty && _samples.first.at.isBefore(cutoff)) {
      _samples.removeFirst();
    }
  }

  int get count => _samples.length;

  /// Frame teranalisis per detik di jendela terakhir (0 bila < 2 sampel).
  double get fps {
    if (_samples.length < 2) return 0;
    final span = _samples.last.at.difference(_samples.first.at).inMicroseconds;
    return span <= 0 ? 0 : (_samples.length - 1) * Duration.microsecondsPerSecond / span;
  }

  /// Rata-rata latensi (ms) di jendela terakhir.
  double get meanLatencyMs {
    if (_samples.isEmpty) return 0;
    final total = _samples.fold<int>(0, (a, s) => a + s.latency.inMicroseconds);
    return total / _samples.length / 1000;
  }

  /// Latensi persentil-95 (ms).
  double get p95LatencyMs {
    if (_samples.isEmpty) return 0;
    final sorted = [for (final s in _samples) s.latency.inMicroseconds]..sort();
    return sorted[((sorted.length - 1) * 0.95).round()] / 1000;
  }

  void reset() => _samples.clear();
}
