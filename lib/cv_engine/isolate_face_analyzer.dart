import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'camera_source.dart';
import 'face_analyzer.dart';
import 'face_mesh_geometry.dart';
import 'mediapipe_face_analyzer.dart';

/// Model/runtime deteksi wajah tidak bisa dimuat. [message] siap ditampilkan.
class FaceAnalyzerUnavailableException implements Exception {
  final String message;
  const FaceAnalyzerUnavailableException(this.message);
  @override
  String toString() => message;
}

/// Pengganti analyzer saat MediaPipe tidak bisa dimuat di build release:
/// [load] selalu melempar [FaceAnalyzerUnavailableException] berisi alasan,
/// sehingga Dashboard/Kalibrasi menampilkan error yang jelas dan **tidak**
/// beralih ke data tiruan.
class UnavailableFaceAnalyzer implements FaceAnalyzer {
  UnavailableFaceAnalyzer(this.reason);
  final String reason;

  @override
  String get name => 'Deteksi wajah tidak tersedia';

  @override
  Future<void> load() async => throw FaceAnalyzerUnavailableException(reason);

  @override
  Future<FaceFrameResult> analyze(CameraFrame frame) async => FaceFrameResult.noFace(frame.timestamp);

  @override
  void dispose() {}
}

/// Lokasi runtime LiteRT/TFLite yang dibuka `flutter_litert` di Windows:
/// `<folder exe>/libtensorflowlite_c-win.dll`. DLL dibundel plugin itu sendiri
/// (bundled libraries CMake), tidak ada lagi salinan manual `blobs/`.
const windowsTfliteRelativePath = 'libtensorflowlite_c-win.dll';

/// Memastikan runtime TFLite ada sebelum isolate pekerja mencoba memuatnya
/// (DynamicLibrary.open yang gagal hanya memberi pesan Win32 yang samar).
/// [executable]/[exists] hanya untuk test.
void checkWindowsTfliteRuntime({String? executable, bool Function(String path)? exists}) {
  final exe = executable ?? Platform.resolvedExecutable;
  final dir = File(exe).parent.path;
  final path = '$dir${Platform.pathSeparator}${windowsTfliteRelativePath.replaceAll('/', Platform.pathSeparator)}';
  if (!(exists ?? (p) => File(p).existsSync())(path)) {
    throw const FaceAnalyzerUnavailableException(
        'Runtime TFLite (libtensorflowlite_c-win.dll) tidak ada di folder aplikasi. '
        'Instal ulang VisionGuard; pengembang: lihat RELEASE.md bagian Windows.');
  }
}

/// [FaceAnalyzer] yang menjalankan [MediaPipeFaceAnalyzer] **seluruhnya** di
/// isolate pekerja (Windows): sampling ROI ke tensor, BlazeFace, Face Mesh,
/// dan pelacakan ROI. Isolate UI hanya mengirim byte frame (dipindah lewat
/// [TransferableTypedData]) dan menerima 478 titik + yaw, sehingga UI tidak
/// tersendat oleh pemrosesan per frame. Frame tidak disimpan di mana pun.
class IsolateFaceAnalyzer implements FaceAnalyzer {
  IsolateFaceAnalyzer({
    Future<Uint8List> Function(String asset)? loadAsset,
    void Function()? checkRuntime,
  })  : _loadAsset = loadAsset ?? _bundleBytes,
        _checkRuntime = checkRuntime ??
            (defaultTargetPlatform == TargetPlatform.windows ? checkWindowsTfliteRuntime : () {});

  final Future<Uint8List> Function(String asset) _loadAsset;
  final void Function() _checkRuntime;

  Isolate? _isolate;
  ReceivePort? _rx;
  SendPort? _tx;
  Future<void>? _loading;
  int _nextId = 0;
  final _pending = <int, Completer<FaceFrameResult>>{};

