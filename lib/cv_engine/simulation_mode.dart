import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// `--dart-define=VG_SIMULATION=true`: debug/profile tanpa kamera & model
/// (DummyFaceAnalyzer + frame tiruan). Diabaikan di build release.
const bool kSimulationRequested = bool.fromEnvironment('VG_SIMULATION');

/// true saat berjalan di bawah `flutter test`.
bool get isUnderFlutterTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Mode simulasi penuh (tanpa kamera, analyzer tiruan): hanya bila diminta
/// lewat [kSimulationRequested] dan **bukan** build release. Build release
/// selalu memakai kamera & MediaPipe asli; bila gagal, aplikasi menampilkan
/// pesan error, tidak pernah beralih diam-diam ke data tiruan.
bool simulationRequested({bool requested = kSimulationRequested, bool releaseMode = kReleaseMode}) =>
    requested && !releaseMode;

/// Frame & analyzer tiruan boleh dipakai: di bawah `flutter test` atau
/// [simulationRequested].
bool simulationAllowed({bool? underTest, bool requested = kSimulationRequested, bool releaseMode = kReleaseMode}) =>
    (underTest ?? isUnderFlutterTest) || simulationRequested(requested: requested, releaseMode: releaseMode);
