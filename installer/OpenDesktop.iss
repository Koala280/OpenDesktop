#define MyAppName "Open Desktop"
#define MyProduct "OpenDesktop"
#define MyAppExeName MyProduct + ".exe"

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

#ifndef MyPublishDir
  #define MyPublishDir "..\\artifacts\\publish\\win-x64"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "..\\artifacts\\installer"
#endif

[Setup]
AppId={{9797F778-02C2-472B-AED5-9480B6DC93AE}
AppName={#MyAppName}
UninstallDisplayName={#MyAppName}
AppMutex=Local\DesktopPlus.Native
VersionInfoProductName={#MyAppName}
VersionInfoDescription={#MyAppName} Setup
VersionInfoTextVersion={#MyAppVersion}
SetupIconFile=..\Resources\open_desktop_icon.ico
AppVersion={#MyAppVersion}
DefaultDirName={localappdata}\Programs\{#MyProduct}
UsePreviousAppDir=yes
UsePreviousGroup=no
DefaultGroupName={#MyAppName}
UninstallDisplayIcon={app}\{code:InstalledExeName}
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyProduct}-Setup-{#MyAppVersion}
Compression=lzma
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
german.UninstallItemsKept=Einige Symbole konnten nicht auf den Desktop zurückgelegt werden. Sie liegen weiterhin im Speicherort von Open Desktop, normalerweise hier:%n%n%1
english.UninstallItemsKept=Some icons could not be returned to the desktop. They are still in the storage location of Open Desktop, usually here:%n%n%1
german.UninstallRestoreBackup=Es gibt Sicherungen von Open Desktop. Möchten Sie vor der Deinstallation ein Backup wiederherstellen?%n%nSie können anschließend ein Backup auswählen. Einstellungen und gesicherte Desktop-Elemente werden wiederhergestellt; danach wird Open Desktop deinstalliert. Die Backup-Archive bleiben erhalten.%n%nJa: Backup auswählen und wiederherstellen%nNein: Ohne Wiederherstellung deinstallieren%nAbbrechen: Deinstallation abbrechen
english.UninstallRestoreBackup=Open Desktop backups are available. Would you like to restore a backup before uninstalling?%n%nYou can choose a backup next. Settings and backed-up desktop items will be restored, then Open Desktop will be uninstalled. Backup archives will be kept.%n%nYes: Choose and restore a backup%nNo: Uninstall without restoring%nCancel: Cancel uninstall
german.UninstallRestoreFailed=Die Wiederherstellung konnte nicht abgeschlossen werden. Die Deinstallation wurde abgebrochen. Ihre Backups bleiben erhalten.
english.UninstallRestoreFailed=The restore could not be completed. Uninstall has been cancelled. Your backups are kept.
german.UninstallRestoreAppRunning=Bitte beenden Sie Open Desktop vollständig (auch im Infobereich) und starten Sie die Deinstallation erneut, um ein Backup wiederherzustellen.
english.UninstallRestoreAppRunning=Please exit Open Desktop completely (including the system tray) and start uninstall again to restore a backup.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#MyPublishDir}\{#MyAppExeName}"; DestDir: "{app}"; DestName: "{code:InstalledExeName}"; Flags: ignoreversion
Source: "{#MyPublishDir}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{code:InstalledExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{code:InstalledExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{code:InstalledExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  StartupRunRegistryKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  StartupApprovedRunRegistryKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';
  StartupRunRegistryValue = 'DesktopPlus';
  StartupTaskName = 'Open Desktop Startup';
  PreviousStartupTaskName = 'DesktopPlus Startup';
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{9797F778-02C2-472B-AED5-9480B6DC93AE}_is1';
  SettingsFileName = 'DesktopPlus_Settings.json';

var
  StartupEntryExistsBeforeInstall: Boolean;
  StartupShouldBeEnabledAfterInstall: Boolean;

// Keep the registered executable path for pinned shortcuts, startup and
// pending updates. Install exactly one copy, including on repeated upgrades.
function InstalledExeName(Param: string): string;
var
  ExistingDir, AppDir: string;
begin
  Result := '{#MyAppExeName}';
  AppDir := ExpandConstant('{app}');
  if FileExists(AppDir + '\DesktopPlus.exe') and
     not FileExists(AppDir + '\{#MyAppExeName}') and
     RegQueryStringValue(HKEY_CURRENT_USER, UninstallKey, 'InstallLocation', ExistingDir) and
     (CompareText(RemoveBackslashUnlessRoot(ExistingDir), AppDir) = 0) then
    Result := 'DesktopPlus.exe';
end;

// Require the replacement launcher or the uninstaller itself to exist.
// Leave unrelated files and customized targets in the old group alone.
procedure RetireShortcut(const OldLink, RequiredFile, Target: string);
var
  Shell, Link: Variant;
begin
  if not FileExists(OldLink) or not FileExists(RequiredFile) then Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(OldLink);
    if (CompareText(Link.TargetPath, Target) = 0) and (Link.Arguments = '') then
      DeleteFile(OldLink);
  except
    Log('Could not inspect previous shortcut.');
  end;
end;

procedure RetireUninstallLinks(const Folder, AppName: string);
var
  Uninstaller: string;
begin
  Uninstaller := ExpandConstant('{uninstallexe}');
  RetireShortcut(Folder + '\Uninstall ' + AppName + '.lnk', Uninstaller, Uninstaller);
  RetireShortcut(Folder + '\' + AppName + ' entfernen.lnk', Uninstaller, Uninstaller);
end;

procedure UpdateShortcuts();
var
  OldGroup, OldExe: string;
begin
  RetireUninstallLinks(ExpandConstant('{group}'), '{#MyAppName}');
  RetireUninstallLinks(ExpandConstant('{userprograms}\{#MyAppName}'), '{#MyAppName}');
  OldGroup := ExpandConstant('{userprograms}\DesktopPlus');
  RetireUninstallLinks(OldGroup, 'DesktopPlus');
  if InstalledExeName('') <> 'DesktopPlus.exe' then Exit;
  OldExe := ExpandConstant('{app}\DesktopPlus.exe');
  RetireShortcut(OldGroup + '\DesktopPlus.lnk', ExpandConstant('{group}\{#MyAppName}.lnk'), OldExe);
  RetireShortcut(ExpandConstant('{autodesktop}\DesktopPlus.lnk'),
    ExpandConstant('{autodesktop}\{#MyAppName}.lnk'), OldExe);
  RemoveDir(OldGroup);
end;

function HasStartupTask(const TaskName: string): Boolean;
var
  Scheduler, Folder, Task: Variant;
begin
  Result := False;
  try
    Scheduler := CreateOleObject('Schedule.Service');
    Scheduler.Connect();
    Folder := Scheduler.GetFolder('\');
    Task := Folder.GetTask(TaskName);
    Result := Task.Enabled;
  except
    Log('No accessible Open Desktop startup task.');
  end;
end;

procedure ConfigureStartup(Enabled: Boolean);
var
  Arguments: string;
  ResultCode: Integer;
begin
  Arguments := '--configure-startup disable';
  if Enabled then Arguments := '--configure-startup enable';
  if not Exec(ExpandConstant('{app}\{code:InstalledExeName}'), Arguments,
    ExpandConstant('{app}'), SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    RaiseException('Could not run Open Desktop startup configuration.');
  if ResultCode <> 0 then
    RaiseException('Could not update the Open Desktop startup task.');
end;

function NormalizeSettingsJson(Input: string): string;
begin
  Result := Lowercase(Input);
  StringChangeEx(Result, ' ', '', True);
  StringChangeEx(Result, #9, '', True);
  StringChangeEx(Result, #13, '', True);
  StringChangeEx(Result, #10, '', True);
end;

function TryReadStartWithWindowsFromSettings(var StartWithWindowsEnabled: Boolean): Boolean;
var
  SettingsPath: string;
  JsonText: AnsiString;
  Normalized: string;
begin
  Result := False;
  StartWithWindowsEnabled := False;
  SettingsPath := ExpandConstant('{userappdata}') + '\' + SettingsFileName;
  if FileExists(ExpandConstant('{userappdata}\DesktopPlus\Native\settings.json')) then
  begin
    SettingsPath := ExpandConstant('{userappdata}\DesktopPlus\Native\settings.json');
  end;

  if not FileExists(SettingsPath) then
  begin
    Exit;
  end;

  if not LoadStringFromFile(SettingsPath, JsonText) then
  begin
    Exit;
  end;

  Normalized := NormalizeSettingsJson(string(JsonText));
  if Pos('"startwithwindows":true', Normalized) > 0 then
  begin
    StartWithWindowsEnabled := True;
    Result := True;
    Exit;
  end;

  if Pos('"startwithwindows":false', Normalized) > 0 then
  begin
    StartWithWindowsEnabled := False;
    Result := True;
    Exit;
  end;
end;

function InitializeSetup(): Boolean;
var
  ExistingStartupValue: string;
  SettingsStartupEnabled: Boolean;
  HasSettingsValue: Boolean;
begin
  StartupEntryExistsBeforeInstall := RegQueryStringValue(
    HKEY_CURRENT_USER,
    StartupRunRegistryKey,
    StartupRunRegistryValue,
    ExistingStartupValue
  ) and (Trim(ExistingStartupValue) <> '');

  HasSettingsValue := TryReadStartWithWindowsFromSettings(SettingsStartupEnabled);
  if HasSettingsValue then
  begin
    StartupShouldBeEnabledAfterInstall := SettingsStartupEnabled;
  end
  else
  begin
    StartupShouldBeEnabledAfterInstall := StartupEntryExistsBeforeInstall or
      HasStartupTask(PreviousStartupTaskName) or HasStartupTask(StartupTaskName);
  end;

  Result := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    ConfigureStartup(StartupShouldBeEnabledAfterInstall);
    UpdateShortcuts();
  end;
end;

function HasUninstallBackups(): Boolean;
var
  FindRec: TFindRec;
begin
  Result := False;
  if FindFirst(ExpandConstant('{localappdata}\DesktopPlus\Native\Backups\*.json'), FindRec) then
  begin
    try
      repeat
        if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
        begin
          Result := True;
          Exit;
        end;
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
  if FindFirst(ExpandConstant('{localappdata}\DesktopPlus\Backups\DesktopPlus-backup-*.zip'), FindRec) then
  begin
    try
      repeat
        if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) = 0 then
        begin
          Result := True;
          Exit;
        end;
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

procedure OfferUninstallBackupRestore();
var
  Choice: Integer;
  ResultCode: Integer;
begin
  if UninstallSilent or not HasUninstallBackups() then
  begin
    Exit;
  end;

  Choice := MsgBox(CustomMessage('UninstallRestoreBackup'), mbConfirmation, MB_YESNOCANCEL);
  if Choice = IDCANCEL then
  begin
    Abort;
  end;
  if Choice <> IDYES then
  begin
    Exit;
  end;

  if not Exec(ExpandConstant('{app}\{code:InstalledExeName}'),
    '--restore-before-uninstall --language=' + ActiveLanguage(),
    ExpandConstant('{app}'), SW_SHOWNORMAL, ewWaitUntilTerminated, ResultCode) then
  begin
    MsgBox(CustomMessage('UninstallRestoreFailed'), mbError, MB_OK);
    Abort;
  end;
  if ResultCode = 3 then
  begin
    MsgBox(CustomMessage('UninstallRestoreAppRunning'), mbInformation, MB_OK);
    Abort;
  end;
  if ResultCode <> 0 then
  begin
    if ResultCode <> 2 then
    begin
      MsgBox(CustomMessage('UninstallRestoreFailed'), mbError, MB_OK);
    end;
    Abort;
  end;
end;

procedure ReturnDesktopItems();
var
  ResultCode: Integer;
  Folder: String;
begin
  if not Exec(ExpandConstant('{app}\') + InstalledExeName(''), '--configure-startup return-desktop-items',
    ExpandConstant('{app}'), SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    ResultCode := 1;
  end;
  { An earlier version of the program does not know the command and returns 1. }
  Folder := ExpandConstant('{localappdata}\DesktopPlus\AutoSortStorage\.DesktopItems');
  if (ResultCode <> 0) and ((ResultCode <> 1) or DirExists(Folder)) and not UninstallSilent then
  begin
    MsgBox(FmtMessage(CustomMessage('UninstallItemsKept'), [Folder]), mbInformation, MB_OK);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    OfferUninstallBackupRestore();
    ReturnDesktopItems();
    ConfigureStartup(False);
  end;
  if CurUninstallStep = usPostUninstall then
  begin
    RegDeleteValue(HKEY_CURRENT_USER, StartupRunRegistryKey, StartupRunRegistryValue);
    RegDeleteValue(HKEY_CURRENT_USER, StartupApprovedRunRegistryKey, StartupRunRegistryValue);
  end;
end;
