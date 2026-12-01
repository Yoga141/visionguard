; Installer Windows VisionGuard (Inno Setup 6) — untuk itch.io & Uptodown.
; Microsoft Store memakai paket MSIX (dart run msix:create --store), bukan file ini.
;
; Build (dari root repo, setelah `flutter build windows --release`):
;   "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" windows\installer\visionguard.iss
; Hasil: build\installer\VisionGuard-Setup-<versi>-x64.exe
;
; Per pengguna (tanpa hak admin). Autostart memakai HKCU\...\Run (WindowsAutostart);
; nilai itu dihapus saat uninstall. Lihat RELEASE.md §2.

#define AppName "VisionGuard"
; Samakan dengan `version:` di pubspec.yaml (tanpa +build).
#define AppVersion "1.0.0"
#define AppExe "visionguard.exe"
#define BuildDir "..\..\build\windows\x64\runner\Release"
; Runtime Visual C++ disalin dari mesin build (Flutter Windows membutuhkannya).
#define VcDir "C:\Windows\System32"

[Setup]
; AppId tetap untuk semua versi (jangan diubah, dipakai untuk upgrade/uninstall).
AppId={{57CC80C0-1233-4E37-B183-D4E600169322}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\..\build\installer
OutputBaseFilename=VisionGuard-Setup-{#AppVersion}-x64
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
CloseApplications=yes
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

; Deteksi wajah butuh runtime TFLite & pengambil frame (RELEASE.md §2.0): gagal compile bila hilang.
#if !FileExists(BuildDir + "\libtensorflowlite_c-win.dll")
  #error libtensorflowlite_c-win.dll tidak ada di folder Release (dibundel flutter_litert; jalankan flutter build windows --release)
#endif
#if !FileExists(BuildDir + "\dartcv.dll")
  #error dartcv.dll tidak ada di folder Release (opencv_dart native assets)
#endif

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#VcDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
; Hapus nilai autostart (dibuat aplikasi bila pengguna menyalakannya) saat uninstall.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "VisionGuard"; Flags: uninsdeletevalue dontcreatekey

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Aplikasi bisa tetap berjalan di system tray; tutup dulu sebelum file dihapus.
Filename: "{sys}\taskkill.exe"; Parameters: "/IM {#AppExe} /F"; Flags: runhidden; RunOnceId: "StopVisionGuard"

[UninstallDelete]
; Basis data lokal (getApplicationSupportDirectory = %APPDATA%\<CompanyName>\<ProductName>
; dari windows\runner\Runner.rc). Hanya angka, tetapi dihapus sesuai PRIVACY.md §9.
Type: filesandordirs; Name: "{userappdata}\id.ac.itk\VisionGuard"
