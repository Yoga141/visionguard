import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:opencv_dart/opencv.dart' as cv;

import '../core/constants/cv_constants.dart';
import 'face_mesh_geometry.dart';
import 'frame_throttle.dart';

/// Satu frame webcam Windows yang sudah dikonversi ke BGRA rapat
/// (stride = lebar × 4). Hanya hidup di memori (PRV-01).
class GrabbedFrame {
  final int width;
  final int height;
  final Uint8List bgra;
  final DateTime timestamp;

  const GrabbedFrame({
    required this.width,
    required this.height,
    required this.bgra,
    required this.timestamp,
  });

  /// Bentuk yang dibaca [sampleToTensor] / MediaPipeFaceAnalyzer (tanpa salin).
  FrameImage toFrameImage() => FrameImage(
        width: width,
        height: height,
        format: PixelFormat.bgra8888,
        planes: [bgra],
        rowStrides: [width * 4],
        pixelStrides: const [4],
      );
}

/// Pengambil frame kamera di luar plugin `camera` (Windows). Implementasi
/// asli: [OpenCvFrameGrabber]; test memakai tiruan.
abstract class FrameGrabber {
  /// Membuka kamera ke-[deviceIndex] (urutan Media Foundation, sama dengan
  /// `availableCameras()`); true bila terbuka. Frame dikirim ke [onFrame]
  /// dengan laju ≤ [fps]; kamera putus di tengah jalan → [onLost].
  Future<bool> start({
    required int deviceIndex,
    required int fps,
    required void Function(GrabbedFrame frame) onFrame,
    void Function(String reason)? onLost,
  });

  Future<void> stop();

  /// Nama backend OpenCV yang terbuka (mis. `MSMF`), untuk diagnosis.
  String? get backendName;
}

// ---------------------------------------------------------------------------
// Konversi frame (dipakai isolate pengambil & diuji langsung).
// ---------------------------------------------------------------------------

/// Kode `cvtColor` untuk mengubah Mat [channels] kanal ke BGRA; null = sudah BGRA.
@visibleForTesting
int? bgraConversionCode(int channels) => switch (channels) {
      1 => cv.COLOR_GRAY2BGRA,
      3 => cv.COLOR_BGR2BGRA,
      4 => null,
      _ => throw ArgumentError('Jumlah kanal frame tidak didukung: $channels'),
    };

/// Mat 8-bit dari VideoCapture (BGR 3 kanal; abu-abu/BGRA juga diterima) →
/// pesan antar-isolate berisi BGRA rapat. Byte disalin sekali dari memori
/// native ke [TransferableTypedData] (dipindah, bukan disalin, ke isolate utama).
@visibleForTesting
List<Object> encodeFrame(cv.Mat frame, DateTime timestamp) {
  final code = bgraConversionCode(frame.channels);
  var bgra = code == null ? frame : cv.cvtColor(frame, code);
  if (!bgra.isContinuous) {
    // Baris ber-padding (ROI) → salinan rapat agar stride = lebar × 4.
    final packed = bgra.clone();
    if (!identical(bgra, frame)) bgra.dispose();
    bgra = packed;
  }
  try {
    return [
      timestamp.microsecondsSinceEpoch,
      bgra.cols,
      bgra.rows,
      TransferableTypedData.fromList([bgra.data]),
    ];
  } finally {
    if (!identical(bgra, frame)) bgra.dispose();
  }
}

/// Kebalikan [encodeFrame] di isolate penerima. null = pesan bukan frame.
@visibleForTesting
GrabbedFrame? decodeFrame(Object? message) {
  if (message is! List || message.length != 4 || message[3] is! TransferableTypedData) return null;
  final w = message[1] as int, h = message[2] as int;
  final bytes = (message[3] as TransferableTypedData).materialize().asUint8List();
  if (bytes.length != w * h * 4) return null;
  return GrabbedFrame(
    width: w,
    height: h,
    bgra: bytes,
    timestamp: DateTime.fromMicrosecondsSinceEpoch(message[0] as int),
  );
}

// ---------------------------------------------------------------------------
// Isolate pengambil (OpenCV VideoCapture).
// ---------------------------------------------------------------------------

class _GrabberConfig {
  final SendPort port;
  final int deviceIndex;
  final int fps;
  const _GrabberConfig(this.port, this.deviceIndex, this.fps);
}

/// Berapa `read()` gagal berturut-turut sebelum kamera dianggap putus.
const _maxReadFailures = 30;

