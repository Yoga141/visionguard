
import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv.dart' as cv;
import 'package:visionguard/core/constants/cv_constants.dart';
import 'package:visionguard/cv_engine/analysis_stats.dart';
import 'package:visionguard/cv_engine/camera_source.dart';
import 'package:visionguard/cv_engine/face_analyzer.dart';
import 'package:visionguard/cv_engine/face_mesh_geometry.dart';
import 'package:visionguard/cv_engine/frame_throttle.dart';
import 'package:visionguard/cv_engine/isolate_face_analyzer.dart';
import 'package:visionguard/cv_engine/windows_frame_grabber.dart';

/// Pengambil frame tiruan (tanpa kamera & tanpa OpenCV).
class FakeGrabber implements FrameGrabber {
  FakeGrabber({this.opens = true});
  final bool opens;
  int? openedIndex;
  int? openedFps;
  bool stopped = false;
  void Function(GrabbedFrame)? _onFrame;
  void Function(String)? _onLost;

  void push(GrabbedFrame f) => _onFrame?.call(f);
  void lose() => _onLost?.call('lost');

  @override
  String? get backendName => opens ? 'FAKE' : null;

  @override
  Future<bool> start({
    required int deviceIndex,
    required int fps,
    required void Function(GrabbedFrame frame) onFrame,
    void Function(String reason)? onLost,
  }) async {
    openedIndex = deviceIndex;
    openedFps = fps;
    _onFrame = onFrame;
    _onLost = onLost;
    return opens;
  }

  @override
  Future<void> stop() async => stopped = true;
}

const _usb = CameraDescription(
    name: 'USB Camera <\\\\?\\usb#vid>', lensDirection: CameraLensDirection.external, sensorOrientation: 0);
const _front = CameraDescription(
    name: 'Integrated Camera <\\\\?\\usb#int>', lensDirection: CameraLensDirection.front, sensorOrientation: 0);

GrabbedFrame _frame(DateTime t, {int w = 4, int h = 2}) =>
    GrabbedFrame(width: w, height: h, bgra: Uint8List(w * h * 4), timestamp: t);

