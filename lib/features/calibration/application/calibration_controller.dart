import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/cv_constants.dart';
import '../../../cv_engine/blink_analyzer.dart';
import '../../../cv_engine/camera_source.dart';
import '../../../cv_engine/cv_providers.dart';
import '../../../cv_engine/distance_estimator.dart';
import '../../../cv_engine/face_analyzer.dart';
import '../data/calibration_repository.dart';

/// [error]: kamera tidak bisa dipakai atau deteksi wajah tidak tersedia;
/// pesan menjelaskan penyebabnya dan halaman menawarkan "Coba lagi".
enum CalibrationStep { idle, preparing, error, ready, eyeRecording, eyeDone, distanceRecording, done }

class CalibrationState {
  final CalibrationStep step;
  final double progress; // 0..1 untuk langkah yang sedang berjalan
  final double? baselineEar;
  final double? focalLengthPx;
  final bool focalIsEstimated; // true jika kalibrasi jarak dilewati
  final double? liveEar;
  final bool faceDetected;
  /// true hanya jika kamera asli benar-benar menyala.
  final bool usingRealCamera;
  /// true bila frame tiruan dipakai (hanya test / `VG_SIMULATION` debug).
  final bool simulated;
  /// Kamera tempat [baselineEar] & [focalLengthPx] diukur (KLB-04).
  final String? cameraId;
  final String? message;

  const CalibrationState({
    this.step = CalibrationStep.idle,
    this.progress = 0,
    this.baselineEar,
    this.focalLengthPx,
    this.focalIsEstimated = false,
    this.liveEar,
    this.faceDetected = false,
    this.usingRealCamera = false,
    this.simulated = false,
    this.cameraId,
    this.message,
  });

  bool get isComplete => baselineEar != null && focalLengthPx != null;
  /// τ = [tauFactor] × baseline; faktor mengikuti sensitivitas di Pengaturan.
  double? tauFor(double tauFactor) => baselineEar == null ? null : tauFactor * baselineEar!;

  CalibrationState copyWith({
    CalibrationStep? step,
    double? progress,
    double? baselineEar,
    double? focalLengthPx,
    bool? focalIsEstimated,
    double? liveEar,
    bool? faceDetected,
    bool? usingRealCamera,
    bool? simulated,
    String? cameraId,
    String? message,
  }) =>
      CalibrationState(
        step: step ?? this.step,
        progress: progress ?? this.progress,
        baselineEar: baselineEar ?? this.baselineEar,
        focalLengthPx: focalLengthPx ?? this.focalLengthPx,
        focalIsEstimated: focalIsEstimated ?? this.focalIsEstimated,
        liveEar: liveEar ?? this.liveEar,
        faceDetected: faceDetected ?? this.faceDetected,
        usingRealCamera: usingRealCamera ?? this.usingRealCamera,
        simulated: simulated ?? this.simulated,
        cameraId: cameraId ?? this.cameraId,
        message: message ?? this.message,
      );
}

final calibrationControllerProvider =
    NotifierProvider<CalibrationController, CalibrationState>(CalibrationController.new);

/// CalibrationService (SDD 4.1, DFD Level 2 Proses 2.0, UC-07 & UC-08).
///
/// Hasil kalibrasi disimpan ke SQLite (tabel `calibrations`, D3) per kamera
/// dan dimuat kembali saat aplikasi dibuka ([restoreSaved]).
class CalibrationController extends Notifier<CalibrationState> {
  StreamSubscription<CameraFrame>? _sub;
  bool _busy = false;
  final List<double> _earSamples = [];
  final List<double> _irisSamples = [];
  DateTime? _stepStart;
  int _lastFrameWidth = CvConstants.frameWidth;

  CameraSource get _camera => ref.read(cameraSourceProvider);
  FaceAnalyzer get _analyzer => ref.read(faceAnalyzerProvider);
  CalibrationRepository get _repo => ref.read(calibrationRepositoryProvider);

  static double get referenceDistanceMm {
    final isMobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return isMobile ? CvConstants.refDistanceMobileMm : CvConstants.refDistanceDesktopMm;
  }