/// Titik masuk isolate. Pesan ke isolate utama:
/// `['opened', backend, w, h]`, `['error', alasan]`, frame [encodeFrame],
/// `['stopped']`. Pesan masuk: `'stop'`.
Future<void> _grabberMain(_GrabberConfig cfg) async {
  final control = ReceivePort();
  cfg.port.send(control.sendPort);
  var running = true;
  control.listen((m) {
    if (m == 'stop') running = false;
  });

  cv.VideoCapture? cap;
  // MSMF = Media Foundation (bawaan Windows 10/11); DirectShow cadangan untuk
  // driver lama. Keduanya tidak butuh FFmpeg.
  for (final api in const [cv.CAP_MSMF, cv.CAP_DSHOW]) {
    try {
      final c = cv.VideoCapture.fromDevice(cfg.deviceIndex, apiPreference: api);
      if (c.isOpened) {
        c.set(cv.CAP_PROP_FRAME_WIDTH, CvConstants.frameWidth.toDouble());
        c.set(cv.CAP_PROP_FRAME_HEIGHT, CvConstants.frameHeight.toDouble());
        final (ok, probe) = c.read();
        final valid = ok && !probe.isEmpty;
        probe.dispose();
        if (valid) {
          cap = c;
          break;
        }
        c.release();
      }
      c.dispose();
    } catch (_) {
      // Backend ini gagal → coba berikutnya.
    }
  }
  if (cap == null) {
    cfg.port.send(['error', 'open']);
    control.close();
    return;
  }
  cfg.port.send([
    'opened',
    cap.getBackendName(),
    cap.get(cv.CAP_PROP_FRAME_WIDTH).round(),
    cap.get(cv.CAP_PROP_FRAME_HEIGHT).round(),
  ]);

  final throttle = FrameThrottle(cfg.fps);
  final mat = cv.Mat.empty();
  var failures = 0;
  while (running) {
    final (ok, m) = cap.read(m: mat);
    if (!ok || m.isEmpty) {
      if (++failures >= _maxReadFailures) {
        cfg.port.send(['error', 'lost']);
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      continue;
    }
    failures = 0;
    final now = DateTime.now();
    if (throttle.accept(now)) cfg.port.send(encodeFrame(m, now));
    // read() memblokir sampai frame berikutnya; beri kesempatan pesan 'stop'.
    await Future<void>.delayed(Duration.zero);
  }
  mat.dispose();
  cap.release();
  cap.dispose();
  cfg.port.send(['stopped']);
  control.close();
}

/// [FrameGrabber] asli: OpenCV `VideoCapture` (Media Foundation) 640×480 di
/// isolate terpisah, dikonversi ke BGRA di sana, lalu dipindah ke isolate
/// utama. UI tidak pernah menunggu `read()` kamera.
class OpenCvFrameGrabber implements FrameGrabber {
  static const openTimeout = Duration(seconds: 12);

  Isolate? _isolate;
  ReceivePort? _rx;
  SendPort? _control;
  Completer<void>? _stopped;
  String? _backend;
  bool _stopping = false;

  @override
  String? get backendName => _backend;

  @override
  Future<bool> start({
    required int deviceIndex,
    required int fps,
    required void Function(GrabbedFrame frame) onFrame,
    void Function(String reason)? onLost,
  }) async {
    await stop();
    _stopping = false;
    final rx = ReceivePort();
    _rx = rx;
    final opened = Completer<bool>();
    final stopped = Completer<void>();
    _stopped = stopped;
    rx.listen((msg) {
      if (msg is SendPort) {
        _control = msg;
        return;
      }
      if (msg == null) {
        // onExit: isolate selesai (normal setelah 'stop', atau crash).
        if (!opened.isCompleted) {
          opened.complete(false);
        } else if (!_stopping) {
          onLost?.call('exit');
        }
        if (!stopped.isCompleted) stopped.complete();
        return;
      }
      final frame = decodeFrame(msg);
      if (frame != null) {
        onFrame(frame);
        return;
      }
      if (msg is! List || msg.isEmpty) return;
      switch (msg[0]) {
        case 'opened':
          _backend = msg[1] as String;
          if (!opened.isCompleted) opened.complete(true);
        case 'error':
          if (!opened.isCompleted) {
            opened.complete(false);
          } else if (!_stopping) {
            onLost?.call(msg[1] as String);
          }
          if (!stopped.isCompleted) stopped.complete();
        case 'stopped':
          if (!stopped.isCompleted) stopped.complete();
      }
    });
    try {
      _isolate = await Isolate.spawn(_grabberMain, _GrabberConfig(rx.sendPort, deviceIndex, fps),
          debugName: 'vg-camera', onExit: rx.sendPort, errorsAreFatal: true);
    } catch (e) {
      debugPrint('Isolate kamera gagal dibuat: $e');
      _dispose();
      return false;
    }
    final ok = await opened.future.timeout(openTimeout, onTimeout: () => false);
    if (!ok) await stop();
    return ok;
  }

  @override
  Future<void> stop() async {
    final iso = _isolate;
    if (iso == null) {
      _dispose();
      return;
    }
    _stopping = true;
    _control?.send('stop');
    // Isolate melepas kamera sendiri; bila macet, dimatikan paksa.
    await _stopped?.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    iso.kill(priority: Isolate.immediate);
    _dispose();
  }

  void _dispose() {
    _rx?.close();
    _rx = null;
    _control = null;
    _isolate = null;
    _stopped = null;
  }
}
