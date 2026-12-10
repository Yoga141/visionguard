import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pemutar suara peringatan (chime lembut) untuk pengingat VisionGuard.
abstract class ReminderSound {
  Future<void> playAlert();
}

final reminderSoundProvider = Provider<ReminderSound>((ref) {
  if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
    return const NoopReminderSound();
  }
  final player = AssetReminderSound();
  ref.onDispose(player.dispose);
  return player;
});

class NoopReminderSound implements ReminderSound {
  const NoopReminderSound();

  @override
  Future<void> playAlert() async {}
}

/// Memutar aset audio lokal `assets/sounds/reminder_chime.wav` via `audioplayers`.
class AssetReminderSound implements ReminderSound {
  /// `AssetSource` otomatis menambahkan awalan `assets/`.
  static const assetPath = 'sounds/reminder_chime.wav';

  final AudioPlayer _player = AudioPlayer();
  bool _configured = false;

  @override
  Future<void> playAlert() async {
    try {
      if (!_configured) {
        await _player.setReleaseMode(ReleaseMode.stop);
        _configured = true;
      }
      await _player.stop();
      await _player.play(AssetSource(assetPath));
    } catch (e) {
      debugPrint('Gagal memutar suara peringatan: $e');
    }
  }

  void dispose() {
    _player.dispose();
  }
}
