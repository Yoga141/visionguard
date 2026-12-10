import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show DeviceOrientation;

import '../core/constants/cv_constants.dart';
import 'face_mesh_geometry.dart';
import 'frame_throttle.dart';
import 'simulation_mode.dart';
import 'windows_frame_grabber.dart';

/// Satu frame yang diteruskan ke CV Engine.
///
/// Data piksel ada di salah satu dari [image] (plugin `camera`: Android/iOS)
/// atau [pixels] (Windows: [FrameGrabber], BGRA). Keduanya null pada frame
/// simulasi (test / `VG_SIMULATION`). Frame hanya hidup di memori dan dibuang
/// setelah dianalisis (SRS PRV-01): tidak ada penyimpanan ke disk atau jaringan.
class CameraFrame {
  final int width;
  final int height;
  final DateTime timestamp;
  final CameraImage? image;

  /// Buffer siap pakai untuk analyzer & pratinjau (Windows).
  final FrameImage? pixels;

  /// Putaran searah jarum jam (0/90/180/270) yang membuat [image] tegak.
  /// [width]/[height] tetap ukuran buffer mentah (acuan FOV kalibrasi).
  final int rotationDegrees;

  const CameraFrame({
    required this.width,
    required this.height,
    required this.timestamp,
    this.image,
    this.pixels,
    this.rotationDegrees = 0,
  });

  /// true bila frame membawa piksel kamera asli.
  bool get hasPixels => image != null || pixels != null;
}

/// Penyebab kamera asli gagal dinyalakan oleh [CameraSource.start].
enum CameraFailure {
  /// Kamera berjalan (atau belum dicoba).
  none,

  /// Tidak ada kamera terdeteksi / plugin tidak tersedia (emulator, test).
  noCamera,

  /// Izin kamera ditolak.
  permissionDenied,

  /// Kamera ada tetapi tidak bisa dibuka, mis. sedang dipakai aplikasi lain (PMT-08).
  unavailable,

  /// Platform tidak menyediakan frame kamera untuk analisis.
  unsupported,
}

/// Pesan error kamera yang jelas untuk pengguna (bukan teks plugin mentah).
String cameraFailureMessage(CameraFailure f, {TargetPlatform? platform}) {
  final windows = (platform ?? defaultTargetPlatform) == TargetPlatform.windows;
  return switch (f) {
    CameraFailure.none => '',
    CameraFailure.noCamera => windows
        ? 'Kamera tidak ditemukan. Sambungkan webcam, lalu coba lagi.'
        : 'Kamera tidak ditemukan di perangkat ini.',
    CameraFailure.permissionDenied => windows
        ? 'Akses kamera ditolak. Aktifkan di Pengaturan Windows → Privasi & keamanan → Kamera.'
        : 'Izin kamera ditolak. Izinkan kamera di pengaturan aplikasi.',
    CameraFailure.unavailable => windows
        ? 'Kamera tidak bisa dibuka — mungkin sedang dipakai aplikasi lain, atau akses kamera '
            'dimatikan di Pengaturan Windows → Privasi & keamanan → Kamera.'
        : 'Kamera sedang dipakai aplikasi lain.',
    CameraFailure.unsupported => 'Platform ini belum bisa mengambil frame kamera untuk analisis.',
  };
}

/// Menyalakan/mematikan kamera dan menyediakan aliran frame (SDD 4.1).
///
/// - Android/iOS: plugin `camera` + `startImageStream` (YUV420/BGRA).
/// - Windows: `camera_windows` belum punya image stream (§16 #39), jadi frame
///   diambil [FrameGrabber] (OpenCV VideoCapture/Media Foundation di isolate
///   terpisah). Pratinjau memakai frame yang sama ([previewFrame]).
///
/// Kamera tidak ada / izin ditolak / sedang dipakai → [failure] diisi dan
/// **tidak ada frame**; pemanggil menampilkan [cameraFailureMessage]. Frame
/// tiruan hanya dikirim bila [simulationAllowed] (test / `VG_SIMULATION`).
class CameraSource {
  CameraSource({
    TargetPlatform? platform,
    bool? allowSimulatedFrames,
    bool? simulationOnly,
    FrameGrabber Function()? grabberFactory,
    Future<List<CameraDescription>> Function()? listCameras,
  })  : _platform = platform,
        _allowSimulated = allowSimulatedFrames ?? simulationAllowed(),
        _simulationOnly = simulationOnly ?? simulationRequested(),
        _grabberFactory = grabberFactory ?? OpenCvFrameGrabber.new,
        _listCameras = listCameras ?? availableCameras;

  /// `cameraId` untuk mode simulasi (tanpa kamera asli).
  static const simulatedCameraId = 'simulated';

  final TargetPlatform? _platform;
  final bool _allowSimulated;
  final bool _simulationOnly;
  final FrameGrabber Function() _grabberFactory;
  final Future<List<CameraDescription>> Function() _listCameras;

