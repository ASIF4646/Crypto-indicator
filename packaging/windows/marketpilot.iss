#define MyAppName "MarketPilot AI"
#define MyAppVersion "0.4.0"
#define MyAppExeName "marketpilot_ai.exe"

[Setup]
AppId={{9D10B0F4-75F6-4A1A-94C4-5A9C18D0F6A1}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={autopf}\MarketPilot AI
DefaultGroupName={#MyAppName}
OutputDir=..\..\frontend\dist
OutputBaseFilename=MarketPilot-AI-Setup-0.4.0
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#MyAppExeName}

[Files]
Source: "..\..\frontend\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\MarketPilot AI"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\MarketPilot AI"; Filename: "{app}\{#MyAppExeName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch MarketPilot AI"; Flags: postinstall nowait skipifsilent
