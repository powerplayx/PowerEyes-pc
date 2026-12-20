unit pe_cli;
{ Command-line scan mode for PowerEyes-Lazarus. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

function CliRequested: Boolean;
function RunCli: Integer;

implementation

uses
  SysUtils, Classes, Windows, pe_types, pe_net, pe_scanner, pe_export;

var
  CliOut: THandle = 0;

procedure CliInit;
{$IFDEF MSWINDOWS}
var
  h: THandle;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  h := GetStdHandle(STD_OUTPUT_HANDLE);
  if (h = 0) or (h = INVALID_HANDLE_VALUE) then
  begin
    AttachConsole(ATTACH_PARENT_PROCESS);
    h := CreateFileW('CONOUT$', GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, nil,
      OPEN_EXISTING, 0, 0);
  end;
  CliOut := h;
{$ELSE}
  CliOut := 0;
{$ENDIF}
end;

procedure CliWrite(const text: string);
{$IFDEF MSWINDOWS}
var
  data: RawByteString;
  written: DWORD;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  if CliOut = 0 then Exit;
  data := RawByteString(text);
  if Length(data) > 0 then
    WriteFile(CliOut, data[1], Length(data), written, nil);
{$ELSE}
  Write(text);
  Flush(Output);
{$ENDIF}
end;

procedure CliWriteLn(const text: string);
begin
{$IFDEF MSWINDOWS}
  CliWrite(text + #13#10);
{$ELSE}
  CliWrite(text + LineEnding);
{$ENDIF}
end;

function PadRight(const text: string; width: Integer): string;
begin
  Result := text;
  while Length(Result) < width do Result := Result + ' ';
  if Length(Result) > width then SetLength(Result, width);
end;

function CliRequested: Boolean;
begin
  Result := (ParamCount >= 1) and ((ParamStr(1) = '--scan') or (ParamStr(1) = '--cli') or
    (ParamStr(1) = '--help') or (ParamStr(1) = '-h') or (ParamStr(1) = '--version') or
    (ParamStr(1) = '--list-adapters'));
end;

function HelpText: string;
begin
  Result :=
    'PowerEyes ' + PE_APP_VERSION + ' — LAN device discovery for Windows and Linux' + LineEnding +
    LineEnding +
    'USAGE' + LineEnding +
    '  PowerEyes                              Launch the graphical app (auto-scans your LAN)' + LineEnding +
    '  PowerEyes --scan [range] [options]' + LineEnding +
    LineEnding +
    'OPTIONS' + LineEnding +
    '  --scan [range]      CIDR (192.168.1.0/24), range (192.168.1.1-254) or single IP.' + LineEnding +
    '                      Omit the range (or use "auto") for the adapter''s whole subnet.' + LineEnding +
    '  --adapter <name|n>  Pick an adapter by name substring or 1-based number.' + LineEnding +
    '  --list-adapters     List active IPv4 adapters and exit.' + LineEnding +
    '  --out <file>        Write .json, .csv or .html output to a file.' + LineEnding +
    '  --quick             Skip the extended port list and line banners.' + LineEnding +
    '  --no-names          Skip DNS, NetBIOS and mDNS name resolution.' + LineEnding +
    '  --no-upnp           Skip SSDP/UPnP discovery.' + LineEnding +
    '  --no-local          Exclude this computer from the results.' + LineEnding +
    '  --version           Print the version.' + LineEnding +
    '  --help              Show this help.' + LineEnding +
    LineEnding +
    'EXAMPLES' + LineEnding +
    '  PowerEyes --scan 192.168.1.0/24 --out inventory.json' + LineEnding +
    '  PowerEyes --scan 192.168.1.1-120 --out report.html' + LineEnding +
    '  PowerEyes --scan --adapter Wi-Fi --out lan.csv';
end;

function FindAdapterByFilter(adapters: TAdapterList; const filter: string): TAdapterInfo;
var
  i, number: Integer;
  lf: string;
begin
  Result := nil;
  if filter = '' then
  begin
    if adapters.Count > 0 then Result := TAdapterInfo(adapters[0]);
    Exit;
  end;
  if TryStrToInt(filter, number) and (number >= 1) and (number <= adapters.Count) then
    Exit(TAdapterInfo(adapters[number - 1]));
  lf := LowerCase(filter);
  for i := 0 to adapters.Count - 1 do
  begin
    if (Pos(lf, LowerCase(TAdapterInfo(adapters[i]).Name)) > 0) or
       (Pos(lf, LowerCase(TAdapterInfo(adapters[i]).Description)) > 0) then
      Exit(TAdapterInfo(adapters[i]));
  end;
end;

function RunCli: Integer;
var
  rangeText, outPath, adapterFilter, arg: string;
  quick, noNames, noUpnp, noLocal, listAdapters: Boolean;
  adapters: TAdapterList;
  adapter, found: TAdapterInfo;
  i: Integer;
  err, ext, msg: string;
  target: TScanTarget;
  options: TScanOptions;
  worker: TScanWorker;
  ev: TScanEvent;
  res: TScanResult;
  d: TDeviceInfo;
  outTarget: string;
  spin: Integer;
begin
  Result := 0;
  CliInit;
  if (ParamStr(1) = '--help') or (ParamStr(1) = '-h') then
  begin
    CliWriteLn(HelpText);
    Exit(0);
  end;
  if ParamStr(1) = '--version' then
  begin
    CliWriteLn('PowerEyes ' + PEVersionFull);
    Exit(0);
  end;

  rangeText := 'auto';
  outPath := '';
  adapterFilter := '';
  quick := False;
  noNames := False;
  noUpnp := False;
  noLocal := False;
  listAdapters := False;
  i := 1;
  while i <= ParamCount do
  begin
    arg := ParamStr(i);
    if (arg = '--scan') or (arg = '--cli') then
    begin
      if (i + 1 <= ParamCount) and (Copy(ParamStr(i + 1), 1, 2) <> '--') then
      begin
        rangeText := ParamStr(i + 1);
        Inc(i);
      end;
    end
    else if (arg = '--out') and (i + 1 <= ParamCount) then
    begin
      outPath := ParamStr(i + 1);
      Inc(i);
    end
    else if ((arg = '--adapter') or (arg = '-a')) and (i + 1 <= ParamCount) then
    begin
      adapterFilter := ParamStr(i + 1);
      Inc(i);
    end
    else if (arg = '--range') and (i + 1 <= ParamCount) then
    begin
      rangeText := ParamStr(i + 1);
      Inc(i);
    end
    else if (arg = '--quick') or (arg = '--no-deep') then quick := True
    else if (arg = '--no-names') or (arg = '--no-dns') then noNames := True
    else if (arg = '--no-upnp') or (arg = '--no-ssdp') then noUpnp := True
    else if arg = '--no-local' then noLocal := True
    else if arg = '--list-adapters' then listAdapters := True;
    Inc(i);
  end;

  adapters := NetworkAdaptersDiscover;
  try
    if listAdapters or (adapterFilter = '__list__') then
    begin
      if adapters.Count = 0 then CliWriteLn('No active network adapters found.');
      for i := 0 to adapters.Count - 1 do
      begin
        adapter := TAdapterInfo(adapters[i]);
        if adapter.Gateway <> '' then
          CliWriteLn(IntToStr(i + 1) + '. ' + adapter.Name + '  ' + adapter.Ipv4 + '/' +
            IntToStr(adapter.PrefixLength) + '  gateway ' + adapter.Gateway + '  [' + adapter.Description + ']')
        else
          CliWriteLn(IntToStr(i + 1) + '. ' + adapter.Name + '  ' + adapter.Ipv4 + '/' +
            IntToStr(adapter.PrefixLength) + '  [' + adapter.Description + ']');
      end;
      Exit(0);
    end;

    found := FindAdapterByFilter(adapters, adapterFilter);
    if (adapterFilter <> '') and (found = nil) then
    begin
      CliWriteLn('No adapter matches ''' + adapterFilter + '''.');
      Exit(2);
    end;
    adapter := found;
    if adapter = nil then
    begin
      CliWriteLn('No active IPv4 network adapter was found.');
      Exit(2);
    end;
    if (rangeText = 'auto') or (rangeText = '') then rangeText := DefaultRangeForAdapter(adapter);
    target := TRangeParser.Parse(rangeText, adapter, err);
    if target = nil then
    begin
      CliWriteLn('Invalid range: ' + err);
      Exit(2);
    end;
    try
      options := TScanOptions.Create;
      options.DeepScan := not quick;
      options.ResolveNames := not noNames;
      options.UpnpDiscovery := not noUpnp;
      options.IncludeLocal := not noLocal;
      CliWriteLn('PowerEyes ' + PE_APP_VERSION + '  ·  scanning ' + target.Display + ' (' +
        IntToStr(target.HostCount) + ' addresses) via ' + adapter.Name + ' (' + adapter.Ipv4 + ')');
      CliWriteLn('Deep=' + LowerCase(BoolToStr(options.DeepScan, True)) + ' Names=' +
        LowerCase(BoolToStr(options.ResolveNames, True)) + ' UPnP=' +
        LowerCase(BoolToStr(options.UpnpDiscovery, True)) + ' IncludeLocal=' +
        LowerCase(BoolToStr(options.IncludeLocal, True)));

      worker := TScanWorker.Create(target, options);
      try
        worker.Start;
        while not worker.Finished do
        begin
          while True do
          begin
            ev := worker.Events.Pop;
            if ev = nil then Break;
            try
              if (ev.Kind = ekDeviceFound) and (ev.Device <> nil) then
                CliWriteLn('  + ' + ev.IP + '  ' + ev.Device.DeviceType + '  ' + ev.Device.Name)
              else if ev.Kind = ekPhase then
                CliWriteLn('  · ' + ev.Phase + ' …');
            finally
              ev.Free;
            end;
          end;
          Sleep(40);
        end;
        worker.WaitFor;
        while True do
        begin
          ev := worker.Events.Pop;
          if ev = nil then Break;
          ev.Free;
        end;
        res := worker.TakeResult;
        if res = nil then
        begin
          CliWriteLn('Scan failed: ' + worker.ErrorText);
          Exit(2);
        end;
        try
          for i := 0 to res.Devices.Count - 1 do
          begin
            d := TDeviceInfo(res.Devices[i]);
            CliWriteLn(PadRight(d.IP, 16) + ' ' + PadRight(d.DeviceType, 20) + ' ' + d.Name +
              '  [' + IntToStr(d.Services.Count) + ' services]');
          end;
          if res.Cancelled then CliWriteLn('Scan stopped.')
          else CliWriteLn('Scan complete.');
          CliWriteLn('  ' + IntToStr(res.Devices.Count) + ' devices, ' + IntToStr(res.ServiceCount) +
            ' services, ' + IntToStr(res.DurationMs div 1000) + '.' + IntToStr((res.DurationMs mod 1000) div 100) + ' s.');
          if outPath <> '' then
          begin
            ext := LowerCase(ExtractFileExt(outPath));
            if (ext <> '.json') and (ext <> '.csv') and (ext <> '.html') and (ext <> '.htm') then
            begin
              CliWriteLn('--out must end with .json, .csv or .html');
              Result := 2;
            end
            else
            begin
              SaveExport(outPath, res.Devices, res.TargetDisplay, Now, res.DurationMs);
              CliWriteLn('Wrote ' + ExpandFileName(outPath));
              if res.Cancelled then Result := 1 else Result := 0;
            end;
          end
          else
          begin
            CliWriteLn('');
            CliWriteLn(BuildPlainTextSummary(res.Devices));
            if res.Cancelled then Result := 1 else Result := 0;
          end;
        finally
          res.Free;
        end;
      finally
        worker.Free;
      end;
    finally
      target.Free;
    end;
  finally
    adapters.Free;
  end;
  msg := '';
  outTarget := '';
  spin := 0;
end;

end.
