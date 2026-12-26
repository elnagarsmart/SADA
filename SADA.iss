#define MyAppName "SADA"
; CI passes the real number: /DMyAppVersion=1.0.13, taken from pubspec.yaml.
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#define SourceDir "build\\windows\\x64\\runner\\Release"

[Setup]
AppId={{C5C79FA0-C90E-4C19-9B7A-BEDB7199B0E1}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={autopf}\\SADA
DefaultGroupName=SADA
OutputDir=dist
OutputBaseFilename=SADA-Windows-Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
UninstallDisplayIcon={app}\\sada.exe

[Files]
Source: "{#SourceDir}\\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\\SADA"; Filename: "{app}\\sada.exe"
Name: "{autodesktop}\\SADA"; Filename: "{app}\\sada.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"

[Run]
Filename: "{app}\\sada.exe"; Description: "Launch SADA"; Flags: nowait postinstall skipifsilent
