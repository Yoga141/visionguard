import 'dart:async';

import '../core/perf/process_cpu.dart';
import 'analysis_stats.dart';
import 'blink_analyzer.dart';
import 'camera_source.dart';
import 'face_analyzer.dart';

/// Hasil `visionguard.exe --diagnose-camera`: hanya angka & nama (tanpa frame).
class CameraDiagnosticsReport {
  String analyzer = '-';
  String? analyzerError;
  CameraFailure cameraFailure = CameraFailure.none;
  String? cameraId;
  String? backend;
  int frameWidth = 0;
  int frameHeight = 0;
  Duration measured = Duration.zero;
  int framesCaptured = 0;
  int framesAnalyzed = 0;
  int framesWithFace = 0;
  int landmarksPerFace = 0;
  double? meanEar;
  double captureFps = 0;
  double analysisFps = 0;
  double meanLatencyMs = 0;
  double p95LatencyMs = 0;
  double? cpuPercent;

  bool get cameraOpened => cameraFailure == CameraFailure.none && framesCaptured > 0;
  bool get landmarksDetected => framesWithFace > 0 && landmarksPerFace >= 478;

  /// Latensi pengingat terburuk: hasil frame (p95) + detak RuleEngine 1 dtk (KNR-03).
  double get worstReminderLatencyMs => p95LatencyMs + 1000;

  String toText() {
    String f(double v) => v.toStringAsFixed(1);
    return [
      'VisionGuard diagnosis kamera',
      'analyzer=$analyzer${analyzerError == null ? '' : ' ERROR: $analyzerError'}',
      'camera_failure=${cameraFailure.name} camera_id=${cameraId ?? '-'} backend=${backend ?? '-'}',
      'frame=${frameWidth}x$frameHeight durasi_ukur_s=${f(measured.inMilliseconds / 1000)}',
      'frame_diambil=$framesCaptured fps_ambil=${f(captureFps)}',
      'frame_dianalisis=$framesAnalyzed fps_analisis=${f(analysisFps)}',
      'frame_wajah=$framesWithFace landmark_per_wajah=$landmarksPerFace '
          'ear_rata2=${meanEar?.toStringAsFixed(3) ?? '-'}',
      'latensi_ms rata2=${f(meanLatencyMs)} p95=${f(p95LatencyMs)} '
          'pengingat_terburuk_ms=${f(worstReminderLatencyMs)}',
      'cpu_proses_persen=${cpuPercent == null ? '-' : f(cpuPercent!)}',
      'HASIL kamera_terbuka=$cameraOpened landmark_terdeteksi=$landmarksDetected',
    ].join('\n');
  }
}

/// Menyalakan [camera] + [analyzer] selama [warmup] + [duration] dan mengukur
/// laju ambil/analisis, latensi, deteksi landmark, dan CPU proses. Pola
/// analisis sama dengan Pemantauan AI: frame dibuang selama analisis berjalan.
Future<CameraDiagnosticsReport> runCameraDiagnostics({
  required CameraSource camera,
  required FaceAnalyzer analyzer,
  Duration warmup = const Duration(seconds: 3),
  Duration duration = const Duration(seconds: 20),
}) async {
  final r = CameraDiagnosticsReport()..analyzer = analyzer.name;
  try {
    await analyzer.load();
  } catch (e) {
    r.analyzerError = '$e';
  }
  await camera.start();
  r.cameraFailure = camera.failure;
  r.cameraId = camera.cameraId;
  r.backend = camera.grabberBackend;
  if (camera.failure != CameraFailure.none) {
    await camera.stop();
    return r;
  }

  final stats = AnalysisStats(window: duration + warmup);
  var measuring = false;
  var busy = false;
  var earSum = 0.0;
  var earCount = 0;
  DateTime? firstCapture;
  DateTime? lastCapture;
  final sub = camera.frames.listen((frame) async {
    if (!measuring) return;
    r.framesCaptured++;
    firstCapture ??= frame.timestamp;
    lastCapture = frame.timestamp;
    r.frameWidth = frame.width;
    r.frameHeight = frame.height;
    if (busy || r.analyzerError != null) return;
    busy = true;
    try {
      final res = await analyzer.analyze(frame);
      final now = DateTime.now();
      stats.record(now, now.difference(frame.timestamp));
      r.framesAnalyzed++;
      if (res.faceDetected) {
        r.framesWithFace++;
        r.landmarksPerFace = res.landmarks.length;
        if (BlinkAnalyzer.isValidFrame(res)) {
          earSum += BlinkAnalyzer.averageEar(res.landmarks);
          earCount++;
        }
      }
    } finally {
      busy = false;
    }
  });

  await Future<void>.delayed(warmup);
  final cpu0 = processCpuTime();
  final wall0 = DateTime.now();
  measuring = true;
  await Future<void>.delayed(duration);
  measuring = false;
  final wall = DateTime.now().difference(wall0);
  final cpu1 = processCpuTime();
  await sub.cancel();
  await camera.stop();

  r.measured = wall;
  if (firstCapture != null && lastCapture != null && r.framesCaptured > 1) {
    final span = lastCapture!.difference(firstCapture!).inMicroseconds;
    if (span > 0) r.captureFps = (r.framesCaptured - 1) * Duration.microsecondsPerSecond / span;
  }
  r.analysisFps = stats.fps;
  r.meanLatencyMs = stats.meanLatencyMs;
  r.p95LatencyMs = stats.p95LatencyMs;
  r.meanEar = earCount == 0 ? null : earSum / earCount;
  if (cpu0 != null && cpu1 != null) r.cpuPercent = cpuPercent(cpu1 - cpu0, wall);
  return r;
}
