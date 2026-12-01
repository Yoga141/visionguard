import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';

typedef _GetCurrentProcessC = IntPtr Function();
typedef _GetCurrentProcessDart = int Function();
typedef _GetProcessTimesC = Int32 Function(
    IntPtr process, Pointer<Uint64> creation, Pointer<Uint64> exit, Pointer<Uint64> kernel, Pointer<Uint64> user);
typedef _GetProcessTimesDart = int Function(
    int process, Pointer<Uint64> creation, Pointer<Uint64> exit, Pointer<Uint64> kernel, Pointer<Uint64> user);

/// Total waktu CPU (user + kernel) proses ini, semua thread/isolate.
/// Windows saja (kernel32 `GetProcessTimes`); platform lain → null.
Duration? processCpuTime() {
  if (!Platform.isWindows) return null;
  final k32 = DynamicLibrary.open('kernel32.dll');
  final current = k32.lookupFunction<_GetCurrentProcessC, _GetCurrentProcessDart>('GetCurrentProcess');
  final times = k32.lookupFunction<_GetProcessTimesC, _GetProcessTimesDart>('GetProcessTimes');
  final buf = calloc<Uint64>(4);
  try {
    if (times(current(), buf, buf + 1, buf + 2, buf + 3) == 0) return null;
    // FILETIME = satuan 100 ns.
    return Duration(microseconds: (buf[2] + buf[3]) ~/ 10);
  } finally {
    calloc.free(buf);
  }
}

/// Pemakaian CPU rata-rata (% dari seluruh inti logis) antara dua titik ukur.
double cpuPercent(Duration cpuDelta, Duration wallDelta, {int? cores}) {
  final n = cores ?? Platform.numberOfProcessors;
  if (wallDelta.inMicroseconds <= 0 || n <= 0) return 0;
  return cpuDelta.inMicroseconds * 100 / (wallDelta.inMicroseconds * n);
}