  @override
  CalibrationState build() {
    ref.onDispose(() => _sub?.cancel());
    return const CalibrationState();
  }

  /// Dipanggil saat aplikasi dibuka: memuat kalibrasi terbaru untuk kamera
  /// yang akan dipakai, sehingga pengguna tidak perlu kalibrasi ulang.
  /// [cameraId] hanya untuk test; default kamera yang akan dipakai [CameraSource].
  Future<void> restoreSaved({String? cameraId}) async =>
      _loadFor(cameraId ?? await CameraSource.resolveCameraId());

  Future<bool> _loadFor(String cameraId) async {
    try {
      final saved = await _repo.latestFor(cameraId);
      if (saved == null) return false;
      state = CalibrationState(
        step: CalibrationStep.done,
        baselineEar: saved.earBaseline,
        focalLengthPx: saved.focalPx,
        usingRealCamera: state.usingRealCamera,
        cameraId: cameraId,
        message: 'Memakai kalibrasi tersimpan.',
      );
      return true;
    } catch (e) {
      debugPrint('Gagal memuat kalibrasi: $e');
      return false;
    }
  }

  Future<void> _persist() async {
    final s = state;
    if (!s.isComplete) return;
    final cameraId = _camera.cameraId;
    state = s.copyWith(cameraId: cameraId);
    try {
      await _repo.save(cameraId: cameraId, earBaseline: s.baselineEar!, focalPx: s.focalLengthPx!);
    } catch (e) {
      debugPrint('Gagal menyimpan kalibrasi: $e');
    }
  }

  Future<void> startCamera() async {
    if (_sub != null) return;
    state = state.copyWith(step: CalibrationStep.preparing, message: 'Menyiapkan kamera dan model...');
    try {
      await _analyzer.load();
    } catch (e) {
      state = state.copyWith(
          step: CalibrationStep.error, message: 'Deteksi wajah tidak dapat dijalankan: $e');
      return;
    }
    await _camera.start();
    if (_camera.failure != CameraFailure.none && !_camera.simulatedFrames) {
      // Kamera tidak ada / izin ditolak / dipakai aplikasi lain: pesan jelas,
      // tanpa beralih ke frame tiruan.
      final failure = _camera.failure;
      await _camera.stop();
      state = state.copyWith(
        step: CalibrationStep.error,
        usingRealCamera: false,
        message: cameraFailureMessage(failure),
      );
      return;
    }
    _sub = _camera.frames.listen(_onFrame);

    // KLB-04: kalibrasi milik kamera lain → pakai kalibrasi kamera ini bila
    // ada, selain itu minta kalibrasi ulang.
    final cameraId = _camera.cameraId;
    var cameraChanged = false;
    if (state.cameraId != null && state.cameraId != cameraId && !await _loadFor(cameraId)) {
      cameraChanged = true;
      state = const CalibrationState(step: CalibrationStep.preparing);
    }

    state = state.copyWith(
      step: state.isComplete
          ? CalibrationStep.done
          : state.baselineEar == null
              ? CalibrationStep.ready
              : CalibrationStep.eyeDone,
      usingRealCamera: _camera.usingRealCamera,
      simulated: _camera.simulatedFrames,
      message: cameraChanged
          ? 'Kamera berbeda terdeteksi. Lakukan kalibrasi ulang.'
          : _camera.simulatedFrames
              ? 'Mode simulasi (test/debug): frame tiruan, tanpa kamera.'
              : 'Kamera aktif. Posisikan wajah di tengah layar.',
    );
  }

  /// Setelah [CalibrationStep.error]: coba buka kamera & model lagi.
  Future<void> retryCamera() async {
    await stopCamera();
    state = state.copyWith(step: CalibrationStep.idle);
    await startCamera();
  }

  Future<void> stopCamera() async {
    await _sub?.cancel();
    _sub = null;
    await _camera.stop();
    state = state.copyWith(usingRealCamera: false, simulated: false);
  }

