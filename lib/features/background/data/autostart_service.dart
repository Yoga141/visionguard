import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'msix_package.dart';

/// Autostart tidak dapat diaktifkan dari aplikasi (mis. dimatikan pengguna di
/// Pengaturan Windows → Aplikasi → Startup, atau oleh kebijakan organisasi).
/// [message] siap ditampilkan ke pengguna.
class AutostartBlockedException implements Exception {
  const AutostartBlockedException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Autostart saat OS menyala (PGT-02, desktop).
abstract class AutostartService {
  bool get isSupported;
  Future<bool> isEnabled();
  Future<void> setEnabled(bool enabled);
}

/// Argumen yang ditambahkan ke perintah autostart; aplikasi lalu langsung
/// bersembunyi ke tray.
const autostartArg = '--autostart';

class UnsupportedAutostart implements AutostartService {
  const UnsupportedAutostart();
  @override
  bool get isSupported => false;
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// Windows: nilai `VisionGuard` di `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`
/// (per pengguna, tanpa hak admin), lewat `reg.exe` bawaan Windows.
class WindowsAutostart implements AutostartService {
  WindowsAutostart({String? executable, this.runner = Process.run})
      : executable = executable ?? Platform.resolvedExecutable;

  static const runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const valueName = 'VisionGuard';

  final String executable;
  final Future<ProcessResult> Function(String, List<String>) runner;

  /// Data registri: path exe dalam tanda kutip + [autostartArg].
  String get command => '"$executable" $autostartArg';

  @override
  bool get isSupported => true;

  @override
  Future<bool> isEnabled() async {
    final r = await runner('reg', ['query', runKey, '/v', valueName]);
    return r.exitCode == 0 && '${r.stdout}'.contains(executable);
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    final r = enabled
        ? await runner('reg', ['add', runKey, '/v', valueName, '/t', 'REG_SZ', '/d', command, '/f'])
        : await runner('reg', ['delete', runKey, '/v', valueName, '/f']);
    // Menghapus nilai yang tidak ada → exit 1; anggap sudah nonaktif.
    if (r.exitCode != 0 && enabled) {
      throw ProcessException('reg', const [], '${r.stderr}'.trim(), r.exitCode);
    }
  }
}

/// Paket MSIX (Microsoft Store / sideload): startup task `windows.startupTask`
/// yang dideklarasikan di `msix_config.startup_task` (`pubspec.yaml`, TaskId
/// [taskId], parameter `--autostart`, bawaan nonaktif). Registri `HKCU\...\Run`
/// tidak dipakai di paket karena penulisan HKCU divirtualisasi per paket.
///
/// API WinRT `Windows.ApplicationModel.StartupTask` dipanggil lewat Windows
/// PowerShell 5.1 (proses anak mewarisi identitas paket), tanpa kode native.
class MsixStartupTaskAutostart implements AutostartService {
  MsixStartupTaskAutostart({this.runner = Process.run});

  /// Harus sama dengan `msix_config.startup_task.task_id` di `pubspec.yaml`.
  static const taskId = 'VisionGuardStartup';

  final Future<ProcessResult> Function(String, List<String>) runner;

  @override
  bool get isSupported => true;

  @override
  Future<bool> isEnabled() async => _isOn(await _run('query'));

  @override
  Future<void> setEnabled(bool enabled) async {
    final state = await _run(enabled ? 'enable' : 'disable');
    if (!enabled) return;
    if (_isOn(state)) return;
    throw AutostartBlockedException(switch (state) {
      'DisabledByUser' => 'Autostart dimatikan di Pengaturan Windows. Aktifkan VisionGuard di '
          'Pengaturan → Aplikasi → Startup.',
      'DisabledByPolicy' => 'Autostart diblokir oleh kebijakan organisasi di komputer ini.',
      _ => 'Autostart tidak dapat diaktifkan (status: $state).',
    });
  }

  static bool _isOn(String state) => state == 'Enabled' || state == 'EnabledByPolicy';

  /// Skrip PowerShell untuk [action] (`query` | `enable` | `disable`); mencetak
  /// `STATE=<StartupTaskState>`.
  static String script(String action) {
    final body = switch (action) {
      'enable' => r"$s = Wait-Op ($task.RequestEnableAsync()) ([Windows.ApplicationModel.StartupTaskState]); "
          r"Write-Output ('STATE=' + $s)",
      'disable' => r"$task.Disable(); Write-Output ('STATE=' + $task.State)",
      _ => r"Write-Output ('STATE=' + $task.State)",
    };
    return [
      r"$ErrorActionPreference = 'Stop'",
      'Add-Type -AssemblyName System.Runtime.WindowsRuntime',
      r"$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { "
          r"$_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and "
          r"$_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1",
      r'function Wait-Op($op, [Type]$type) { $t = $asTask.MakeGenericMethod($type).Invoke($null, @($op)); '
          r'$null = $t.Wait(-1); $t.Result }',
      r'$null = [Windows.ApplicationModel.StartupTask, Windows.ApplicationModel, ContentType = WindowsRuntime]',
      "\$task = Wait-Op ([Windows.ApplicationModel.StartupTask]::GetAsync('$taskId')) "
          '([Windows.ApplicationModel.StartupTask])',
      body,
    ].join('\n');
  }

  /// Argumen `powershell.exe`; skrip dikirim sebagai `-EncodedCommand`
  /// (UTF-16LE base64) agar tidak ada masalah tanda kutip.
  static List<String> arguments(String action) {
    final utf16 = <int>[];
    for (final unit in script(action).codeUnits) {
      utf16..add(unit & 0xff)..add(unit >> 8);
    }
    return [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-EncodedCommand',
      base64.encode(utf16),
    ];
  }

  Future<String> _run(String action) async {
    final r = await runner('powershell.exe', arguments(action));
    final out = '${r.stdout}';
    final match = RegExp(r'STATE=(\w+)').firstMatch(out);
    if (r.exitCode != 0 || match == null) {
      throw ProcessException('powershell.exe', [action], '${r.stderr}'.trim(), r.exitCode);
    }
    return match.group(1)!;
  }
}

/// Windows: paket MSIX → startup task; ZIP/installer biasa → registri HKCU Run.
final autostartServiceProvider = Provider<AutostartService>((ref) {
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows &&
      !Platform.environment.containsKey('FLUTTER_TEST')) {
    return isRunningAsMsix() ? MsixStartupTaskAutostart() : WindowsAutostart();
  }
  return const UnsupportedAutostart();
});
