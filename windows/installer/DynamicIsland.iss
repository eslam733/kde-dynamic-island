; Per-user installer for Dynamic Island on Windows (no administrator rights needed).
; Built by .github/workflows/windows.yml:  ISCC /DAppVersion=0.1.0 /DSourceDir=...\build\bin DynamicIsland.iss
#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\bin"
#endif

[Setup]
AppId={{6B0F3C1E-7A52-4C55-9E3B-2E6D9B1A4F10}
AppName=Dynamic Island
AppVersion={#AppVersion}
AppPublisher=Eslam Mohamed
AppPublisherURL=https://kde-dynamic-island.vercel.app
AppSupportURL=https://github.com/eslam733/kde-dynamic-island
DefaultDirName={localappdata}\Programs\DynamicIsland
DefaultGroupName=Dynamic Island
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
OutputBaseFilename=DynamicIsland-{#AppVersion}-Setup
SetupIconFile=..\dynamic-island.ico
UninstallDisplayIcon={app}\DynamicIsland.exe
Compression=lzma2/ultra
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
CloseApplications=force

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Dynamic Island"; Filename: "{app}\DynamicIsland.exe"

[Run]
Filename: "{app}\DynamicIsland.exe"; Description: "{cm:LaunchProgram,Dynamic Island}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/IM DynamicIsland.exe /F"; Flags: runhidden; RunOnceId: "StopIsland"
Filename: "{app}\DynamicIsland.exe"; Parameters: "--uninstall"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveHooks"
