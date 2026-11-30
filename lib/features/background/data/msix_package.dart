import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// `ERROR_INSUFFICIENT_BUFFER`: proses punya identitas paket (panjang 0 terlalu kecil).
const _errorInsufficientBuffer = 122;

/// `ERROR_SUCCESS`.
const _errorSuccess = 0;

/// `true` bila aplikasi berjalan sebagai paket MSIX (Microsoft Store atau
/// sideload `.msix`). Dipakai untuk memilih autostart: startup task MSIX
/// (paket) atau registri `HKCU\...\Run` (ZIP/installer biasa).
///
/// `GetCurrentPackageFullName` (kernel32, Windows 8+) mengembalikan
/// `APPMODEL_ERROR_NO_PACKAGE` (15700) untuk proses tanpa identitas paket.
bool isRunningAsMsix() {
  if (!Platform.isWindows) return false;
  try {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final getPackageFullName = kernel32.lookupFunction<
        Int32 Function(Pointer<Uint32>, Pointer<Uint16>),
        int Function(Pointer<Uint32>, Pointer<Uint16>)>('GetCurrentPackageFullName');
    final length = calloc<Uint32>();
    try {
      final result = getPackageFullName(length, nullptr);
      return result == _errorInsufficientBuffer || result == _errorSuccess;
    } finally {
      calloc.free(length);
    }
  } catch (_) {
    // Fungsi tidak ada (Windows lama) → anggap bukan paket.
    return false;
  }
}
