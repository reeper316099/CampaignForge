; Inno Setup script. Inno Setup 6 is preinstalled on the GitHub Windows runners.
; Build: ISCC /DAppVersion=0.1.0 tool\package\campaign_forge.iss
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{4D2B7C1E-6B0A-4F0C-9C55-3E0B8F5A7D21}
AppName=Campaign Forge
AppVersion={#AppVersion}
AppPublisher=Campaign Forge
DefaultDirName={autopf}\Campaign Forge
DefaultGroupName=Campaign Forge
; Installs for the current user only, so no administrator prompt is needed.
PrivilegesRequired=lowest
OutputDir=..\..\dist
OutputBaseFilename=CampaignForge-{#AppVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\campaign_forge.exe

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\Campaign Forge"; Filename: "{app}\campaign_forge.exe"
Name: "{autodesktop}\Campaign Forge"; Filename: "{app}\campaign_forge.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Run]
Filename: "{app}\campaign_forge.exe"; Description: "Start Campaign Forge"; Flags: nowait postinstall skipifsilent
