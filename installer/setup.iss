; Product, publisher and version values are generated from project.json by CMake.
#include "..\dist\build\generated\installer-defines.iss"

[Setup]
AppId={{#AppId}

AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}

AppPublisher={#AppPublisher}
AppPublisherURL={#AppPublisherURL}
AppSupportURL={#AppPublisherURL}
AppUpdatesURL={#AppPublisherURL}

AppCopyright={#AppCopyright}
LicenseFile=..\dist\build\stage\EULA.txt
SetupIconFile={#AppIconPath}

UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}

PrivilegesRequired=lowest
DefaultDirName={autopf}\{#AppPublisher}\{#AppName}
DefaultGroupName={#AppPublisher}
DisableProgramGroupPage=yes
UsePreviousGroup=no
DisableWelcomePage=no
UsePreviousAppDir=yes
UsePreviousTasks=yes

MinVersion=10.0
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible


OutputDir=..\dist\packages
OutputBaseFilename={#AppNameLower}-setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern dynamic

CloseApplications=yes
RestartApplications=no

VersionInfoCompany={#AppPublisher}
VersionInfoDescription={#AppName} Setup
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppFileVersion}
VersionInfoVersion={#AppFileVersion}
VersionInfoCopyright={#AppCopyright}

[Files]
Source: "..\dist\build\stage\*"; \
    DestDir: "{app}"; \
    Excludes: ".stage-stamp,*.pdb,*.ilk,*.exp,FastNoiseD.dll"; \
    Flags: ignoreversion recursesubdirs createallsubdirs

[Tasks]
Name: "desktopicon"; \
    Description: "Create a desktop shortcut"; \
    GroupDescription: "Additional shortcuts:"; \
    Flags: unchecked

[Icons]
Name: "{group}\{#AppName}"; \
    Filename: "{app}\{#AppExeName}"; \
    WorkingDir: "{app}"

Name: "{group}\Uninstall {#AppName}"; \
    Filename: "{uninstallexe}"

Name: "{autodesktop}\{#AppName}"; \
    Filename: "{app}\{#AppExeName}"; \
    WorkingDir: "{app}"; \
    Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; \
    Description: "Launch {#AppName}"; \
    WorkingDir: "{app}"; \
    Flags: postinstall nowait skipifsilent runasoriginaluser
