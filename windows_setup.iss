#ifndef AppVer
  #define AppVer "1.1.0"
#endif

[Setup]
; NOTE: The value of AppId uniquely identifies this application.
; Do not use the same AppId value in installers for other applications.
AppId={{8A8C8C8C-8C8C-8C8C-8C8C-8C8C8C8C8C8C}
AppName=Taha Boutique
AppVersion={#AppVer}
; Close the running app so its files can be replaced during an update.
CloseApplications=yes
AppPublisher=Anis Broger
DefaultDirName={autopf}\Taha Boutique
DisableProgramGroupPage=yes
; The folder where the installer will be saved
OutputDir=build\windows\installer
; The name of the installer file
OutputBaseFilename=TahaBoutique_Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; The main executable
Source: "build\windows\x64\runner\Release\taha_boutique.exe"; DestDir: "{app}"; Flags: ignoreversion
; All DLLs required by the flutter app
Source: "build\windows\x64\runner\Release\*.dll"; DestDir: "{app}"; Flags: ignoreversion
; All flutter assets and data
Source: "build\windows\x64\runner\Release\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Taha Boutique"; Filename: "{app}\taha_boutique.exe"
Name: "{autodesktop}\Taha Boutique"; Filename: "{app}\taha_boutique.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\taha_boutique.exe"; Description: "{cm:LaunchProgram,Taha Boutique}"; Flags: nowait postinstall skipifsilent
; Silent run = automatic update: reopen the app afterwards.
Filename: "{app}\taha_boutique.exe"; Flags: nowait skipifnotsilent runasoriginaluser