  CameraController? _controller;
  CameraDescription? _description;
  FrameGrabber? _grabber;
  String _cameraId = simulatedCameraId;
  Timer? _simTimer;
  final _frames = StreamController<CameraFrame>.broadcast();
  final _lost = StreamController<CameraFailure>.broadcast();
  FrameThrottle? _throttle;
  bool _running = false;
  bool _usingRealCamera = false;
  CameraFailure _failure = CameraFailure.none;
  String? lastError;

  /// Frame terakhir yang dianalisis (Windows) untuk pratinjau, sehingga yang
  /// tampil persis frame yang diproses CV Engine. Dikosongkan saat [stop].
  final ValueNotifier<CameraFrame?> previewFrame = ValueNotifier(null);

  /// Hasil [start] terakhir (UC-09: kamera dipakai app lain → Mode Timer).
  CameraFailure get failure => _failure;

  Stream<CameraFrame> get frames => _frames.stream;

  /// Kamera putus / direbut aplikasi lain setelah berhasil dibuka (PMT-08).
  Stream<CameraFailure> get lost => _lost.stream;

  CameraController? get controller => _controller;
  bool get isRunning => _running;
  bool get usingRealCamera => _usingRealCamera;

  TargetPlatform get platform => _platform ?? defaultTargetPlatform;

  /// Windows: frame dari [FrameGrabber], bukan image stream plugin.
  bool get usesFrameGrabber => !kIsWeb && platform == TargetPlatform.windows;

  /// Nama backend pengambil frame (mis. `MSMF`), null bila plugin `camera`.
  String? get grabberBackend => _grabber?.backendName;

  /// Identitas kamera yang sedang dipakai (SDD 4.1 `-cameraId`), untuk
  /// kalibrasi per kamera (KLB-04). [simulatedCameraId] bila tanpa kamera asli.
  String get cameraId => _usingRealCamera ? _cameraId : simulatedCameraId;

  /// Kamera yang akan dipakai [start], tanpa menyalakannya.
  static Future<String> resolveCameraId() async {
    if (simulationRequested()) return simulatedCameraId;
    try {
      final cams = await availableCameras();
      return cams.isEmpty ? simulatedCameraId : _pick(cams).name;
    } catch (_) {
      return simulatedCameraId;
    }
  }

