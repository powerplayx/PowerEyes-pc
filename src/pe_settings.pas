unit pe_settings;
{ Persistent application settings (%APPDATA%\PowerEyes\settings.ini). }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes;

type
  TAppSettings = class
  public
    AdapterId: string;
    Range: string;
    DeepScan: Boolean;
    ResolveNames: Boolean;
    UpnpDiscovery: Boolean;
    IncludeLocal: Boolean;
    DarkTheme: Boolean;
    constructor Create;
    class function Load: TAppSettings;
    procedure Save;
  end;

function SettingsFilePath: string;
function AppDataDir: string;
procedure WriteAppLog(const text: string);

implementation

constructor TAppSettings.Create;
begin
  inherited Create;
  AdapterId := '';
  Range := '';
  DeepScan := True;
  ResolveNames := True;
  UpnpDiscovery := True;
  IncludeLocal := True;
  DarkTheme := True;
end;

function AppDataDir: string;
var
  base: string;
begin
{$IFDEF MSWINDOWS}
  base := GetEnvironmentVariable('APPDATA');
  if base = '' then base := GetEnvironmentVariable('USERPROFILE') + '\.config';
{$ELSE}
  base := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if base = '' then
    base := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.config';
  if base = '' then base := GetCurrentDir;
{$ENDIF}
  Result := IncludeTrailingPathDelimiter(base) + 'PowerEyes';
end;

function SettingsFilePath: string;
begin
  Result := IncludeTrailingPathDelimiter(AppDataDir) + 'settings.ini';
end;

procedure WriteAppLog(const text: string);
var
  path: string;
  sl: TStringList;
begin
  try
    ForceDirectories(AppDataDir);
    path := IncludeTrailingPathDelimiter(AppDataDir) + 'power-eyes.log';
    sl := TStringList.Create;
    try
      if FileExists(path) then sl.LoadFromFile(path);
      sl.Add(FormatDateTime('[yyyy-mm-dd hh:nn:ss] ', Now) + text);
      sl.SaveToFile(path);
    finally
      sl.Free;
    end;
  except
    { Logging must never throw. }
  end;
end;

class function TAppSettings.Load: TAppSettings;
var
  path: string;
  sl: TStringList;
  i, eq: Integer;
  line, key, value: string;
begin
  Result := TAppSettings.Create;
  path := SettingsFilePath;
  if not FileExists(path) then Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(path);
      for i := 0 to sl.Count - 1 do
      begin
        line := sl[i];
        eq := Pos('=', line);
        if eq <= 1 then Continue;
        key := Trim(Copy(line, 1, eq - 1));
        value := Trim(Copy(line, eq + 1, MaxInt));
        if key = 'AdapterId' then Result.AdapterId := value
        else if key = 'Range' then Result.Range := value
        else if key = 'DeepScan' then Result.DeepScan := not SameText(value, 'false')
        else if key = 'ResolveNames' then Result.ResolveNames := not SameText(value, 'false')
        else if key = 'UpnpDiscovery' then Result.UpnpDiscovery := not SameText(value, 'false')
        else if key = 'IncludeLocal' then Result.IncludeLocal := not SameText(value, 'false')
        else if key = 'DarkTheme' then Result.DarkTheme := not SameText(value, 'false');
      end;
    except
      { Ignore unreadable settings. }
    end;
  finally
    sl.Free;
  end;
end;

procedure TAppSettings.Save;
var
  sl: TStringList;
  path: string;
  fs: TFileStream;
  text: string;
begin
  try
    ForceDirectories(AppDataDir);
    path := SettingsFilePath;
    sl := TStringList.Create;
    try
      sl.Add('AdapterId=' + AdapterId);
      sl.Add('Range=' + Range);
      if DeepScan then sl.Add('DeepScan=true') else sl.Add('DeepScan=false');
      if ResolveNames then sl.Add('ResolveNames=true') else sl.Add('ResolveNames=false');
      if UpnpDiscovery then sl.Add('UpnpDiscovery=true') else sl.Add('UpnpDiscovery=false');
      if IncludeLocal then sl.Add('IncludeLocal=true') else sl.Add('IncludeLocal=false');
      if DarkTheme then sl.Add('DarkTheme=true') else sl.Add('DarkTheme=false');
      text := sl.Text;
      fs := TFileStream.Create(path, fmCreate);
      try
        if Length(text) > 0 then fs.WriteBuffer(text[1], Length(text));
      finally
        fs.Free;
      end;
    finally
      sl.Free;
    end;
  except
    { Settings failures are silent. }
  end;
end;

end.
