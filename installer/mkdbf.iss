; Inno Setup script for xb (the xBase interpreter) and xbrowse (the text-mode table browser), 64 bit Windows.
; Build it with installer\build-installer.bat on Windows or tools/mkinstaller.sh on Linux (see installer\README.md);
; it needs the two programs built for Windows in ..\build\win64.

#ifndef MyVersion
  #define MyVersion "0.0.0"
#endif
#define MyName "mkdbf"

#if !FileExists(SourcePath + "..\build\win64\xbrowse.exe")
  #error "..\build\win64\xbrowse.exe is missing: build the programs first (build.bat, or tools/mkinstaller.sh)."
#endif

[Setup]
; the id marks this program for upgrades and the uninstaller: never change it
AppId={{7D4C2A18-5E39-4B6F-A0D2-91C6B3E8F457}
AppName={#MyName}
AppVersion={#MyVersion}
AppVerName={#MyName} {#MyVersion}
AppPublisher=mkdbf
AppPublisherURL=https://github.com/mythicalkingdom/mkdbf
AppSupportURL=https://github.com/mythicalkingdom/mkdbf/issues
AppUpdatesURL=https://github.com/mythicalkingdom/mkdbf/releases
DefaultDirName={autopf}\{#MyName}
DefaultGroupName={#MyName}
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
OutputDir=Output
OutputBaseFilename=mkdbf-{#MyVersion}-setup
UninstallDisplayIcon={app}\xbrowse.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; a per user install by default (no administrator needed); the dialog lets the user choose all users
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ChangesEnvironment=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addpath"; Description: "Add xb and xbrowse to the &PATH (so they can be run from any command prompt)"
Name: "desktopicon"; Description: "Create a &desktop shortcut for xbrowse"; Flags: unchecked

[Files]
Source: "..\build\win64\xb.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\win64\xbrowse.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\tests\xbase\emp.dbf"; DestDir: "{app}\examples"; Flags: ignoreversion
Source: "..\tests\xbrowse\dept.dbf"; DestDir: "{app}\examples"; Flags: ignoreversion
Source: "..\tests\xbrowse\notes.dbf"; DestDir: "{app}\examples"; Flags: ignoreversion
Source: "..\tests\xbrowse\notes.dbt"; DestDir: "{app}\examples"; Flags: ignoreversion
Source: "..\tests\xbase\rep1.frm"; DestDir: "{app}\examples"; Flags: ignoreversion
Source: "..\tests\xbase\lab1.lbl"; DestDir: "{app}\examples"; Flags: ignoreversion

[Icons]
; both are console programs: Windows opens a console window for them
Name: "{autoprograms}\xbrowse (table browser)"; Filename: "{app}\xbrowse.exe"; WorkingDir: "{userdocs}"
Name: "{autoprograms}\xb (xBase interpreter)"; Filename: "{app}\xb.exe"; WorkingDir: "{userdocs}"
Name: "{autoprograms}\xbrowse on the example tables"; Filename: "{app}\xbrowse.exe"; Parameters: """{app}\examples"""; WorkingDir: "{userdocs}"
Name: "{autodesktop}\xbrowse"; Filename: "{app}\xbrowse.exe"; WorkingDir: "{userdocs}"; Tasks: desktopicon

[Registry]
; the PATH of the current user, or of the machine for an all users install
Root: HKCU; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; \
  Tasks: addpath; Check: ShouldAddPath(False)
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; ValueType: expandsz; ValueName: "Path"; \
  ValueData: "{olddata};{app}"; Tasks: addpath; Check: ShouldAddPath(True)

[Run]
Filename: "{app}\xbrowse.exe"; Parameters: """{app}\examples"""; WorkingDir: "{userdocs}"; Description: "Start xbrowse on the example tables"; \
  Flags: nowait postinstall skipifsilent unchecked

[Code]
function PathKey(Machine: Boolean): String;
begin
  if Machine then
    Result := 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
  else
    Result := 'Environment';
end;

function PathRoot(Machine: Boolean): Integer;
begin
  if Machine then
    Result := HKLM
  else
    Result := HKCU;
end;

{ only the entry that fits the kind of install, and only when the folder is not on the PATH already }
function ShouldAddPath(Machine: Boolean): Boolean;
var
  Old: String;
begin
  Result := IsAdminInstallMode = Machine;
  if Result then
  begin
    if not RegQueryStringValue(PathRoot(Machine), PathKey(Machine), 'Path', Old) then
      Old := '';
    Result := Pos(';' + Uppercase(ExpandConstant('{app}')) + ';', ';' + Uppercase(Old) + ';') = 0;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Old, App: String;
  P: Integer;
  Machine: Boolean;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  Machine := IsAdminInstallMode;
  if not RegQueryStringValue(PathRoot(Machine), PathKey(Machine), 'Path', Old) then Exit;
  App := ';' + ExpandConstant('{app}');
  P := Pos(Uppercase(App), Uppercase(Old));
  if P > 0 then
  begin
    Delete(Old, P, Length(App));
    RegWriteExpandStringValue(PathRoot(Machine), PathKey(Machine), 'Path', Old);
  end;
end;