void main() {
  group('Konversi frame OpenCV → BGRA (Windows)', () {
    test('kode cvtColor per jumlah kanal', () {
      expect(bgraConversionCode(3), cv.COLOR_BGR2BGRA);
      expect(bgraConversionCode(1), cv.COLOR_GRAY2BGRA);
      expect(bgraConversionCode(4), isNull);
      expect(() => bgraConversionCode(2), throwsArgumentError);
    });

    test('Mat BGR 3 kanal → BGRA rapat, urutan B,G,R dipertahankan, alfa 255', () {
      // 2×2: piksel (B,G,R) berbeda agar urutan kanal teruji.
      final mat = cv.Mat.fromList(2, 2, cv.MatType.CV_8UC3, [
        10, 20, 30, 40, 50, 60, //
        70, 80, 90, 100, 110, 120,
      ]);
      final t = DateTime(2026, 11, 29, 10);
      final f = decodeFrame(encodeFrame(mat, t))!;
      mat.dispose();
      expect((f.width, f.height), (2, 2));
      expect(f.timestamp, t);
      expect(f.bgra, [
        10, 20, 30, 255, 40, 50, 60, 255, //
        70, 80, 90, 255, 100, 110, 120, 255,
      ]);
      final img = f.toFrameImage();
      expect(img.format, PixelFormat.bgra8888);
      expect(img.rowStrides, [8]);
      expect(img.pixelStrides, [4]);
    });

    test('Mat abu-abu → BGRA dengan B=G=R', () {
      final mat = cv.Mat.fromList(1, 2, cv.MatType.CV_8UC1, [5, 200]);
      final f = decodeFrame(encodeFrame(mat, DateTime(2026)))!;
      mat.dispose();
      expect(f.bgra, [5, 5, 5, 255, 200, 200, 200, 255]);
    });

    test('ROI tidak kontinu (baris ber-padding) → disalin rapat', () {
      final big = cv.Mat.fromList(2, 3, cv.MatType.CV_8UC3, List<int>.generate(18, (i) => i));
      final roi = big.region(cv.Rect(1, 0, 2, 2)); // kolom 1..2
      expect(roi.isContinuous, isFalse);
      final f = decodeFrame(encodeFrame(roi, DateTime(2026)))!;
      expect((f.width, f.height), (2, 2));
      expect(f.bgra, [3, 4, 5, 255, 6, 7, 8, 255, 12, 13, 14, 255, 15, 16, 17, 255]);
      roi.dispose();
      big.dispose();
    });

    test('pesan bukan frame / ukuran salah → null', () {
      expect(decodeFrame(['opened', 'MSMF', 640, 480]), isNull);
      expect(decodeFrame(null), isNull);
    });

    test('frame BGRA dibaca sampleToTensor sebagai RGB', () {
      // 1×1 BGRA (B=10, G=20, R=30) → tensor RGB = 30, 20, 10.
      final img = FrameImage(
        width: 1,
        height: 1,
        format: PixelFormat.bgra8888,
        planes: [Uint8List.fromList([10, 20, 30, 255])],
        rowStrides: const [4],
        pixelStrides: const [4],
      );
      final out = Float32List(3);
      sampleToTensor(img, const Affine2(0, 0, 0, 0, 0, 0), 1, out, scale: 1, offset: 0);
      expect(out, [30, 20, 10]);
    });
  });

  group('FrameThrottle', () {
    int passed(int cameraFps, int target, {int seconds = 10}) {
      final th = FrameThrottle(target);
      final start = DateTime(2026);
      var n = 0;
      final step = 1000000 ~/ cameraFps;
      for (var us = 0; us < seconds * 1000000; us += step) {
        if (th.accept(start.add(Duration(microseconds: us)))) n++;
      }
      return n;
    }

    test('kamera 25 fps → target 15 fps tercapai (bukan 12,5)', () {
      expect(passed(25, 15) / 10, closeTo(15, 0.3));
    });

    test('kamera 30 fps → 10 fps (Android) dan 15 fps (desktop)', () {
      expect(passed(30, 10) / 10, closeTo(10, 0.3));
      expect(passed(30, 15) / 10, closeTo(15, 0.3));
    });

    test('kamera lebih lambat dari target → semua frame lolos, tanpa ledakan', () {
      expect(passed(10, 15), 100);
    });
  });

  group('CameraSource Windows (FrameGrabber)', () {
    test('memilih kamera depan, frame membawa piksel BGRA, pratinjau = frame dianalisis', () async {
      final g = FakeGrabber();
      final cam = CameraSource(
        platform: TargetPlatform.windows,
        allowSimulatedFrames: false,
        simulationOnly: false,
        grabberFactory: () => g,
        listCameras: () async => [_usb, _front],
      );
      final frames = <CameraFrame>[];
      final sub = cam.frames.listen(frames.add);
      await cam.start();
      expect(cam.failure, CameraFailure.none);
      expect(g.openedIndex, 1, reason: 'kamera depan = indeks 1');
      expect(g.openedFps, CvConstants.targetFpsDesktop);
      expect(cam.usingRealCamera, isTrue);
      expect(cam.streamingRealFrames, isTrue);
      expect(cam.cameraId, _front.name);
      expect(cam.grabberBackend, 'FAKE');

      g.push(_frame(DateTime(2026, 1, 1, 9)));
      await Future<void>.delayed(Duration.zero);
      expect(frames, hasLength(1));
      expect(frames.single.pixels, isNotNull);
      expect(frames.single.image, isNull);
      expect(frames.single.hasPixels, isTrue);
      expect(cam.previewFrame.value, isNull, reason: 'pratinjau hanya frame yang sudah dianalisis');
      cam.markAnalyzed(frames.single);
      expect(identical(cam.previewFrame.value, frames.single), isTrue);

      await cam.stop();
      expect(g.stopped, isTrue);
      expect(cam.previewFrame.value, isNull);
      await sub.cancel();
      await cam.dispose();
    });

    test('tidak ada kamera → noCamera, tanpa frame simulasi', () async {
      final cam = CameraSource(
        platform: TargetPlatform.windows,
        allowSimulatedFrames: false,
        simulationOnly: false,
        grabberFactory: FakeGrabber.new,
        listCameras: () async => const [],
      );
      final frames = <CameraFrame>[];
      final sub = cam.frames.listen(frames.add);
      await cam.start();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(cam.failure, CameraFailure.noCamera);
      expect(cam.simulatedFrames, isFalse);
      expect(frames, isEmpty);
      expect(cameraFailureMessage(CameraFailure.noCamera, platform: TargetPlatform.windows),
          contains('Kamera tidak ditemukan'));
      await sub.cancel();
      await cam.dispose();
    });

    test('kamera tidak bisa dibuka (dipakai aplikasi lain / privasi) → unavailable + pesan Windows', () async {
      final cam = CameraSource(
        platform: TargetPlatform.windows,
        allowSimulatedFrames: false,
        simulationOnly: false,
        grabberFactory: () => FakeGrabber(opens: false),
        listCameras: () async => [_front],
      );
      await cam.start();
      expect(cam.failure, CameraFailure.unavailable);
      expect(cam.usingRealCamera, isFalse);
      final msg = cameraFailureMessage(cam.failure, platform: TargetPlatform.windows);
      expect(msg, contains('dipakai aplikasi lain'));
      expect(msg, contains('Privasi & keamanan → Kamera'));
      await cam.dispose();
    });

    test('kamera putus di tengah jalan → event lost + failure unavailable', () async {
      final g = FakeGrabber();
      final cam = CameraSource(
        platform: TargetPlatform.windows,
        allowSimulatedFrames: false,
        simulationOnly: false,
        grabberFactory: () => g,
        listCameras: () async => [_front],
      );
      final lost = <CameraFailure>[];
      final sub = cam.lost.listen(lost.add);
      await cam.start();
      g.lose();
      await Future<void>.delayed(Duration.zero);
      expect(lost, [CameraFailure.unavailable]);
      expect(cam.failure, CameraFailure.unavailable);
      expect(cam.usingRealCamera, isFalse);
      await sub.cancel();
      await cam.dispose();
    });

    test('VG_SIMULATION (simulationOnly) → kamera tidak dibuka sama sekali', () async {
      var listed = false;
      final cam = CameraSource(
        platform: TargetPlatform.windows,
        allowSimulatedFrames: true,
        simulationOnly: true,
        grabberFactory: FakeGrabber.new,
        listCameras: () async {
          listed = true;
          return [_front];
        },
      );
      final first = cam.frames.first;
      await cam.start();
      final f = await first.timeout(const Duration(seconds: 2));
      expect(listed, isFalse);
      expect(f.hasPixels, isFalse);
      expect(cam.simulatedFrames, isTrue);
      expect(cam.cameraId, CameraSource.simulatedCameraId);
      await cam.dispose();
    });
  });

  group('IsolateFaceAnalyzer — protokol antar-isolate', () {
    test('frame BGRA → pesan → frame identik (byte, stride, rotasi)', () {
      final img = FrameImage(
        width: 2,
        height: 1,
        format: PixelFormat.bgra8888,
        planes: [Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8])],
        rowStrides: const [8],
        pixelStrides: const [4],
      );
      final (id, back, rot) = IsolateFaceAnalyzer.decodeRequest(IsolateFaceAnalyzer.encodeRequest(7, img, 90));
      expect(id, 7);
      expect(rot, 90);
      expect(back.format, PixelFormat.bgra8888);
      expect((back.width, back.height), (2, 1));
      expect(back.planes.single, [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(back.rowStrides, [8]);
      expect(back.pixelStrides, [4]);
    });

    test('hasil 478 landmark + yaw bolak-balik; tanpa wajah → noFace', () {
      final t = DateTime(2026, 11, 29);
      final lm = [for (var i = 0; i < CvConstants.landmarkCount; i++) Point2(i.toDouble(), i * 0.5)];
      final r = FaceFrameResult(faceDetected: true, landmarks: lm, yawDeg: -12.5, timestamp: t);
      final back = IsolateFaceAnalyzer.decodeResult(IsolateFaceAnalyzer.encodeResult(3, r), t);
      expect(back.faceDetected, isTrue);
      expect(back.landmarks, hasLength(CvConstants.landmarkCount));
      expect(back.landmarks[477].x, 477);
      expect(back.landmarks[477].y, 238.5);
      expect(back.yawDeg, -12.5);
      expect(back.timestamp, t);

      final none = IsolateFaceAnalyzer.decodeResult(
          IsolateFaceAnalyzer.encodeResult(4, FaceFrameResult.noFace(t)), t);
      expect(none.faceDetected, isFalse);
      expect(none.landmarks, isEmpty);
    });

    test('runtime TFLite Windows tidak ada → pesan jelas sebelum isolate dibuat', () {
      final sep = Platform.pathSeparator;
      final exe = Platform.isWindows ? r'C:\app\visionguard.exe' : '/app/visionguard.exe';
      final expectedDll = '${Platform.isWindows ? r'C:\app' : '/app'}${sep}libtensorflowlite_c-win.dll';
      expect(
        () => checkWindowsTfliteRuntime(executable: exe, exists: (_) => false),
        throwsA(isA<FaceAnalyzerUnavailableException>()
            .having((e) => e.message, 'message', contains('libtensorflowlite_c-win.dll'))),
      );
      String? asked;
      checkWindowsTfliteRuntime(
          executable: exe,
          exists: (p) {
            asked = p;
            return true;
          });
      // flutter_litert membuka DLL langsung dari folder exe (tanpa blobs\).
      expect(asked, expectedDll);
    });

    test('belum dimuat → noFace tanpa crash', () async {
      final a = IsolateFaceAnalyzer(checkRuntime: () {});
      final r = await a.analyze(CameraFrame(width: 1, height: 1, timestamp: DateTime(2026)));
      expect(r.faceDetected, isFalse);
      a.dispose();
    });

    test('UnavailableFaceAnalyzer: load melempar alasan, analyze noFace', () async {
      final a = UnavailableFaceAnalyzer('Model rusak.');
      await expectLater(a.load(), throwsA(isA<FaceAnalyzerUnavailableException>()));
      expect((await a.analyze(CameraFrame(width: 1, height: 1, timestamp: DateTime(2026)))).faceDetected,
          isFalse);
    });
  });

  group('AnalysisStats', () {
    test('15 frame/detik dengan latensi 40 ms', () {
      final s = AnalysisStats(window: const Duration(seconds: 5));
      final t0 = DateTime(2026);
      for (var i = 0; i < 75; i++) {
        s.record(t0.add(Duration(microseconds: i * 1000000 ~/ 15)), const Duration(milliseconds: 40));
      }
      expect(s.fps, closeTo(15, 0.1));
      expect(s.meanLatencyMs, closeTo(40, 0.01));
      expect(s.p95LatencyMs, closeTo(40, 0.01));
    });

    test('sampel lama di luar jendela dibuang', () {
      final s = AnalysisStats(window: const Duration(seconds: 1));
      final t0 = DateTime(2026);
      s.record(t0, const Duration(milliseconds: 500));
      s.record(t0.add(const Duration(seconds: 3)), const Duration(milliseconds: 10));
      s.record(t0.add(const Duration(milliseconds: 3100)), const Duration(milliseconds: 20));
      expect(s.count, 2);
      expect(s.meanLatencyMs, closeTo(15, 0.01));
    });
  });
}
