import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'camera_source.dart';
import 'dummy_face_analyzer.dart';
import 'face_analyzer.dart';
import 'isolate_face_analyzer.dart';
import 'mediapipe_face_analyzer.dart';
import 'simulation_mode.dart';

/// Satu CameraSource untuk seluruh aplikasi (kamera hanya boleh dipakai satu
/// pihak dalam satu waktu).
final cameraSourceProvider = Provider<CameraSource>((ref) {
  final source = CameraSource();
  ref.onDispose(source.dispose);
  return source;
});

/// Analyzer yang dipakai aplikasi. Bawaan [DummyFaceAnalyzer] (hanya untuk
/// test); `main.dart` selalu meng-override dengan hasil [selectFaceAnalyzer].
final faceAnalyzerProvider = Provider<FaceAnalyzer>((ref) {
  final analyzer = DummyFaceAnalyzer();
  ref.onDispose(analyzer.dispose);
  return analyzer;
});

/// Batas waktu memuat model; lewat → analyzer dianggap tidak tersedia.
const modelLoadTimeout = Duration(seconds: 15);

/// Pemilihan analyzer (DOCS_SPEC §16 #39):
/// - `flutter test` atau `VG_SIMULATION=true` (debug/profile) → [DummyFaceAnalyzer];
/// - Windows → [IsolateFaceAnalyzer] (MediaPipe, seluruh pipeline di isolate);
/// - Android/iOS → [MediaPipeFaceAnalyzer] (inferensi di [IsolateInterpreter]);
/// - model/runtime gagal dimuat atau platform lain → [UnavailableFaceAnalyzer]
///   berisi alasan: UI menampilkan error, **tidak** beralih ke simulasi.
/// Tidak pernah melempar error.
Future<FaceAnalyzer> selectFaceAnalyzer({
  TargetPlatform? platform,
  bool? underTest,
  bool? simulation,
  FaceAnalyzer Function()? createMediaPipe,
}) async {
  final p = platform ?? defaultTargetPlatform;
  if (underTest ?? isUnderFlutterTest) return DummyFaceAnalyzer();
  if (simulation ?? simulationRequested()) return DummyFaceAnalyzer(reason: 'VG_SIMULATION (debug)');
  final create = createMediaPipe ??
      switch (p) {
        TargetPlatform.windows => () => IsolateFaceAnalyzer(checkRuntime: checkWindowsTfliteRuntime),
        TargetPlatform.android || TargetPlatform.iOS => MediaPipeFaceAnalyzer.new,
        _ => null,
      };
  if (create == null) {
    return UnavailableFaceAnalyzer('Deteksi wajah belum didukung di platform ini.');
  }
  final mp = create();
  try {
    await mp.load().timeout(modelLoadTimeout);
    return mp;
  } catch (e) {
    debugPrint('MediaPipe gagal dimuat: $e');
    mp.dispose();
    return UnavailableFaceAnalyzer(e is FaceAnalyzerUnavailableException
        ? e.message
        : e is TimeoutException
            ? 'Model deteksi wajah terlalu lama dimuat.'
            : 'Model deteksi wajah gagal dimuat.');
  }
}
