import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../cv_engine/camera_source.dart';
import '../../cv_engine/face_mesh_geometry.dart';

/// Pratinjau kamera yang dipakai CV Engine.
///
/// - Windows: menggambar [CameraSource.previewFrame], yaitu frame BGRA yang
///   **baru saja dianalisis** (bukan tekstur terpisah), jadi yang dilihat
///   pengguna sama dengan yang diproses. Ditampilkan cermin seperti selfie.
/// - Android/iOS: `CameraPreview` plugin `camera` (sumber yang sama dengan
///   image stream analisis).
/// - Kamera mati / gagal → [placeholder].
///
/// Frame hanya digambar ke layar; tidak disimpan (PRV-01).
class CameraPreviewView extends StatelessWidget {
  const CameraPreviewView({super.key, required this.camera, required this.placeholder});

  final CameraSource camera;
  final Widget placeholder;

  static bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    if (camera.usesFrameGrabber) {
      return ValueListenableBuilder<CameraFrame?>(
        valueListenable: camera.previewFrame,
        builder: (context, frame, _) {
          final pixels = frame?.pixels;
          return pixels == null ? placeholder : AnalyzedFramePreview(pixels: pixels);
        },
      );
    }
    final c = camera.controller;
    if (!camera.usingRealCamera || c == null || !c.value.isInitialized) return placeholder;
    return FittedBox(
      fit: BoxFit.cover,
      child: _isMobile
          // Mobile: previewSize dilaporkan landscape, layar portrait.
          ? SizedBox(
              width: c.value.previewSize?.height ?? 480,
              height: c.value.previewSize?.width ?? 640,
              child: CameraPreview(c),
            )
          : SizedBox(
              width: c.value.previewSize?.width ?? 640,
              height: c.value.previewSize?.height ?? 480,
              child: c.buildPreview(),
            ),
    );
  }
}

/// Menggambar satu [FrameImage] BGRA (Windows). Dekode berikutnya baru
/// dimulai setelah yang sebelumnya selesai, sehingga pratinjau tidak
/// menumpuk pekerjaan saat UI sibuk (frame di antaranya dilewati).
class AnalyzedFramePreview extends StatefulWidget {
  const AnalyzedFramePreview({super.key, required this.pixels, this.mirror = true});

  final FrameImage pixels;
  final bool mirror;

  @override
  State<AnalyzedFramePreview> createState() => _AnalyzedFramePreviewState();
}

class _AnalyzedFramePreviewState extends State<AnalyzedFramePreview> {
  ui.Image? _image;
  bool _decoding = false;
  FrameImage? _queued;

  @override
  void initState() {
    super.initState();
    _decode(widget.pixels);
  }

  @override
  void didUpdateWidget(AnalyzedFramePreview old) {
    super.didUpdateWidget(old);
    if (!identical(old.pixels, widget.pixels)) _decode(widget.pixels);
  }

  void _decode(FrameImage px) {
    if (px.format != PixelFormat.bgra8888 || px.planes.isEmpty) return;
    if (_decoding) {
      _queued = px;
      return;
    }
    _decoding = true;
    ui.decodeImageFromPixels(
      px.planes[0],
      px.width,
      px.height,
      ui.PixelFormat.bgra8888,
      (img) {
        _decoding = false;
        if (!mounted) {
          img.dispose();
          return;
        }
        final old = _image;
        setState(() => _image = img);
        old?.dispose();
        final next = _queued;
        _queued = null;
        if (next != null && !identical(next, px)) _decode(next);
      },
      rowBytes: px.rowStrides[0],
    );
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    if (img == null) return const ColoredBox(color: Colors.black);
    final raw = RawImage(image: img, fit: BoxFit.cover, filterQuality: FilterQuality.low);
    return widget.mirror ? Transform.flip(flipX: true, child: raw) : raw;
  }
}