  static Future<Uint8List> _bundleBytes(String asset) async {
    final data = await rootBundle.load(asset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  bool get isLoaded => _tx != null;

  @override
  String get name => 'MediaPipe Face Landmarker (TFLite, isolate)';

  @override
  Future<void> load() => _loading ??= _load().catchError((Object e) {
        _loading = null;
        dispose();
        throw e;
      });

  Future<void> _load() async {
    _checkRuntime();
    final det = await _loadAsset(MediaPipeFaceAnalyzer.detectorAsset);
    final mesh = await _loadAsset(MediaPipeFaceAnalyzer.landmarkAsset);
    final rx = ReceivePort();
    _rx = rx;
    final ready = Completer<SendPort>();
    SendPort? port;
    rx.listen((msg) {
      if (msg is SendPort) {
        port = msg;
      } else if (msg is List && msg.isNotEmpty && msg[0] == 'ready') {
        if (!ready.isCompleted) ready.complete(port!);
      } else if (msg is List && msg.isNotEmpty && msg[0] == 'error') {
        if (!ready.isCompleted) ready.completeError(FaceAnalyzerUnavailableException(msg[1] as String));
      } else if (msg is List && msg.length == 4 && msg[0] is int) {
        _complete(msg);
      } else if (msg == null) {
        // Isolate pekerja berhenti (dispose atau crash).
        if (!ready.isCompleted) {
          ready.completeError(const FaceAnalyzerUnavailableException('Isolate deteksi wajah berhenti.'));
        }
        _failPending();
      }
    });
    _isolate = await Isolate.spawn(
      _workerMain,
      [rx.sendPort, TransferableTypedData.fromList([det]), TransferableTypedData.fromList([mesh])],
      debugName: 'vg-face',
      onExit: rx.sendPort,
    );
    _tx = await ready.future;
  }

  /// Timestamp frame asli per permintaan (hasil memakai waktu frame, bukan waktu analisis).
  final _timestamps = <int, DateTime>{};

  void _complete(List msg) {
    final id = msg[0] as int;
    final c = _pending.remove(id);
    final t = _timestamps.remove(id) ?? DateTime.now();
    c?.complete(decodeResult(msg, t));
  }

  void _failPending() {
    for (final e in _pending.entries) {
      e.value.complete(FaceFrameResult.noFace(_timestamps.remove(e.key) ?? DateTime.now()));
    }
    _pending.clear();
  }

  @override
  Future<FaceFrameResult> analyze(CameraFrame frame) {
    final tx = _tx;
    final t = frame.timestamp;
    if (tx == null) return Future.value(FaceFrameResult.noFace(t));
    final image = frame.image;
    final raw = frame.pixels ?? (image == null ? null : MediaPipeFaceAnalyzer.frameImageFrom(image));
    if (raw == null) return Future.value(FaceFrameResult.noFace(t));
    final id = _nextId++;
    final c = Completer<FaceFrameResult>();
    _pending[id] = c;
    _timestamps[id] = t;
    tx.send(encodeRequest(id, raw, frame.rotationDegrees));
    return c.future;
  }

  @override
  void dispose() {
    _tx?.send('close');
    _tx = null;
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    _failPending();
    _rx?.close();
    _rx = null;
    _loading = null;
  }

  // ---- Protokol antar-isolate (diuji langsung) ----

  /// Frame → pesan: `[id, w, h, format, planes, rowStrides, pixelStrides, rotasi]`.
  @visibleForTesting
  static List<Object> encodeRequest(int id, FrameImage img, int rotationDegrees) => [
        id,
        img.width,
        img.height,
        img.format.index,
        [for (final p in img.planes) TransferableTypedData.fromList([p])],
        img.rowStrides,
        img.pixelStrides,
        rotationDegrees,
      ];

  /// Kebalikan [encodeRequest] di isolate pekerja.
  @visibleForTesting
  static (int id, FrameImage image, int rotation) decodeRequest(List msg) => (
        msg[0] as int,
        FrameImage(
          width: msg[1] as int,
          height: msg[2] as int,
          format: PixelFormat.values[msg[3] as int],
          planes: [
            for (final p in msg[4] as List) (p as TransferableTypedData).materialize().asUint8List(),
          ],
          rowStrides: (msg[5] as List).cast<int>(),
          pixelStrides: (msg[6] as List).cast<int>(),
        ),
        msg[7] as int,
      );

  /// Hasil → pesan: `[id, terdeteksi, xy (Float32List 478×2) | null, yaw]`.
  @visibleForTesting
  static List<Object?> encodeResult(int id, FaceFrameResult r) {
    Float32List? xy;
    if (r.faceDetected) {
      xy = Float32List(r.landmarks.length * 2);
      for (var i = 0; i < r.landmarks.length; i++) {
        xy[i * 2] = r.landmarks[i].x;
        xy[i * 2 + 1] = r.landmarks[i].y;
      }
    }
    return [id, r.faceDetected, xy, r.yawDeg];
  }

  @visibleForTesting
  static FaceFrameResult decodeResult(List msg, DateTime t) {
    final detected = msg[1] as bool;
    final xy = msg[2] as Float32List?;
    if (!detected || xy == null) return FaceFrameResult.noFace(t);
    return FaceFrameResult(
      faceDetected: true,
      landmarks: [for (var i = 0; i + 1 < xy.length; i += 2) Point2(xy[i], xy[i + 1])],
      yawDeg: (msg[3] as num).toDouble(),
      timestamp: t,
    );
  }
}

/// Isolate pekerja: memuat model dari byte, lalu menganalisis frame satu per satu.
Future<void> _workerMain(List<Object> args) async {
  final reply = args[0] as SendPort;
  final rx = ReceivePort();
  reply.send(rx.sendPort);
  final analyzer = MediaPipeFaceAnalyzer(models: (
    detector: (args[1] as TransferableTypedData).materialize().asUint8List(),
    landmarks: (args[2] as TransferableTypedData).materialize().asUint8List(),
  ));
  try {
    await analyzer.load();
  } catch (e) {
    reply.send(['error', 'Model MediaPipe gagal dimuat: $e']);
    rx.close();
    return;
  }
  reply.send(['ready']);
  await for (final msg in rx) {
    if (msg == 'close') break;
    if (msg is! List) continue;
    final (id, image, rotation) = IsolateFaceAnalyzer.decodeRequest(msg);
    FaceFrameResult r;
    try {
      r = await analyzer.analyze(CameraFrame(
        width: image.width,
        height: image.height,
        timestamp: DateTime.now(),
        pixels: image,
        rotationDegrees: rotation,
      ));
    } catch (e) {
      r = FaceFrameResult.noFace(DateTime.now());
    }
    reply.send(IsolateFaceAnalyzer.encodeResult(id, r));
  }
  analyzer.dispose();
  rx.close();
}