  static CameraDescription _pick(List<CameraDescription> cams) => cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );

  int get targetFps {
    final isMobile = platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    return isMobile ? CvConstants.targetFpsMobile : CvConstants.targetFpsDesktop;
  }

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _failure = CameraFailure.none;
    _throttle = FrameThrottle(targetFps);
    if (_simulationOnly) {
      // VG_SIMULATION (debug): tanpa kamera sama sekali.
      _startSimulatedFrames();
      return;
    }
    CameraController? controller;
    var camerasListed = false;
    try {
      final cams = await _listCameras();
      if (cams.isEmpty) throw CameraException('no_camera', 'Kamera tidak ditemukan');
      camerasListed = true;
      final front = _pick(cams);
      if (usesFrameGrabber) {
        await _startGrabber(cams.indexOf(front), front);
        return;
      }
      controller = CameraController(
        front,
        ResolutionPreset.medium, // ~640x480
        enableAudio: false,
        // Format yang dibaca MediaPipeFaceAnalyzer (YUV420 Android, BGRA iOS).
        imageFormatGroup: platform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!_running) {
        // stop() dipanggil selama inisialisasi.
        await controller.dispose();
        return;
      }
      if (!controller.supportsImageStreaming()) {
        throw CameraException('unsupported', 'Image stream tidak didukung di platform ini');
      }
      _controller = controller;
      _description = front;
      _cameraId = front.name;
      _usingRealCamera = true;
      lastError = null;
      await controller.startImageStream(_onImage);
    } catch (e) {
      lastError = e.toString();
      _failure = classifyFailure(e, camerasListed: camerasListed);
      final c = _controller ?? controller;
      _controller = null;
      _description = null;
      _usingRealCamera = false;
      if (c != null) {
        try {
          await c.dispose();
        } catch (_) {}
      }
      if (!_running) return;
      // Hanya test / VG_SIMULATION: frame tiruan. Release: tanpa frame,
      // pemanggil menampilkan cameraFailureMessage(failure).
      if (_allowSimulated) _startSimulatedFrames();
    }
  }

  Future<void> _startGrabber(int index, CameraDescription camera) async {
    final deviceIndex = index < 0 ? 0 : index;
    debugPrint('CameraSource: membuka grabber Windows (index=$deviceIndex, camera=${camera.name})');
    final g = _grabberFactory();
    final ok = await g.start(
      deviceIndex: deviceIndex,
      fps: targetFps,
      onFrame: _onGrabbed,
      onLost: (reason) => _onLost(reason),
    );
    if (!ok) {
      debugPrint('CameraSource: grabber Windows gagal dibuka (index=$deviceIndex)');
      throw CameraException('camera_unavailable', 'Kamera tidak bisa dibuka');
    }
    if (!_running) {
      debugPrint('CameraSource: stop dipanggil saat grabber sedang dibuka → tutup grabber');
      await g.stop();
      return;
    }
    _grabber = g;
    _cameraId = camera.name;
    _usingRealCamera = true;
    lastError = null;
    debugPrint('CameraSource: grabber Windows aktif (backend=${g.backendName}, camera=$_cameraId)');
  }

  void _onGrabbed(GrabbedFrame f) {
    if (!_running || _grabber == null) return;
    _frames.add(CameraFrame(
      width: f.width,
      height: f.height,
      timestamp: f.timestamp,
      pixels: f.toFrameImage(),
    ));
  }

  void _onLost([String reason = 'unknown']) {
    if (!_running) return;
    debugPrint('CameraSource: kamera terputus (reason=$reason, camera=$_cameraId)');
    _failure = CameraFailure.unavailable;
    _usingRealCamera = false;
    final g = _grabber;
    _grabber = null;
    if (g != null) unawaited(g.stop());
    previewFrame.value = null;
    _lost.add(CameraFailure.unavailable);
  }

  /// Dipanggil pemanggil setelah menganalisis [frame]: pratinjau Windows
  /// menampilkan frame ini (yang benar-benar dianalisis).
  void markAnalyzed(CameraFrame frame) {
    if (_running && frame.pixels != null) previewFrame.value = frame;
  }

  /// Klasifikasi error saat membuka kamera. Kamera tidak terdaftar / plugin
  /// tidak ada → [CameraFailure.noCamera]; kamera terdaftar tetapi gagal
  /// dibuka → izin ditolak atau [CameraFailure.unavailable] (sedang dipakai).
  @visibleForTesting
  static CameraFailure classifyFailure(Object e, {required bool camerasListed}) {
    if (!camerasListed) return CameraFailure.noCamera;
    if (e is CameraException) {
      if (e.code == 'unsupported') return CameraFailure.unsupported;
      final code = '${e.code} ${e.description ?? ''}'.toLowerCase();
      if (code.contains('permission') || code.contains('accessdenied') || code.contains('access denied')) {
        return CameraFailure.permissionDenied;
      }
    }
    return CameraFailure.unavailable;
  }

  /// true selama frame tiruan dikirim (hanya test / `VG_SIMULATION`).
  bool get simulatedFrames => _simTimer != null;

  /// true jika frame yang dianalisis berasal dari kamera asli (bukan simulasi).
  bool get streamingRealFrames =>
      _grabber != null || (_controller?.value.isStreamingImages ?? false);

  void _onImage(CameraImage img) {
    final now = DateTime.now();
    if (!(_throttle?.accept(now) ?? true)) return; // throttle ke fps target
    _frames.add(CameraFrame(
      width: img.width,
      height: img.height,
      timestamp: now,
      image: img,
      rotationDegrees: _rotation(),
    ));
  }

  /// Rotasi buffer → tegak dari orientasi sensor & perangkat (Android/iOS).
  int _rotation() {
    final d = _description;
    final c = _controller;
    if (d == null || c == null) return 0;
    return frameRotation(
      sensorOrientation: d.sensorOrientation,
      front: d.lensDirection == CameraLensDirection.front,
      device: c.value.deviceOrientation,
      platform: platform,
    );
  }

  @visibleForTesting
  static int frameRotation({
    required int sensorOrientation,
    required bool front,
    required DeviceOrientation device,
    required TargetPlatform platform,
  }) {
    if (platform == TargetPlatform.iOS) return sensorOrientation % 360;
    if (platform != TargetPlatform.android) return 0;
    final dev = switch (device) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };
    return front ? (sensorOrientation + dev) % 360 : (sensorOrientation - dev + 360) % 360;
  }

  void _startSimulatedFrames() {
    _simTimer?.cancel();
    _simTimer = Timer.periodic(Duration(milliseconds: 1000 ~/ targetFps), (_) {
      _frames.add(CameraFrame(
        width: CvConstants.frameWidth,
        height: CvConstants.frameHeight,
        timestamp: DateTime.now(),
      ));
    });
  }

  Future<void> stop() async {
    if (_running || _grabber != null || _controller != null) {
      debugPrint('CameraSource: menghentikan kamera (camera=$_cameraId, grabber=${_grabber != null})');
    }
    _running = false;
    _simTimer?.cancel();
    _simTimer = null;
    previewFrame.value = null;
    final g = _grabber;
    _grabber = null;
    if (g != null) await g.stop();
    final c = _controller;
    _controller = null;
    _description = null;
    _usingRealCamera = false;
    if (c != null) {
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {}
      await c.dispose();
    }
  }

  Future<void> dispose() async {
    await stop();
    await _frames.close();
    await _lost.close();
    previewFrame.dispose();
  }
}