  void startEyeCalibration() {
    _earSamples.clear();
    _stepStart = DateTime.now();
    state = state.copyWith(
      step: CalibrationStep.eyeRecording,
      progress: 0,
      message: 'Tatap layar seperti biasa selama 10 detik...',
    );
  }

  void startDistanceCalibration() {
    _irisSamples.clear();
    _stepStart = DateTime.now();
    state = state.copyWith(
      step: CalibrationStep.distanceRecording,
      progress: 0,
      message: 'Tahan posisi pada jarak ${(referenceDistanceMm / 10).round()} cm...',
    );
  }

  /// UC-08 alur alternatif 2: f diperkirakan dari FOV kamera 60°.
  void skipDistanceCalibration() {
    state = state.copyWith(
      step: CalibrationStep.done,
      focalLengthPx: DistanceEstimator.fallbackFocal(_lastFrameWidth),
      focalIsEstimated: true,
      message: 'Kalibrasi jarak dilewati (akurasi lebih rendah).',
    );
    _persist();
  }

  void reset() {
    _earSamples.clear();
    _irisSamples.clear();
    state = CalibrationState(
      step: _sub == null ? CalibrationStep.idle : CalibrationStep.ready,
      usingRealCamera: _camera.usingRealCamera,
      simulated: _camera.simulatedFrames,
    );
  }

  Future<void> _onFrame(CameraFrame frame) async {
    if (_busy) return; // buang frame jika analisis sebelumnya belum selesai
    _busy = true;
    try {
      _lastFrameWidth = frame.width;
      final result = await _analyzer.analyze(frame);
      if (_sub == null) return; // kamera dimatikan selama analisis
      _camera.markAnalyzed(frame);
      final valid = BlinkAnalyzer.isValidFrame(result);
      final ear = valid ? BlinkAnalyzer.averageEar(result.landmarks) : null;
      state = state.copyWith(liveEar: ear, faceDetected: valid);

      switch (state.step) {
        case CalibrationStep.eyeRecording:
          if (ear != null) _earSamples.add(ear);
          _tickEye();
        case CalibrationStep.distanceRecording:
          if (valid) _irisSamples.add(DistanceEstimator.irisWidthPx(result.landmarks));
          _tickDistance();
        default:
          break;
      }
    } finally {
      _busy = false;
    }
  }

  void _tickEye() {
    final elapsed = DateTime.now().difference(_stepStart!);
    final total = CvConstants.eyeCalibrationDuration;
    state = state.copyWith(progress: (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0));
    if (elapsed < total) return;

    if (_earSamples.length < 20) {
      // UC-07 alur alternatif: wajah tidak terdeteksi → ulangi
      state = state.copyWith(
        step: CalibrationStep.ready,
        progress: 0,
        message: 'Wajah kurang terdeteksi. Perbaiki pencahayaan lalu ulangi.',
      );
      return;
    }
    // Baseline EAR = median selama 10 detik (median tahan terhadap kedipan).
    final baseline = BlinkAnalyzer.median(_earSamples);
    state = state.copyWith(
      step: CalibrationStep.eyeDone,
      progress: 1,
      baselineEar: baseline,
      message: 'Kalibrasi mata selesai.',
    );
  }

  void _tickDistance() {
    final elapsed = DateTime.now().difference(_stepStart!);
    final total = CvConstants.distanceCalibrationDuration;
    state = state.copyWith(progress: (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0));
    if (elapsed < total) return;

    if (_irisSamples.length < 10) {
      state = state.copyWith(
        step: CalibrationStep.eyeDone,
        progress: 0,
        message: 'Posisi belum stabil. Ulangi pengukuran.',
      );
      return;
    }
    final irisPx = BlinkAnalyzer.median(_irisSamples);
    final f = DistanceEstimator.focalFromCalibration(irisPx, referenceDistanceMm);
    state = state.copyWith(
      step: CalibrationStep.done,
      progress: 1,
      focalLengthPx: f,
      focalIsEstimated: false,
      message: 'Kalibrasi berhasil!',
    );
    _persist();
  }
}
